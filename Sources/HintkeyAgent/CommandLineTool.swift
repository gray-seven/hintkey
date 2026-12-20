import Foundation
import HintkeyCore

/// The `hintkey` command.
@MainActor
public struct CommandLineTool {
    /// The terminal, or a pretend one in tests.
    public struct Terminal {
        /// Someone can read a question and answer it.
        public var isInteractive: Bool
        public var readLine: () -> String?
        public var readAll: () -> Data
        public var write: (String) -> Void
        public var writeError: (String) -> Void

        public init(
            isInteractive: Bool, readLine: @escaping () -> String?, readAll: @escaping () -> Data,
            write: @escaping (String) -> Void, writeError: @escaping (String) -> Void
        ) {
            self.isInteractive = isInteractive
            self.readLine = readLine
            self.readAll = readAll
            self.write = write
            self.writeError = writeError
        }

        public static var standard: Terminal {
            Terminal(
                isInteractive: isatty(STDIN_FILENO) == 1 && isatty(STDERR_FILENO) == 1,
                readLine: { Swift.readLine() },
                readAll: { FileHandle.standardInput.readDataToEndOfFile() },
                write: { FileHandle.standardOutput.write(Data("\($0)\n".utf8)) },
                writeError: { FileHandle.standardError.write(Data("\($0)\n".utf8)) })
        }
    }

    struct Report: Encodable {
        struct Accessibility: Encodable {
            var granted: Bool
            /// Where the switch is, if it has to be turned on.
            var pane: String?
            var `switch`: String?
        }
        var schema = AgentService.schemaVersion
        var ok: Bool
        var version: String
        var accessibility: Accessibility
        var allowedApps: [String]
        var log: String
    }

    private struct Failure: Encodable {
        struct Detail: Encodable { var code, message, fix: String }
        var schema = AgentService.schemaVersion
        var error: Detail
    }

    let desktop: any Desktop
    let store: AgentStore
    let terminal: Terminal
    let version: String
    /// The app macOS grants the permission to: the terminal or the agent this was started from.
    let host: String?

    public init(
        desktop: any Desktop, store: AgentStore, terminal: Terminal, version: String, host: String?
    ) {
        self.desktop = desktop
        self.store = store
        self.terminal = terminal
        self.version = version
        self.host = host
    }

    /// Returns the exit code.
    public func run(_ arguments: [String]) -> Int32 {
        let options = arguments.prefix { $0 != "--" }
        do {
            return try run(command: arguments.first, Array(arguments.dropFirst()), options: Array(options))
        } catch {
            let error =
                error as? AgentError
                ?? AgentError(.failed, error.localizedDescription, fix: "Run `hintkey doctor`.")
            let detail = Failure.Detail(code: error.code.rawValue, message: error.message, fix: error.fix)
            if options.contains("--json"), let line = try? JSON.line(Failure(error: detail)) {
                terminal.writeError(line)
            } else {
                terminal.writeError("hintkey: \(error.message)\n\(error.fix)")
            }
            return error.code.exitStatus
        }
    }

    private func run(command: String?, _ rest: [String], options: [String]) throws -> Int32 {
        let wantsHelp = options.contains("--help") || options.contains("-h") || command == "help"
        if wantsHelp {
            let topic = command == "help" ? rest.first : command
            if let topic, !topic.hasPrefix("-"), !Help.commands.contains(topic) { throw unknown(topic) }
            terminal.write(Help.text(for: topic))
            return 0
        }
        switch command {
        case nil:
            terminal.writeError(Help.text(for: nil))
            return AgentError.Code.usage.exitStatus
        case "--version": terminal.write("hintkey \(version)")
        case "apps": try apps(rest)
        case "list": try list(rest)
        case "click": try click(rest)
        case "type": try type(rest)
        case "scroll": try scroll(rest)
        case "focus":
            let arguments = try parse(rest, isAction: true)
            try expect(arguments, count: 0, "focus takes no arguments besides options.")
            try report(service(arguments).focus(app: app(arguments)), arguments, "Brought to the front")
        case "doctor": return try doctor(rest)
        case "mcp":
            let arguments = try Arguments(rest, options: [], flags: ["--yes"])
            try expect(arguments, count: 0, "mcp takes no arguments besides --yes.")
            MCPServer(
                desktop: desktop, store: store, version: version, skipsQuestions: arguments.has("--yes"),
                readLine: terminal.readLine, write: terminal.write
            ).run()
        case let other?: throw unknown(other)
        }
        return 0
    }

