import CoreGraphics
import Foundation
import HintkeyCore

/// Everything an agent can do. The command line tool and the MCP server only translate.
///
/// Every action goes through the same steps: permission, list of allowed apps, confirmation, a second look at
/// the screen, log.
@MainActor
public struct AgentService {
    /// Version of all JSON this tool writes. Adding fields keeps it, anything else raises it.
    public nonisolated static let schemaVersion = 1

    public struct AppInfo: Encodable, Equatable, Sendable {
        public var bundleId: String
        public var name: String
        public var allowed: Bool
    }

    public struct Frame: Encodable, Equatable, Sendable {
        public var x, y, width, height: Double

        init(_ rect: CGRect) {
            func short(_ value: CGFloat) -> Double { (Double(value) * 10).rounded() / 10 }
            x = short(rect.minX)
            y = short(rect.minY)
            width = short(rect.width)
            height = short(rect.height)
        }
    }

    public struct Element: Encodable, Equatable, Sendable {
        public var label: String
        public var role: String
        public var title: String
        public var frame: Frame
    }

    public struct ScrollArea: Encodable, Equatable, Sendable {
        public var number: Int
        public var frame: Frame
    }

    public struct AppList: Encodable, Equatable, Sendable {
        public var schema = schemaVersion
        public var apps: [AppInfo]
    }

    public struct ElementList: Encodable, Equatable, Sendable {
        public var schema = schemaVersion
        public var app: AppInfo
        /// False if the app answered too slowly and elements are missing.
        public var complete: Bool
        public var elements: [Element]
        public var scrollAreas: [ScrollArea]
    }

    public struct ActionResult: Encodable, Equatable, Sendable {
        public var schema = schemaVersion
        public var action: String
        public var app: AppInfo
        /// What was clicked.
        public var element: Element?
    }

    /// What to click.
    public enum Choice: Equatable, Sendable {
        case label(String)
        case query(String)
        /// A label if there is one, otherwise a title.
        case either(String)
    }

    public enum ScrollDirection: String, CaseIterable, Sendable {
        case up, down, left, right, top, bottom
    }

    let desktop: any Desktop
    let store: AgentStore
    /// "cli" or "mcp", for the log.
    let source: String
    /// Asks a person. Throws if they decline or cannot be asked.
    let confirm: (String) throws -> Void

    public init(
        desktop: any Desktop, store: AgentStore, source: String, confirm: @escaping (String) throws -> Void
    ) {
        self.desktop = desktop
        self.store = store
        self.source = source
        self.confirm = confirm
    }

    // MARK: Reading

    /// Names only, so this needs neither the permission nor an entry in the list.
    public func apps() -> AppList {
        var seen = Set<String>()
        let running = desktop.apps().filter {
            ($0.isInDock || store.isAllowed($0.bundleID)) && seen.insert($0.bundleID.lowercased()).inserted
        }
        return AppList(
            apps: running.map(info).sorted {
                ($0.name.lowercased(), $0.bundleId) < ($1.name.lowercased(), $1.bundleId)
            })
    }

    public func list(app name: String, query: String? = nil) throws -> ElementList {
        let app = try allowedApp(name)
        let scan = desktop.scan(app)
        var elements = labeled(scan.targets)
        if let query {
            elements = SearchFilter(titles: elements.map(\.title)).matches(query).map { elements[$0] }
        }
        return ElementList(
            app: info(app), complete: !scan.isPartial, elements: elements,
            scrollAreas: scan.scrollRegions.enumerated().map {
                ScrollArea(number: $0.offset + 1, frame: Frame($0.element.frame))
            })
    }

    // MARK: Acting

    /// - Parameter expected: The title the element has to have. Labels move when the screen changes, so this
    ///   catches a label from an old list.
    public func click(
        _ choice: Choice, app name: String, action: ClickAction = .click, expected: String? = nil
    ) throws -> ActionResult {
        try act(Self.name(of: action), app: name) { app, log in
            let before = desktop.scan(app).targets
            let index = try find(choice, in: before)
            let target = before[index]
            let element = labeled(before)[index]
            log.detail = "\(target.role) at \(Int(target.clickPoint.x)),\(Int(target.clickPoint.y))"
            if let expected, SearchFilter.isSame(expected, target.title) == false {
                throw AgentError(
                    .screenChanged,
                    "“\(element.label)” is now “\(Self.printable(target.title))”, not what was expected.",
                    fix: "List the elements again and use the new label.")
            }
            try confirm("\(Self.verb(action)) \(Self.describe(element)) in \(Self.printable(app.name))?")

            try bringToFront(app)
            // The person may have taken a while to answer.
            let now = desktop.scan(app).targets.filter {
                $0.role == target.role && $0.title == target.title
                    && abs($0.frame.midX - target.frame.midX) <= 4
                    && abs($0.frame.midY - target.frame.midY) <= 4
            }
            guard now.count == 1, desktop.reaches(app, at: now[0].clickPoint) else {
                throw AgentError(
                    .screenChanged, "\(Self.describe(element)) moved, vanished or is covered.",
                    fix: "List the elements again, then retry. Nothing was clicked.")
            }
            desktop.perform(action, at: now[0].clickPoint)
            return element
        }
    }

