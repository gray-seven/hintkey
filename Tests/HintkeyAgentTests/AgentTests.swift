import CoreGraphics
import Foundation
import Testing

@testable import HintkeyAgent
@testable import HintkeyCore

/// A pretend screen. Nothing here touches the real pointer or keyboard.
@MainActor
final class FakeDesktop: Desktop {
    enum Event: Equatable {
        case front(String)
        case mouse(ClickAction, CGPoint)
        case scroll(Int, Int)
        case typed(String)
    }

    var isTrusted = true
    var isInputMethodActive = false
    var running = [
        AgentApp(bundleID: "com.example.Mail", name: "Mail", pid: 10),
        AgentApp(bundleID: "com.example.bank", name: "Bank", pid: 11),
    ]
    /// One result per scan. The last one stays.
    var scans: [ScanResult] = []
    var isCovered = false
    var events: [Event] = []

    func apps() -> [AgentApp] { running }
    func scan(_ app: AgentApp) -> ScanResult {
        scans.count > 1 ? scans.removeFirst() : scans.first ?? ScanResult()
    }
    func bringToFront(_ app: AgentApp) -> Bool {
        events.append(.front(app.name))
        return true
    }
    func reaches(_ app: AgentApp, at point: CGPoint) -> Bool { !isCovered }
    func perform(_ action: ClickAction, at point: CGPoint) { events.append(.mouse(action, point)) }
    func scroll(dx: Int, dy: Int) { events.append(.scroll(dx, dy)) }
    func type(_ text: String) { events.append(.typed(text)) }
}

@MainActor
final class Fixture {
    let desktop = FakeDesktop()
    let store: AgentStore
    var answers: [String] = []
    var input = Data()
    var isInteractive = false
    var output: [String] = []
    var errors: [String] = []

    init(allowed: [String] = ["com.example.mail"]) throws {
        store = AgentStore(
            folder: FileManager.default.temporaryDirectory.appendingPathComponent(
                "hintkey-\(UUID().uuidString)"))
        for app in allowed { try store.setAllowed(app, true) }
        desktop.scans = [Self.screen(["Send", "Delete", "Delete all", "", "j"])]
    }

    deinit { try? FileManager.default.removeItem(at: store.folder) }

    static func screen(_ titles: [String]) -> ScanResult {
        var scan = ScanResult()
        scan.targets = titles.enumerated().map {
            let frame = CGRect(x: 10, y: CGFloat($0.offset) * 30, width: 80, height: 20)
            return Target(
                role: "AXButton", title: $0.element, frame: frame, clickPoint: CGPoint(x: 50, y: frame.midY))
        }
        scan.scrollRegions = [
            ScrollRegion(
                frame: CGRect(x: 0, y: 0, width: 400, height: 600), center: CGPoint(x: 200, y: 300))
        ]
        return scan
    }

    func run(_ arguments: String...) -> Int32 {
        output = []
        errors = []
        let terminal = CommandLineTool.Terminal(
            isInteractive: isInteractive,
            readLine: { self.answers.isEmpty ? nil : self.answers.removeFirst() }, readAll: { self.input },
            write: { self.output.append($0) }, writeError: { self.errors.append($0) })
        return CommandLineTool(
            desktop: desktop, store: store, terminal: terminal, version: "1.2.3", host: "Terminal"
        ).run(arguments)
    }

    func json(_ line: String) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(line.utf8))
    }

    var log: String { (try? String(contentsOf: store.logFile, encoding: .utf8)) ?? "" }
}

