import AppKit
import ApplicationServices
import HintkeyCore

public struct AgentApp: Equatable, Sendable {
    public var bundleID: String
    public var name: String
    public var pid: pid_t
    /// Has a Dock icon. Others can be used too, but are only listed once they are allowed.
    public var isInDock: Bool

    public init(bundleID: String, name: String, pid: pid_t, isInDock: Bool = true) {
        self.isInDock = isInDock
        self.bundleID = bundleID
        self.name = name
        self.pid = pid
    }
}

/// The screen, the pointer and the keyboard. Tests use a pretend one, so they never click anything.
@MainActor
public protocol Desktop {
    var isTrusted: Bool { get }
    var isInputMethodActive: Bool { get }
    /// Apps with a Dock icon or a menu bar item, and their windows.
    func apps() -> [AgentApp]
    func scan(_ app: AgentApp) -> ScanResult
    /// Returns whether the app has the keyboard now.
    func bringToFront(_ app: AgentApp) -> Bool
    /// Whether a click there reaches this app, and not a window on top of it.
    func reaches(_ app: AgentApp, at point: CGPoint) -> Bool
    func perform(_ action: ClickAction, at point: CGPoint)
    func scroll(dx: Int, dy: Int)
    func type(_ text: String)
}

public struct LiveDesktop: Desktop {
    private let mouse = MouseSynthesizer()
    private let web = WebAccessibility()

    public init() {}

    public var isTrusted: Bool { AXIsProcessTrusted() }
    public var isInputMethodActive: Bool { TextSynthesizer.isInputMethodActive }

    public func apps() -> [AgentApp] {
        refresh()
        return NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy != .prohibited, app.processIdentifier != getpid(),
                let bundleID = app.bundleIdentifier
            else { return nil }
            return AgentApp(
                bundleID: bundleID, name: app.localizedName ?? bundleID, pid: app.processIdentifier,
                isInDock: app.activationPolicy == .regular)
        }
    }

    public func scan(_ app: AgentApp) -> ScanResult {
        refresh()
        // Nobody is waiting for labels to appear, so slow apps get more time.
        let scanner = ElementScanner(deadline: .seconds(4))
        // Stays on until the app quits. The next command comes soon, and waking it takes seconds.
        return web.scanBlocking(pid: app.pid) {
            scanner.scanBlocking(ScreenSurvey(context: .current()).roots(ofApp: app.pid))
        }
    }

    public func bringToFront(_ app: AgentApp) -> Bool {
        if AXElement.focusedAppPID == app.pid { return true }
        AXElement.application(pid: app.pid).bringToFront()
        for _ in 0..<40 {
            usleep(25_000)
            guard AXElement.focusedAppPID == app.pid else { continue }
            // Its windows follow a moment later.
            usleep(100_000)
            return true
        }
        return false
    }

    public func reaches(_ app: AgentApp, at point: CGPoint) -> Bool {
        AXElement.appPID(at: point) == app.pid
    }

    public func perform(_ action: ClickAction, at point: CGPoint) { mouse.perform(action, at: point) }
    public func scroll(dx: Int, dy: Int) { mouse.scroll(dx: dx, dy: dy) }
    public func type(_ text: String) { TextSynthesizer().type(text) }

    /// Without a running event loop, AppKit keeps showing the apps and displays of the first call.
    private func refresh() {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
    }
}