    public func type(_ text: String, app name: String) throws -> ActionResult {
        guard !text.isEmpty else {
            throw AgentError(.usage, "There is no text to type.", fix: "Pass at least one character.")
        }
        // Control characters could do anything, from deleting to closing a terminal.
        let isPlain = text.unicodeScalars.allSatisfy {
            $0 == "\n" || $0 == "\r" || $0 == "\t" || $0.properties.generalCategory != .control
        }
        guard isPlain else {
            throw AgentError(
                .usage, "The text contains control characters.", fix: "Only Return and Tab are allowed.")
        }
        return try act("type", app: name) { app, log in
            log.detail = "\(text.count) characters"
            if desktop.isInputMethodActive {
                throw AgentError(
                    .failed, "An input method is active and would change the typed text.",
                    fix: "Ask the person to switch to a plain keyboard layout such as ABC.")
            }
            try confirm("Type \(Self.preview(text)) in \(Self.printable(app.name))?")
            try bringToFront(app)
            desktop.type(text)
            return nil
        }
    }

    /// - Parameters:
    ///   - area: Counts from one, as in the list. The first is the largest.
    ///   - pages: How far, in heights or widths of the area.
    public func scroll(
        _ direction: ScrollDirection, app name: String, area: Int = 1, pages: Double = 0.5
    ) throws -> ActionResult {
        guard pages > 0, pages <= 100 else {
            throw AgentError(
                .usage, "Cannot scroll by \(pages) pages.", fix: "Use a number above 0 and up to 100.")
        }
        return try act("scroll", app: name) { app, log in
            log.detail = "\(direction.rawValue), area \(area)"
            guard desktop.scan(app).scrollRegions.indices.contains(area - 1) else { throw noArea(area) }
            try confirm("Scroll \(direction.rawValue) in \(Self.printable(app.name))?")
            try bringToFront(app)
            let regions = desktop.scan(app).scrollRegions
            guard regions.indices.contains(area - 1) else { throw noArea(area) }
            let region = regions[area - 1]
            guard desktop.reaches(app, at: region.center) else {
                throw AgentError(
                    .screenChanged, "Scroll area \(area) is covered.", fix: "Uncover it, then retry.")
            }
            let height = Int(region.frame.height * pages)
            let width = Int(region.frame.width * pages)
            // Scroll events go to whatever is under the pointer.
            desktop.perform(.move, at: region.center)
            switch direction {
            case .up: desktop.scroll(dx: 0, dy: -height)
            case .down: desktop.scroll(dx: 0, dy: height)
            case .left: desktop.scroll(dx: -width, dy: 0)
            case .right: desktop.scroll(dx: width, dy: 0)
            case .top: desktop.scroll(dx: 0, dy: -1_000_000)
            case .bottom: desktop.scroll(dx: 0, dy: 1_000_000)
            }
            return nil
        }
    }

    public func focus(app name: String) throws -> ActionResult {
        try act("focus", app: name) { app, _ in
            try confirm("Bring \(Self.printable(app.name)) to the front?")
            try bringToFront(app)
            return nil
        }
    }

    // MARK: Rules

    /// Logs the outcome, whatever it is.
    private func act(
        _ action: String, app name: String,
        _ body: (AgentApp, inout AgentStore.Entry) throws -> Element?
    ) throws -> ActionResult {
        let app = try runningApp(name)
        try store.prepareLog()
        var entry = AgentStore.Entry(
            time: Date(), source: source, action: action, app: app.bundleID, outcome: .done)
        let result: Result<Element?, any Error>
        do {
            try checkAllowed(app)
            try checkPermission()
            result = .success(try body(app, &entry))
        } catch {
            result = .failure(error)
            switch (error as? AgentError)?.code {
            case .declined: entry.outcome = .declined
            case .appNotAllowed, .confirmationRequired: entry.outcome = .refused
            default: entry.outcome = .failed
            }
        }
        try? store.append(entry)
        return ActionResult(action: action, app: info(app), element: try result.get())
    }

    private func allowedApp(_ name: String) throws -> AgentApp {
        let app = try runningApp(name)
        try checkAllowed(app)
        try checkPermission()
        return app
    }

    private func checkAllowed(_ app: AgentApp) throws {
        guard !store.isAllowed(app.bundleID) else { return }
        throw AgentError(
            .appNotAllowed, "Agents may not use \(Self.printable(app.name)) yet.",
            fix: "Ask the person to run this in a terminal: hintkey apps allow \(app.bundleID)")
    }

    private func checkPermission() throws {
        guard !desktop.isTrusted else { return }
        throw AgentError(
            .permissionMissing, "The Accessibility permission is missing.",
            fix: "Run `hintkey doctor`. It names the switch a person has to turn on.")
    }