    private func unknown(_ command: String) -> AgentError {
        Arguments.error("There is no command “\(AgentService.printable(command))”.")
    }

    // MARK: Commands

    private func apps(_ rest: [String]) throws {
        let arguments = try Arguments(rest, options: [], flags: ["--json"])
        guard let verb = arguments.positional.first else {
            let list = service(arguments).apps()
            if arguments.has("--json") { return terminal.write(try JSON.line(list)) }
            for app in list.apps {
                terminal.write("\(app.allowed ? "allowed" : "-      ")  \(app.bundleId)  \(clean(app.name))")
            }
            return
        }
        guard ["allow", "remove"].contains(verb), arguments.positional.count == 2 else {
            throw Arguments.error("Expected `apps allow <app>` or `apps remove <app>`.")
        }
        let name = arguments.positional[1]
        let running = desktop.apps()
        func isSame(_ other: String) -> Bool { other.caseInsensitiveCompare(name) == .orderedSame }
        let matches = Set(running.filter { isSame($0.bundleID) || isSame($0.name) }.map(\.bundleID))
        if matches.count > 1 {
            throw AgentError(
                .ambiguous, "Several running apps are called “\(clean(name))”.",
                fix: "Use a bundle identifier: \(matches.sorted().joined(separator: ", "))")
        }
        let isIdentifier =
            name.contains(".")
            && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-._".contains($0)) }
        guard let bundleID = matches.first ?? (isIdentifier ? name : nil) else {
            throw AgentError(
                .notFound, "“\(clean(name))” is not running.",
                fix: "Start it, or use its bundle identifier.")
        }
        if verb == "allow" {
            // No --yes here. Otherwise an agent could let itself in.
            guard terminal.isInteractive else {
                throw AgentError(
                    .confirmationRequired, "Only a person can allow an app.",
                    fix: "Ask them to run this in a terminal: hintkey apps allow \(bundleID)")
            }
            try ask("Let agents read the screen of \(bundleID), click and type in it?")
        }
        try store.setAllowed(bundleID, verb == "allow")
        let now = store.allowedApps()
        if arguments.has("--json") {
            struct Allowed: Encodable {
                var schema = AgentService.schemaVersion
                var allowedApps: [String]
            }
            return terminal.write(try JSON.line(Allowed(allowedApps: now)))
        }
        terminal.write("Allowed apps: \(now.isEmpty ? "none" : now.joined(separator: ", "))")
    }

    private func list(_ rest: [String]) throws {
        let arguments = try parse(rest, options: ["--query"])
        try expect(arguments, count: 0, "list takes no arguments besides options.")
        let list = try service(arguments).list(app: app(arguments), query: arguments["--query"])
        if arguments.has("--json") { return terminal.write(try JSON.line(list)) }
        for element in list.elements {
            terminal.write("\(element.label)\t\(element.role)\t\(clean(element.title))")
        }
        if !list.complete { terminal.writeError("The app answered too slowly. Some elements are missing.") }
    }

    private func click(_ rest: [String]) throws {
        let arguments = try parse(
            rest, options: ["--label", "--query", "--expect"], flags: ["--right", "--double", "--move"],
            isAction: true)
        var choices = arguments.positional.map(AgentService.Choice.either)
        if let label = arguments["--label"] { choices.append(.label(label)) }
        if let query = arguments["--query"] { choices.append(.query(query)) }
        guard choices.count == 1 else {
            throw Arguments.error("click needs exactly one label or title. Quote titles with spaces.")
        }
        let actions: [(String, ClickAction)] = [
            ("--right", .rightClick), ("--double", .doubleClick), ("--move", .move),
        ]
        let chosen = actions.filter { arguments.has($0.0) }
        guard chosen.count <= 1 else {
            throw Arguments.error("Use only one of --right, --double and --move.")
        }
        let result = try service(arguments).click(
            choices[0], app: app(arguments), action: chosen.first?.1 ?? .click,
            expected: arguments["--expect"])
        try report(result, arguments, chosen.first?.1 == .move ? "Moved to" : "Clicked")
    }

