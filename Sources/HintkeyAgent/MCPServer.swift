import Foundation
import HintkeyCore

/// Model Context Protocol over stdio: one JSON-RPC message per line.
///
/// Requests are answered one at a time. While a question to the person is open, other requests wait.
@MainActor
final class MCPServer {
    /// Newest first.
    static let protocolVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    private let desktop: any Desktop
    private let store: AgentStore
    private let version: String
    private let skipsQuestions: Bool
    private let readLine: () -> String?
    private let write: (String) -> Void

    private var clientCanAsk = false
    private var waiting: [JSONValue] = []
    private var questions = 0
    private var currentRequest: JSONValue?
    private var isClosed = false

    init(
        desktop: any Desktop, store: AgentStore, version: String, skipsQuestions: Bool,
        readLine: @escaping () -> String?, write: @escaping (String) -> Void
    ) {
        self.desktop = desktop
        self.store = store
        self.version = version
        self.skipsQuestions = skipsQuestions
        self.readLine = readLine
        self.write = write
    }

    /// Returns when the client closes stdin.
    func run() {
        while !isClosed {
            if !waiting.isEmpty {
                handle(waiting.removeFirst())
            } else if let message = receive() {
                handle(message)
            }
        }
    }

    // MARK: Messages

    /// Nil for a line that is not JSON, and at the end.
    private func receive() -> JSONValue? {
        guard let line = readLine() else {
            isClosed = true
            return nil
        }
        guard !line.allSatisfy(\.isWhitespace) else { return nil }
        guard let message = try? JSONDecoder().decode(JSONValue.self, from: Data(line.utf8)) else {
            fail(.null, -32700, "Not valid JSON")
            return nil
        }
        return message
    }

    private func send(_ message: [String: JSONValue]) {
        var message = message
        message["jsonrpc"] = "2.0"
        if let line = try? JSON.line(JSONValue.object(message)) { write(line) }
    }

    private func fail(_ id: JSONValue, _ code: Int, _ message: String) {
        send(["id": id, "error": ["code": .number(Double(code)), "message": .string(message)]])
    }

    private func handle(_ message: JSONValue) {
        guard case .object = message, message["jsonrpc"]?.string == "2.0" else {
            return fail(message["id"] ?? .null, -32600, "Not a JSON-RPC 2.0 message")
        }
        // Notifications need no answer, and neither do late answers to our own questions.
        guard let method = message["method"]?.string, let id = message["id"] else { return }
        let parameters = message["params"] ?? [:]
        switch method {
        case "initialize": send(["id": id, "result": initialize(parameters)])
        case "ping": send(["id": id, "result": [:]])
        case "tools/list": send(["id": id, "result": ["tools": MCPTools.all]])
        case "tools/call":
            currentRequest = id
            defer { currentRequest = nil }
            do {
                let result = try call(parameters)
                send(["id": id, "result": result])
            } catch let error as UnknownTool {
                fail(id, -32602, "Unknown tool: \(error.name)")
            } catch {
                let error =
                    error as? AgentError
                    ?? AgentError(.failed, error.localizedDescription, fix: "Run `hintkey doctor`.")
                // Not a protocol error, so the model gets to read it.
                let text = "\(error.code.rawValue): \(error.message) \(error.fix)"
                send([
                    "id": id,
                    "result": ["isError": true, "content": [["type": "text", "text": .string(text)]]],
                ])
            }
        default: fail(id, -32601, "Unknown method: \(method)")
        }
    }

    private func initialize(_ parameters: JSONValue) -> JSONValue {
        let wanted = parameters["protocolVersion"]?.string ?? ""
        if case .object(let modes)? = parameters["capabilities"]?["elicitation"] {
            // An empty object means forms, as before URL mode existed.
            clientCanAsk = modes.isEmpty || modes["form"] != nil
        } else {
            clientCanAsk = false
        }
        return [
            "protocolVersion": .string(
                Self.protocolVersions.contains(wanted) ? wanted : Self.protocolVersions[0]),
            "capabilities": ["tools": [:]],
            "serverInfo": ["name": "hintkey", "title": "Hintkey", "version": .string(version)],
            "instructions": .string(MCPTools.instructions),
        ]
    }