    /// Takes a bundle identifier or the exact name.
    private func runningApp(_ name: String) throws -> AgentApp {
        let apps = desktop.apps()
        func isSame(_ other: String) -> Bool { other.caseInsensitiveCompare(name) == .orderedSame }
        if let app = apps.first(where: { isSame($0.bundleID) }) { return app }
        let named = apps.filter { isSame($0.name) }
        let identifiers = Set(named.map(\.bundleID))
        if identifiers.count > 1 {
            throw AgentError(
                .ambiguous, "Several running apps are called “\(Self.printable(name))”.",
                fix: "Use a bundle identifier: \(identifiers.sorted().joined(separator: ", "))")
        }
        guard let app = named.first else {
            throw AgentError(
                .notFound, "“\(Self.printable(name))” is not running.",
                fix: "`hintkey apps` lists running apps and their bundle identifiers.")
        }
        return app
    }

    private func bringToFront(_ app: AgentApp) throws {
        guard desktop.bringToFront(app) else {
            throw AgentError(
                .failed, "\(Self.printable(app.name)) did not come to the front.",
                fix: "Check for a dialog from another app, then retry.")
        }
    }

    private func noArea(_ area: Int) -> AgentError {
        AgentError(
            .notFound, "There is no scroll area \(area).",
            fix: "List the elements: scroll_areas has the numbers.")
    }

    private func info(_ app: AgentApp) -> AppInfo {
        AppInfo(bundleId: app.bundleID, name: app.name, allowed: store.isAllowed(app.bundleID))
    }

    // MARK: Elements

    private func labeled(_ targets: [Target]) -> [Element] {
        zip(Labeler().labels(count: targets.count), targets).map {
            Element(label: $0, role: $1.role, title: $1.title, frame: Frame($1.frame))
        }
    }

    private func find(_ choice: Choice, in targets: [Target]) throws -> Int {
        let elements = labeled(targets)
        func labelIndex(_ label: String) -> Int? { elements.firstIndex { $0.label == label.lowercased() } }
        func exact(_ title: String) -> [Int] {
            elements.indices.filter { SearchFilter.isSame(title, elements[$0].title) }
        }
        func missing(_ what: String) -> AgentError {
            AgentError(.notFound, "Nothing has the \(what).", fix: "List the elements to see what is there.")
        }
        func byTitle(_ query: String) throws -> Int {
            // Would match everything without a title.
            guard !SearchFilter.isSame(query, "") else { throw missing("empty title") }
            let same = exact(query)
            let matches = same.isEmpty ? SearchFilter(titles: elements.map(\.title)).matches(query) : same
            guard let first = matches.first else { throw missing("title “\(Self.printable(query))”") }
            guard matches.count == 1 else { throw several(matches.map { elements[$0] }, query) }
            return first
        }

        switch choice {
        case .label(let label):
            guard let index = labelIndex(label) else { throw missing("label “\(Self.printable(label))”") }
            return index
        case .query(let query):
            return try byTitle(query)
        case .either(let text):
            guard let index = labelIndex(text) else { return try byTitle(text) }
            // “ok” may be the label of one button and the title of another.
            let others = exact(text).filter { $0 != index }
            guard others.isEmpty else { throw several(([index] + others).map { elements[$0] }, text) }
            return index
        }
    }

    private func several(_ elements: [Element], _ text: String) -> AgentError {
        let shown = elements.prefix(5).map { "\($0.label): \(Self.describe($0))" }.joined(separator: "; ")
        return AgentError(
            .ambiguous, "\(elements.count) elements match “\(Self.printable(text))”: \(shown)",
            fix: "Choose one by its label.")
    }

    // MARK: Words

    private static func name(of action: ClickAction) -> String {
        switch action {
        case .click: "click"
        case .rightClick: "right_click"
        case .doubleClick: "double_click"
        case .move: "move"
        }
    }

    private static func verb(_ action: ClickAction) -> String {
        switch action {
        case .click: "Click"
        case .rightClick: "Right-click"
        case .doubleClick: "Double-click"
        case .move: "Move the pointer to"
        }
    }

    private static func describe(_ element: Element) -> String {
        let role = element.role.hasPrefix("AX") ? String(element.role.dropFirst(2)) : element.role
        return element.title.isEmpty ? "the unnamed \(role)" : "“\(printable(element.title))” (\(role))"
    }

    /// The person has to see what they agree to, including the end of a long text.
    private static func preview(_ text: String) -> String {
        guard text.count > 400 else { return "“\(printable(text, limit: 800))”" }
        return
            "\(text.count) characters, from “\(printable(String(text.prefix(200)), limit: 400))” to “\(printable(String(text.suffix(200)), limit: 400))”,"
    }

    /// Titles come from web pages and files. They must not reach a terminal with control characters, or put
    /// words into a question on lines of their own.
    nonisolated static func printable(_ text: String, limit: Int = 80) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\n", "\r": result += "⏎"
            case "\t": result += "⇥"
            default:
                switch scalar.properties.generalCategory {
                case .control, .format, .lineSeparator, .paragraphSeparator: result += "�"
                default: result.unicodeScalars.append(scalar)
                }
            }
        }
        return result.count > limit ? result.prefix(limit - 1) + "…" : result
    }
}