@MainActor
@Suite struct CommandLineTests {
    @Test func listsAsJSON() throws {
        let fixture = try Fixture()
        #expect(fixture.run("list", "--app", "Mail", "--json") == 0)
        let json = try fixture.json(fixture.output[0])
        #expect(json["schema"] == 1)
        #expect(json["complete"] == true)
        #expect(json["app"] == ["bundle_id": "com.example.Mail", "name": "Mail", "allowed": true])
        guard case .array(let elements)? = json["elements"] else {
            Issue.record("No elements")
            return
        }
        #expect(elements.count == 5)
        #expect(
            elements[0] == [
                "label": "f", "role": "AXButton", "title": "Send",
                "frame": ["x": 10, "y": 0, "width": 80, "height": 20],
            ])
        #expect(
            json["scroll_areas"] == [
                ["number": 1, "frame": ["x": 0, "y": 0, "width": 400, "height": 600]]
            ])
        #expect(fixture.desktop.events.isEmpty, "Reading must not move anything")
    }

    @Test func onlyAllowedAppsCanBeReadOrUsed() throws {
        let fixture = try Fixture()
        for command in [["list"], ["click", "f", "--yes"], ["type", "x", "--yes"], ["focus", "--yes"]] {
            let status = fixture.run(
                command[0], command.dropFirst().first ?? "--json", "--app", "Bank", "--json")
            #expect(status == AgentError.Code.appNotAllowed.exitStatus || command[0] == "focus")
        }
        #expect(fixture.run("focus", "--yes", "--app", "Bank", "--json") == 4)
        #expect(try fixture.json(fixture.errors[0])["error"]?["code"] == "app_not_allowed")
        #expect(fixture.desktop.events.isEmpty)
        #expect(fixture.log.contains("refused"))
    }

    @Test func actionsNeedAPersonOrYes() throws {
        let fixture = try Fixture()
        #expect(fixture.run("click", "f", "--app", "Mail") == 5)
        #expect(fixture.desktop.events.isEmpty)

        fixture.isInteractive = true
        #expect(fixture.run("click", "f", "--app", "Mail", "--non-interactive") == 5)
        fixture.answers = ["n"]
        #expect(fixture.run("click", "f", "--app", "Mail") == 6)
        // Just Return, and end of input.
        fixture.answers = [""]
        #expect(fixture.run("click", "f", "--app", "Mail") == 6)
        #expect(fixture.run("click", "f", "--app", "Mail") == 6)
        #expect(fixture.desktop.events.isEmpty)

        fixture.answers = ["y"]
        #expect(fixture.run("click", "f", "--app", "Mail") == 0)
        #expect(fixture.errors == ["Click “Send” (Button) in Mail? [y/N]"])
        #expect(fixture.desktop.events == [.front("Mail"), .mouse(.click, CGPoint(x: 50, y: 10))])
    }

    @Test func choosesByLabelOrTitle() throws {
        let fixture = try Fixture()
        let point = { (row: CGFloat) in CGPoint(x: 50, y: row * 30 + 10) }
        #expect(fixture.run("click", "send", "--app", "Mail", "--yes", "--right") == 0)
        #expect(fixture.desktop.events.last == .mouse(.rightClick, point(0)))
        // The exact title wins over one that contains it.
        #expect(fixture.run("click", "Delete", "--app", "com.example.mail", "--yes") == 0)
        #expect(fixture.desktop.events.last == .mouse(.click, point(1)))
        #expect(fixture.run("click", "del", "--app", "Mail", "--yes") == 8)
        #expect(fixture.run("click", "nothing", "--app", "Mail", "--yes") == 7)
        #expect(fixture.run("click", "", "--app", "Mail", "--yes") == 7)
        // “j” is the label of Delete and the title of another button.
        #expect(fixture.run("click", "j", "--app", "Mail", "--yes") == 8)
        #expect(fixture.run("click", "--label", "j", "--app", "Mail", "--yes") == 0)
        #expect(fixture.desktop.events.last == .mouse(.click, point(1)))
        #expect(fixture.run("click", "--query", "j", "--app", "Mail", "--yes", "--move") == 0)
        #expect(fixture.desktop.events.last == .mouse(.move, point(4)))
    }

    @Test func nothingIsClickedWhenTheScreenChanged() throws {
        let fixture = try Fixture()
        #expect(fixture.run("click", "f", "--expect", "Reply", "--app", "Mail", "--yes") == 9)
        // Between the question and the click, another button took the place.
        fixture.desktop.scans = [Fixture.screen(["Send"]), Fixture.screen(["Delete all"])]
        #expect(fixture.run("click", "f", "--expect", "send", "--app", "Mail", "--yes") == 9)
        fixture.desktop.scans = [Fixture.screen(["Send"])]
        fixture.desktop.isCovered = true
        #expect(fixture.run("click", "f", "--app", "Mail", "--yes") == 9)
        #expect(fixture.run("scroll", "down", "--app", "Mail", "--yes") == 9)
        #expect(!fixture.desktop.events.contains { if case .mouse = $0 { true } else { false } })
    }

    @Test func typedTextAndTitlesAreNotLogged() throws {
        let fixture = try Fixture()
        fixture.desktop.scans = [Fixture.screen(["zebra secret"])]
        #expect(fixture.run("type", "hunter2", "--app", "Mail", "--yes") == 0)
        #expect(fixture.run("click", "--query", "zebra", "--app", "Mail", "--yes") == 0)
        #expect(fixture.run("click", "--query", "giraffe", "--app", "Mail", "--yes") == 7)
        fixture.input = Data("from stdin".utf8)
        #expect(fixture.run("type", "--stdin", "--app", "Mail", "--yes") == 0)
        #expect(
            fixture.desktop.events.filter { if case .typed = $0 { true } else { false } }
                == [.typed("hunter2"), .typed("from stdin")])
        for word in ["hunter2", "zebra", "giraffe", "stdin"] { #expect(!fixture.log.contains(word)) }
        let lines = fixture.log.split(separator: "\n")
        #expect(lines.count == 4)
        let first = try fixture.json(String(lines[0]))
        #expect(first["action"] == "type")
        #expect(first["detail"] == "7 characters")
        #expect(first["outcome"] == "done")
        #expect(first["source"] == "cli")
        let mode = try FileManager.default.attributesOfItem(atPath: fixture.store.logFile.path)
        #expect(mode[.posixPermissions] as? Int == 0o600)
    }

    @Test func whatCannotBeLoggedIsNotDone() throws {
        let fixture = try Fixture()
        try FileManager.default.createDirectory(at: fixture.store.logFile, withIntermediateDirectories: true)
        #expect(fixture.run("type", "x", "--app", "Mail", "--yes") == 1)
        #expect(fixture.desktop.events.isEmpty)
    }

    @Test func typingRefusesWhatWouldGoWrong() throws {
        let fixture = try Fixture()
        #expect(fixture.run("type", "a\u{1B}[2J", "--app", "Mail", "--yes") == 2)
        #expect(fixture.run("type", "", "--app", "Mail", "--yes") == 2)
        fixture.desktop.isInputMethodActive = true
        #expect(fixture.run("type", "a", "--app", "Mail", "--yes") == 1)
        #expect(fixture.desktop.events.isEmpty)
    }

    @Test func scrolls() throws {
        let fixture = try Fixture()
        #expect(fixture.run("scroll", "down", "--app", "Mail", "--yes", "--pages=2") == 0)
        #expect(
            fixture.desktop.events == [
                .front("Mail"), .mouse(.move, CGPoint(x: 200, y: 300)), .scroll(0, 1200),
            ])
        #expect(fixture.run("scroll", "left", "--app", "Mail", "--yes") == 0)
        #expect(fixture.desktop.events.last == .scroll(-200, 0))
        #expect(fixture.run("scroll", "down", "--app", "Mail", "--yes", "--area", "2") == 7)
        #expect(fixture.run("scroll", "down", "--app", "Mail", "--yes", "--pages", "nan") == 2)
        #expect(fixture.run("scroll", "sideways", "--app", "Mail", "--yes") == 2)
    }

    @Test func onlyAPersonCanAllowAnApp() throws {
        let fixture = try Fixture(allowed: [])
        #expect(fixture.run("apps", "allow", "Bank") == 5)
        #expect(fixture.run("apps", "allow", "Bank", "--yes") == 2)
        #expect(fixture.store.allowedApps().isEmpty)
        fixture.isInteractive = true
        fixture.answers = ["no", "y"]
        #expect(fixture.run("apps", "allow", "Bank") == 6)
        #expect(fixture.run("apps", "allow", "Bank") == 0)
        #expect(fixture.store.allowedApps() == ["com.example.bank"])
        #expect(fixture.run("apps", "--json") == 0)
        #expect(fixture.output[0].contains(#"{"allowed":true,"bundle_id":"com.example.bank","name":"Bank"}"#))
        fixture.desktop.running.append(
            AgentApp(bundleID: "com.example.agent", name: "Agent", pid: 12, isInDock: false))
        #expect(fixture.run("apps") == 0)
        #expect(fixture.output.count == 2)
        #expect(fixture.run("apps", "remove", "com.example.BANK") == 0)
        #expect(fixture.store.allowedApps().isEmpty)
        #expect(fixture.run("apps", "allow", "not running") == 7)
    }

    @Test func doctorNamesTheSwitch() throws {
        let fixture = try Fixture()
        #expect(fixture.run("doctor") == 0)
        fixture.desktop.isTrusted = false
        #expect(fixture.run("doctor", "--json") == 3)
        let json = try fixture.json(fixture.output[0])
        #expect(json["ok"] == false)
        #expect(json["accessibility"]?["switch"] == "Terminal")
        #expect(json["accessibility"]?["pane"] == "System Settings > Privacy & Security > Accessibility")
        #expect(json["allowed_apps"] == ["com.example.mail"])
        #expect(fixture.run("list", "--app", "Mail") == 3)
        #expect(fixture.run("click", "f", "--app", "Mail", "--yes") == 3)
    }

    @Test func helpAndMistakes() throws {
        let fixture = try Fixture()
        #expect(fixture.run("--version") == 0)
        #expect(fixture.output == ["hintkey 1.2.3"])
        #expect(fixture.run("--help") == 0)
        for code in AgentError.Code.allCases {
            #expect(fixture.output[0].contains("\(code.exitStatus)  \(code.rawValue)"))
        }
        #expect(Set(AgentError.Code.allCases.map(\.exitStatus)).count == AgentError.Code.allCases.count)
        for command in Help.commands {
            #expect(fixture.run(command, "--help") == 0)
            #expect(fixture.output[0].contains("usage: hintkey \(command)"))
        }
        #expect(fixture.run() == 2)
        #expect(fixture.run("explode") == 2)
        // A misspelled safety option must not be ignored.
        #expect(fixture.run("click", "f", "--app", "Mail", "--yes", "--non-interactiv") == 2)
        #expect(fixture.run("click", "f", "--yes") == 2)
        #expect(fixture.run("click", "f", "j", "--app", "Mail", "--yes") == 2)
        #expect(fixture.run("list", "--app") == 2)
        #expect(fixture.run("list", "--app", "Nope", "--json") == 7)
        #expect(fixture.run("type", "--yes", "--app", "Mail", "--", "--help") == 0)
        #expect(fixture.desktop.events.last == .typed("--help"))
    }

    @Test func questionsCannotBeForged() throws {
        let fixture = try Fixture()
        fixture.desktop.scans = [Fixture.screen(["OK\u{1B}[2K\nClick “Cancel”\u{202E}"])]
        fixture.isInteractive = true
        _ = fixture.run("click", "f", "--app", "Mail")
        #expect(fixture.errors[0] == "Click “OK�[2K⏎Click “Cancel”�” (Button) in Mail? [y/N]")
    }
}

