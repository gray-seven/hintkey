import AppKit
import ApplicationServices

/// An on-screen window, as the window server sees it.
public struct WindowInfo: Equatable, Sendable {
    public var pid: pid_t
    public var frame: CGRect
    public var layer: Int

    public init(pid: pid_t, frame: CGRect, layer: Int) {
        self.pid = pid
        self.frame = frame
        self.layer = layer
    }

    /// Front to back. Needs no screen recording permission, because window titles are not read.
    public static func onScreen() -> [WindowInfo] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[CFString: Any]] else {
            return []
        }
        return list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID] as? pid_t,
                let layer = info[kCGWindowLayer] as? Int,
                let bounds = info[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds),
                (info[kCGWindowAlpha] as? Double ?? 1) > 0.01
            else { return nil }
            return WindowInfo(pid: pid, frame: frame, layer: layer)
        }
    }
}

/// Decides which windows are worth scanning.
enum WindowPicker {
    /// Indices into `windows`: everything the active app shows, plus, on each display where it shows nothing,
    /// the frontmost window of whichever app is there.
    /// Excluded apps get no labels, but still hide what is behind them.
    static func pick(
        _ windows: [WindowInfo], activePID: pid_t, ownPID: pid_t, displays: [CGRect],
        excludedPIDs: Set<pid_t> = []
    ) -> [Int] {
        var picked = windows.indices.filter { windows[$0].pid == activePID && isContent(windows[$0]) }
        for display in displays {
            let isCovered = picked.contains { home(of: windows[$0].frame, in: displays) == display }
            if isCovered { continue }
            let frontmost = windows.indices.first {
                windows[$0].layer == 0 && windows[$0].pid != ownPID && isContent(windows[$0])
                    && home(of: windows[$0].frame, in: displays) == display
            }
            if let frontmost, !excludedPIDs.contains(windows[frontmost].pid) { picked.append(frontmost) }
        }
        return picked
    }

    /// Only normal windows count: screen-tinting and annotation tools cover everything with a transparent
    /// window on a higher level.
    static func occluders(of index: Int, in windows: [WindowInfo]) -> [CGRect] {
        windows[..<index].filter { $0.layer == 0 }.map(\.frame)
    }

    /// Some background apps keep an invisible one-pixel window at the menu level, hence the minimum size.
    static func menuCandidates(_ windows: [WindowInfo]) -> [WindowInfo] {
        windows.filter {
            $0.layer == Int(CGWindowLevelForKey(.popUpMenuWindow)) && $0.frame.width >= 30
                && $0.frame.height >= 15
        }
    }

    /// In full screen, or when set to hide, the menu bar still reports items that nobody can see.
    static func showsMenuBar(_ windows: [WindowInfo], displays: [CGRect]) -> Bool {
        windows.contains { window in
            window.layer == Int(CGWindowLevelForKey(.mainMenuWindow))
                && displays.contains { $0.intersection(window.frame).height >= window.frame.height / 2 }
        }
    }

    static func isContent(_ window: WindowInfo) -> Bool {
        (0..<Int(CGWindowLevelForKey(.mainMenuWindow))).contains(window.layer)
            && window.frame.width >= 40 && window.frame.height >= 20
    }

    private static func home(of frame: CGRect, in displays: [CGRect]) -> CGRect? {
        displays.max { $0.intersection(frame).area < $1.intersection(frame).area }
    }
}

/// Looks at the screen and produces the roots for a scan.
public struct ScreenSurvey: Sendable {
    /// What has to be read on the main thread. Cheap.
    public struct Context: Sendable {
        var activePID: pid_t?
        var runningPIDs: [pid_t]
        var dockPID: pid_t?
        var displays: [CGRect]
        var excludedPIDs: Set<pid_t> = []

        @MainActor
        public static func current(isExcluded: (String?) -> Bool = { _ in false }) -> Context {
            let workspace = NSWorkspace.shared
            let apps = workspace.runningApplications
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            return Context(
                activePID: workspace.frontmostApplication?.processIdentifier,
                runningPIDs: apps.filter { $0.activationPolicy != .prohibited }.map(\.processIdentifier),
                dockPID: apps.first { $0.bundleIdentifier == "com.apple.dock" }?.processIdentifier,
                displays: NSScreen.screens.map {
                    ScreenSpace.fromAppKit($0.frame, primaryHeight: primaryHeight)
                },
                excludedPIDs: Set(apps.filter { isExcluded($0.bundleIdentifier) }.map(\.processIdentifier))
            )
        }
    }

    public var context: Context

    public init(context: Context) {
        self.context = context
    }

    /// The app that gets the keys. Asks another process, so not for the main thread.
    public var activePID: pid_t? { AXElement.focusedAppPID ?? context.activePID }

