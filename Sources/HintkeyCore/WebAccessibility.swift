import AppKit
import ApplicationServices

/// Chrome, and apps built on it such as Slack and VS Code, describe their pages only after an assistive app
/// asks for it.
///
/// The request slows those apps down a little, and `AXEnhancedUserInterface` also makes window managers
/// misplace their windows. So it is made for one app at a time, when Hintkey is used in it, and taken back once
/// Hintkey has not been used there for a while.
public final class WebAccessibility: @unchecked Sendable {
    enum Engine: Equatable, Sendable {
        case electron, chromium

        var attribute: String {
            switch self {
            // Made for this, and without the trouble with window managers.
            case .electron: "AXManualAccessibility"
            case .chromium: "AXEnhancedUserInterface"
            }
        }
    }

    /// Reads and writes the switch. Tests replace it.
    struct Access: Sendable {
        var isOn: @Sendable (pid_t, String) -> Bool
        var set: @Sendable (pid_t, String, Bool) -> Void

        static let live = Access(
            isOn: { AXElement.application(pid: $0).bool($1) ?? false },
            // Some versions report an error although it worked, so the result says nothing.
            set: { AXElement.application(pid: $0).set($1, $2) })
    }

    private struct Entry {
        var engine: Engine
        var lastUse: ContinuousClock.Instant
        var isReady = false
    }

    private let access: Access
    private let lock = NSLock()
    private var entries: [pid_t: Entry] = [:]  // guarded by `lock`
    private var engines: [String: Engine?] = [:]  // guarded by `lock`

    public convenience init() { self.init(access: .live) }

    init(access: Access) { self.access = access }

    /// Scans once, or, if the app has only just been asked for its pages, until they are there.
    ///
    /// - Parameters:
    ///   - onWait: Called at most once, when the result will take noticeably longer.
    ///   - isCancelled: Ends the wait.
    public func scanBlocking(
        pid: pid_t?, limit: Duration = .seconds(5), onWait: () -> Void = {},
        isCancelled: () -> Bool = { false },
        _ scan: () -> ScanResult
    ) -> ScanResult {
        let url = pid.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleURL }
        let engine = url.flatMap(engine(ofAppAt:))
        return scanBlocking(
            pid: pid, engine: engine, limit: limit, pause: .milliseconds(150), onWait: onWait,
            isCancelled: isCancelled, scan)
    }

    func scanBlocking(
        pid: pid_t?, engine: Engine?, limit: Duration, pause: Duration, onWait: () -> Void,
        isCancelled: () -> Bool, _ scan: () -> ScanResult
    ) -> ScanResult {
        guard let pid, let engine, wake(pid, engine) else { return scan() }
        let end = ContinuousClock.now + limit
        var last = scan()
        // Something else may have woken the app before.
        var isWaiting = false
        while ContinuousClock.now < end, !isCancelled() {
            if !isWaiting, last.webNodes > 0 { break }
            if !isWaiting {
                isWaiting = true
                onWait()
            }
            Thread.sleep(forTimeInterval: pause / .seconds(1))
            let next = scan()
            // Pages arrive in pieces. Two equal scans in a row mean that it is all there.
            let isSettled = next.webNodes > 0 && next.webNodes == last.webNodes
            last = next
            if isSettled { break }
        }
        // Without a page there is nothing to wait for next time either.
        if !isCancelled() { lock.withLock { entries[pid]?.isReady = true } }
        return last
    }

    /// Returns whether pages may still be on their way.
    private func wake(_ pid: pid_t, _ engine: Engine) -> Bool {
        let known = lock.withLock {
            entries[pid]?.lastUse = .now
            return entries[pid]
        }
        if let known { return !known.isReady }
        // VoiceOver or another tool did it already. Then it is not ours to take back.
        if access.isOn(pid, engine.attribute) { return false }
        access.set(pid, engine.attribute, true)
        lock.withLock { entries[pid] = Entry(engine: engine, lastUse: .now) }
        return true
    }

    /// Takes the request back from apps where Hintkey has not been used for this long.
    public func release(unusedFor age: Duration = .zero) {
        let now = ContinuousClock.now
        let old = lock.withLock {
            let old = entries.filter { $0.value.lastUse + age <= now }
            for pid in old.keys { entries[pid] = nil }
            return old
        }
        for (pid, entry) in old { access.set(pid, entry.engine.attribute, false) }
    }

    // MARK: Recognizing apps

    func engine(ofAppAt url: URL) -> Engine? {
        if let known = lock.withLock({ engines[url.path] }) { return known }
        let engine = Self.findEngine(in: url)
        lock.withLock { engines[url.path] = .some(engine) }
        return engine
    }

    /// By what is in the bundle, so that new browsers and apps work without a list of names.
    static func findEngine(in app: URL) -> Engine? {
        let frameworks = app.appendingPathComponent("Contents/Frameworks")
        let files = FileManager.default
        func contents(_ folder: URL) -> [URL] {
            (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        }
        func hasRenderer(_ items: [URL]) -> Bool {
            items.contains { $0.lastPathComponent.hasSuffix("Helper (Renderer).app") }
        }
        let items = contents(frameworks)
        if items.contains(where: { $0.lastPathComponent == "Electron Framework.framework" }) {
            return .electron
        }
        if hasRenderer(items) { return .chromium }
        // Browsers keep their helpers inside the framework.
        let isBrowser = items.contains {
            $0.pathExtension == "framework" && hasRenderer(contents($0.appendingPathComponent("Helpers")))
        }
        return isBrowser ? .chromium : nil
    }
}