@MainActor
@Suite struct MCPTests {
    /// Runs a whole conversation. `answer` replies to what the server sends.
    private func talk(
        _ fixture: Fixture, _ messages: [String], arguments: [String] = ["mcp"],
        answer: @escaping (JSONValue) -> String? = { _ in nil }
    ) throws -> [JSONValue] {
        var queue = messages
        var replies: [JSONValue] = []
        let terminal = CommandLineTool.Terminal(
            isInteractive: false, readLine: { queue.isEmpty ? nil : queue.removeFirst() },
            readAll: { Data() },
            write: { line in
                guard let message = try? fixture.json(line) else { return }
                replies.append(message)
                if let reply = answer(message) { queue.insert(reply, at: 0) }
            }, writeError: { _ in })
        let status = CommandLineTool(
            desktop: fixture.desktop, store: fixture.store, terminal: terminal, version: "1.2.3", host: nil
        ).run(arguments)
        #expect(status == 0)
        return replies
    }

    private func hello(_ capabilities: String = #"{"elicitation":{}}"#) -> String {
        #"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":\#(capabilities),"clientInfo":{"name":"t","version":"1"}}}"#
    }

    private func call(_ id: Int, _ tool: String, _ arguments: String) -> String {
        #"{"jsonrpc":"2.0","id":\#(id),"method":"tools/call","params":{"name":"\#(tool)","arguments":\#(arguments)}}"#
    }