    // MARK: Questions

    private func confirm(_ question: String) throws {
        if skipsQuestions { return }
        guard clientCanAsk else {
            throw AgentError(
                .confirmationRequired,
                "A person has to confirm this, and the client does not support elicitation: \(question)",
                fix: "Use a client that does, or ask the person to start the server with `hintkey mcp --yes`."
            )
        }
        questions += 1
        let id = JSONValue.string("question-\(questions)")
        send([
            "id": id, "method": "elicitation/create",
            "params": [
                "message": .string(question),
                "requestedSchema": ["type": "object", "properties": [:]],
            ],
        ])
        while !isClosed {
            guard let message = receive() else { continue }
            if message["method"] == nil {
                guard message["id"] == id else { continue }
                if message["result"]?["action"]?.string == "accept" { return }
                break
            }
            if message["method"]?.string == "ping", let ping = message["id"] {
                send(["id": ping, "result": [:]])
            } else if message["method"]?.string == "notifications/cancelled",
                message["params"]?["requestId"] == currentRequest
            {
                break
            } else {
                waiting.append(message)
            }
        }
        throw AgentError(
            .declined, "The person did not confirm.", fix: "Nothing was done. Ask what they want.")
    }

    // MARK: Tools

    private struct UnknownTool: Error { var name: String }

    private func call(_ parameters: JSONValue) throws -> JSONValue {
        let name = parameters["name"]?.string ?? ""
        guard let tool = MCPTools.Name(rawValue: name) else { throw UnknownTool(name: name) }
        let input = try MCPTools.Input(parameters["arguments"] ?? [:], for: tool)
        let service = AgentService(
            desktop: desktop, store: store, source: "mcp", confirm: { [self] in try confirm($0) })

        let output: JSONValue
        switch tool {
        case .listApps:
            output = try JSONValue(encoding: service.apps())
        case .listElements:
            output = try JSONValue(
                encoding: service.list(app: input.required("app"), query: input.string("query")))
        case .clickElement:
            let choice: AgentService.Choice
            switch (try input.string("label"), try input.string("query")) {
            case (let label?, nil): choice = .label(label)
            case (nil, let query?): choice = .query(query)
            default: throw MCPTools.usage("Pass either label or query.")
            }
            let action: ClickAction =
                switch try input.string("action") ?? "click" {
                case "click": .click
                case "right_click": .rightClick
                case "double_click": .doubleClick
                case "move": .move
                default: throw MCPTools.usage("Unknown action.")
                }
            let expected = try input.string("expected_title")
            if case .label = choice, expected == nil {
                throw MCPTools.usage("With a label, also pass expected_title from list_elements.")
            }
            output = try JSONValue(
                encoding: service.click(
                    choice, app: input.required("app"), action: action, expected: expected))
        case .typeText:
            output = try JSONValue(
                encoding: service.type(input.required("text"), app: input.required("app")))
        case .scroll:
            guard let direction = AgentService.ScrollDirection(rawValue: try input.required("direction"))
            else { throw MCPTools.usage("Unknown direction.") }
            guard let area = Int(exactly: try input.number("area") ?? 1) else {
                throw MCPTools.usage("area has to be a whole number.")
            }
            output = try JSONValue(
                encoding: service.scroll(
                    direction, app: input.required("app"), area: area, pages: input.number("pages") ?? 0.5))
        case .focusApp:
            output = try JSONValue(encoding: service.focus(app: input.required("app")))
        }
        return [
            "structuredContent": output,
            "content": [["type": "text", "text": .string(try JSON.line(output))]],
        ]
    }
}