    /// - Parameter windowsOnly: Leaves out the menu bar, status items and Dock, which do not scroll.
    public func roots(windowsOnly: Bool = false) -> [ScanRoot<AXElement>] {
        AXElement.setGlobalTimeout(0.25)
        let windows = WindowInfo.onScreen()
        let menus = openMenus(windows)
        if !menus.isEmpty { return windowsOnly ? [] : menus }

        // Panels such as Spotlight take the keyboard without becoming the frontmost app.
        guard let activePID, !context.excludedPIDs.contains(activePID) else { return [] }

        let picked = WindowPicker.pick(
            windows, activePID: activePID, ownPID: getpid(), displays: context.displays,
            excludedPIDs: context.excludedPIDs)
        var roots = windowRoots(windows, picked: picked)
        guard !windowsOnly else { return roots }
        let everywhere = context.displays.reduce(CGRect.null) { $0.union($1) }
        let active = AXElement.application(pid: activePID)
        let showsMenuBar = WindowPicker.showsMenuBar(windows, displays: context.displays)
        if showsMenuBar {
            roots.append(ScanRoot(clip: everywhere) { active.element(kAXMenuBarAttribute) })
        }
        if let dockPID = context.dockPID {
            roots.append(ScanRoot(clip: everywhere) { .application(pid: dockPID) })
        }
        guard showsMenuBar else { return roots }
        roots += context.runningPIDs.filter { $0 != getpid() && !context.excludedPIDs.contains($0) }.map {
            pid in
            ScanRoot(clip: everywhere) {
                let app = AXElement.application(pid: pid)
                // Asked of every running app, so a hung one must not hold up the rest.
                app.setTimeout(0.05)
                return app.element(kAXExtrasMenuBarAttribute)
            }
        }
        return roots
    }

    /// Everything one app shows, whether or not other apps cover it. Status items and the Dock are left out.
    ///
    /// Whoever clicks on a result has to bring the app to the front first.
    public func roots(ofApp pid: pid_t) -> [ScanRoot<AXElement>] {
        AXElement.setGlobalTimeout(0.25)
        let all = WindowInfo.onScreen()
        let windows = all.filter { $0.pid == pid }
        let menus = openMenus(windows)
        if !menus.isEmpty { return menus }

        var roots = windowRoots(
            windows, picked: windows.indices.filter { WindowPicker.isContent(windows[$0]) })
        if AXElement.focusedAppPID == pid, WindowPicker.showsMenuBar(all, displays: context.displays) {
            let everywhere = context.displays.reduce(CGRect.null) { $0.union($1) }
            let app = AXElement.application(pid: pid)
            roots.append(ScanRoot(clip: everywhere) { app.element(kAXMenuBarAttribute) })
        }
        return roots
    }

    /// The first window of this process. Needs no permission, which makes it useful for benchmarks.
    public static func ownWindow() -> ScanRoot<AXElement> {
        ScanRoot(clip: .infinite) { AXElement.application(pid: getpid()).elements(kAXWindowsAttribute).first }
    }

    private func windowRoots(_ windows: [WindowInfo], picked: [Int]) -> [ScanRoot<AXElement>] {
        var elementsByPID: [pid_t: [(element: AXElement, frame: CGRect)]] = [:]
        return picked.compactMap { index in
            let window = windows[index]
            if elementsByPID[window.pid] == nil {
                elementsByPID[window.pid] = AXElement.application(pid: window.pid)
                    .elements(kAXWindowsAttribute)
                    .compactMap { element in element.frame.map { (element, $0) } }
            }
            // There is no public way to ask an AX window for its window number, but the frames agree.
            // Taking the match out keeps two stacked windows of the same size apart.
            guard
                let match = elementsByPID[window.pid]?.firstIndex(where: {
                    $0.frame.isClose(to: window.frame, tolerance: 2)
                }), let element = elementsByPID[window.pid]?.remove(at: match).element
            else { return nil }
            return ScanRoot(clip: window.frame, occluders: WindowPicker.occluders(of: index, in: windows)) {
                element
            }
        }
    }

    /// While a menu is open it is the only thing that can be clicked. Menus are not listed among an app's
    /// windows, so find them by asking what is at the center of each menu-level window.
    private func openMenus(_ windows: [WindowInfo]) -> [ScanRoot<AXElement>] {
        WindowPicker.menuCandidates(windows).compactMap { window in
            var element = AXElement.systemWide.element(
                at: CGPoint(x: window.frame.midX, y: window.frame.midY))
            for _ in 0..<6 {
                guard let current = element else { return nil }
                if current.string(kAXRoleAttribute) == kAXMenuRole {
                    return ScanRoot(clip: window.frame) { current }
                }
                element = current.element(kAXParentAttribute)
            }
            return nil
        }
    }
}