    private func reply(_ message: JSONValue, _ action: String) -> String? {
        guard message["method"] == "elicitation/create", let id = message["id"]?.string else { return nil }
        return #"{"jsonrpc":"2.0","id":"\#(id)","result":{"action":"\#(action)","content":{}}}"#
    }

    private let send = #"{"app":"Mail","label":"f","expected_title":"Send"}"#

    @Test func introducesItself() throws {
        let replies = try talk(
            Fixture(),
            [
                hello(), #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#,
                #"{"jsonrpc":"2.0","id":"a","method":"tools/list"}"#,
                #"{"jsonrpc":"2.0","id":2,"method":"ping"}"#,
                #"{"jsonrpc":"2.0","id":3,"method":"resources/list"}"#, "garbage",
            ])
        #expect(replies.count == 5)
        #expect(replies[0]["result"]?["protocolVersion"] == "2025-06-18")
        #expect(replies[0]["result"]?["serverInfo"]?["version"] == "1.2.3")
        #expect(replies[1]["id"] == "a")
        guard case .array(let tools)? = replies[1]["result"]?["tools"] else {
            Issue.record("No tools")
            return
        }
        #expect(tools.compactMap { $0["name"]?.string } == MCPTools.Name.allCases.map(\.rawValue))
        for tool in tools {
            let isReading = tool["name"]?.string?.hasPrefix("list_") == true
            #expect(tool["annotations"]?["readOnlyHint"] == .bool(isReading))
            #expect(tool["inputSchema"]?["type"] == "object")
        }
        #expect(replies[2]["result"] == [:])
        #expect(replies[3]["error"]?["code"] == -32601)
        #expect(replies[4]["error"]?["code"] == -32700)
    }