    private func type(_ rest: [String]) throws {
        let arguments = try parse(rest, flags: ["--stdin"], isAction: true)
        let text: String
        if arguments.has("--stdin") {
            try expect(arguments, count: 0, "With --stdin there must be no text argument.")
            guard let read = String(data: terminal.readAll(), encoding: .utf8) else {
                throw Arguments.error("The text is not valid UTF-8.")
            }
            text = read
        } else {
            try expect(arguments, count: 1, "type needs exactly one text. Quote text with spaces.")
            text = arguments.positional[0]
        }
        try report(service(arguments).type(text, app: app(arguments)), arguments, "Typed")
    }

    private func scroll(_ rest: [String]) throws {
        let arguments = try parse(rest, options: ["--area", "--pages"], isAction: true)
        guard arguments.positional.count == 1,
            let direction = AgentService.ScrollDirection(rawValue: arguments.positional[0])
        else { throw Arguments.error("scroll needs one of up, down, left, right, top and bottom.") }
        guard let area = Int(arguments["--area"] ?? "1"), let pages = Double(arguments["--pages"] ?? "0.5")
        else { throw Arguments.error("--area and --pages need numbers.") }
        try report(
            service(arguments).scroll(direction, app: app(arguments), area: area, pages: pages), arguments,
            "Scrolled")
    }

    private func doctor(_ rest: [String]) throws -> Int32 {
        let arguments = try Arguments(rest, options: [], flags: ["--json"])
        try expect(arguments, count: 0, "doctor takes no arguments besides --json.")
        let isTrusted = desktop.isTrusted
        let pane = "System Settings > Privacy & Security > Accessibility"
        let report = Report(
            ok: isTrusted, version: version,
            accessibility: .init(
                granted: isTrusted, pane: isTrusted ? nil : pane, switch: isTrusted ? nil : host),
            allowedApps: store.allowedApps(), log: store.logFile.path)
        if arguments.has("--json") {
            terminal.write(try JSON.line(report))
        } else {
            terminal.write("hintkey \(version)")
            if isTrusted {
                terminal.write("Accessibility permission: granted")
            } else {
                terminal.write("Accessibility permission: MISSING")
                terminal.write("  A person has to open \(pane)")
                terminal.write(
                    "  and turn on the switch for \(host ?? "the app this command was started from").")
                terminal.write("  macOS grants it to the app that runs hintkey, not to hintkey itself.")
            }
            terminal.write(
                "Allowed apps: \(report.allowedApps.isEmpty ? "none. A person can run: hintkey apps allow <app>" : report.allowedApps.joined(separator: ", "))"
            )
            terminal.write("Log: \(report.log)")
        }
        return isTrusted ? 0 : AgentError.Code.permissionMissing.exitStatus
    }

    // MARK: Helpers

    private func parse(
        _ rest: [String], options: Set<String> = [], flags: Set<String> = [], isAction: Bool = false
    ) throws -> Arguments {
        try Arguments(
            rest, options: options.union(["--app"]),
            flags: flags.union(["--json"]).union(isAction ? ["--yes", "--non-interactive"] : []))
    }

    private func expect(_ arguments: Arguments, count: Int, _ message: String) throws {
        guard arguments.positional.count == count else { throw Arguments.error(message) }
    }

    private func app(_ arguments: Arguments) throws -> String {
        guard let app = arguments["--app"], !app.isEmpty else { throw Arguments.error("--app is missing.") }
        return app
    }

    private func service(_ arguments: Arguments) -> AgentService {
        AgentService(desktop: desktop, store: store, source: "cli") { question in
            if arguments.has("--yes") { return }
            guard terminal.isInteractive, !arguments.has("--non-interactive") else {
                throw AgentError(
                    .confirmationRequired, "A person has to confirm this: \(question)",
                    fix: "Run it in a terminal. If the person agreed to skip questions, add --yes.")
            }
            try ask(question)
        }
    }

    private func ask(_ question: String) throws {
        terminal.writeError("\(question) [y/N]")
        let answer = terminal.readLine()?.trimmingCharacters(in: .whitespaces).lowercased()
        guard answer == "y" || answer == "yes" else {
            throw AgentError(.declined, "Not confirmed.", fix: "Nothing was done.")
        }
    }

    private func report(_ result: AgentService.ActionResult, _ arguments: Arguments, _ verb: String) throws {
        if arguments.has("--json") { return terminal.write(try JSON.line(result)) }
        let title = result.element.map { " \($0.title.isEmpty ? $0.role : "“\(clean($0.title))”")" } ?? ""
        terminal.write("\(verb)\(title) in \(clean(result.app.name)).")
    }

    private func clean(_ text: String) -> String { AgentService.printable(text) }
}