    @Test func readsWithoutAsking() throws {
        let replies = try talk(
            Fixture(),
            [hello(), call(1, "list_elements", #"{"app":"Mail","query":"all"}"#), call(2, "list_apps", "{}")])
        #expect(replies.count == 3)
        guard case .array(let elements)? = replies[1]["result"]?["structuredContent"]?["elements"] else {
            Issue.record("No elements")
            return
        }
        #expect(elements.map { $0["title"] } == ["Delete all"])
        // Filtering does not change labels.
        #expect(elements[0]["label"] == "d")
    }

    @Test func asksBeforeActing() throws {
        let fixture = try Fixture()
        var question: String?
        let replies = try talk(fixture, [hello(), call(1, "click_element", send)]) { message in
            question = question ?? message["params"]?["message"]?.string
            return self.reply(message, "accept")
        }
        #expect(question == "Click “Send” (Button) in Mail?")
        #expect(replies.last?["result"]?["structuredContent"]?["element"]?["title"] == "Send")
        #expect(fixture.desktop.events.count == 2)
        #expect(fixture.log.contains(#""source":"mcp""#))
    }

    @Test func noAnswerMeansNo() throws {
        for action in ["decline", "cancel", "maybe"] {
            let fixture = try Fixture()
            let replies = try talk(fixture, [hello(), call(1, "click_element", send)]) {
                self.reply($0, action)
            }
            #expect(replies.last?["result"]?["isError"] == true)
            #expect(fixture.desktop.events.isEmpty)
            #expect(fixture.log.contains("declined"))
        }
        // The client hangs up, or cancels the call.
        for rest in [[], [#"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":1}}"#]]
        {
            let fixture = try Fixture()
            _ = try talk(fixture, [hello(), call(1, "click_element", send)] + rest)
            #expect(fixture.desktop.events.isEmpty)
        }
    }

    @Test func clientsThatCannotAskCannotAct() throws {
        for capabilities in ["{}", #"{"elicitation":{"url":{}}}"#] {
            let fixture = try Fixture()
            let replies = try talk(fixture, [hello(capabilities), call(1, "click_element", send)])
            #expect(replies.count == 2)
            #expect(replies[1]["result"]?["isError"] == true)
            #expect(fixture.desktop.events.isEmpty)
        }
    }

    @Test func yesSkipsTheQuestionButNotTheList() throws {
        let fixture = try Fixture()
        let replies = try talk(
            fixture,
            [
                hello("{}"), call(1, "type_text", #"{"app":"Mail","text":"hi"}"#),
                call(2, "type_text", #"{"app":"Bank","text":"hi"}"#),
            ], arguments: ["mcp", "--yes"])
        #expect(replies[1]["result"]?["isError"] == nil)
        #expect(replies[2]["result"]?["isError"] == true)
        #expect(fixture.desktop.events == [.front("Mail"), .typed("hi")])
    }

    @Test func otherRequestsWaitForTheAnswer() throws {
        let fixture = try Fixture()
        var asked = false
        let replies = try talk(
            fixture,
            [
                hello(), call(1, "focus_app", #"{"app":"Mail"}"#),
                #"{"jsonrpc":"2.0","id":8,"method":"ping"}"#,
                call(2, "list_apps", "{}"),
                #"{"jsonrpc":"2.0","id":"question-1","result":{"action":"accept"}}"#,
            ]
        ) { message in
            asked = asked || message["method"] == "elicitation/create"
            return nil
        }
        #expect(asked)
        #expect(replies.map { $0["id"] } == [0, "question-1", 8, 1, 2])
        #expect(fixture.desktop.events == [.front("Mail")])
    }

    @Test func rejectsWrongArguments() throws {
        let fixture = try Fixture()
        let replies = try talk(
            fixture,
            [
                hello(), call(1, "click_element", #"{"app":"Mail","label":"f"}"#),
                call(2, "click_element", #"{"app":"Mail","label":"f","query":"x"}"#),
                call(3, "click_element", #"{"app":"Mail","query":"Send","confirm":false}"#),
                call(4, "type_text", #"{"app":"Mail","text":5}"#),
                call(5, "scroll", #"{"app":"Mail","direction":"down","area":1e300}"#),
                call(6, "scroll", #"{"app":"Mail","direction":"down","area":0}"#), call(7, "explode", "{}"),
            ], arguments: ["mcp", "--yes"])
        for index in 1...6 { #expect(replies[index]["result"]?["isError"] == true, "call \(index)") }
        #expect(replies[7]["error"]?["code"] == -32602)
        #expect(fixture.desktop.events.isEmpty)
    }
}

@Suite struct TextSynthesizerTests {
    @Test func splitsTextIntoKeyEvents() {
        let family = "👨‍👩‍👧‍👦"
        let strokes = TextSynthesizer.strokes("Xin chào các bạn \(family)\(family)\nb\tc\r\n")
        let text = strokes.map { stroke in
            switch stroke {
            case .text(let units):
                #expect(units.count <= 20)
                return String(decoding: units, as: UTF16.self)
            case .key(KeyCode.returnKey): return "\n"
            case .key: return "\t"
            }
        }
        #expect(text.joined() == "Xin chào các bạn \(family)\(family)\nb\tc\n")
        #expect(text.contains(family), "Characters stay whole")
    }
}
