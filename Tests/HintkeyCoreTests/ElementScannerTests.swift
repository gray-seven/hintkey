import AppKit
import Testing

@testable import HintkeyCore

private final class Mutex<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func withLock<T>(_ body: (inout Value) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}

/// An in-memory accessibility tree. `latency` stands in for the round trip to another process.
private struct FakeNode: AccessibleNode {
    var info: NodeSnapshot
    var nodes: [FakeNode] = []
    var pressable = false
    var latency: TimeInterval = 0
    var hit: Bool?

    init(
        _ role: String, _ frame: CGRect?, _ title: String = "", enabled: Bool = true, pressable: Bool = false,
        latency: TimeInterval = 0, _ nodes: [FakeNode] = []
    ) {
        info = NodeSnapshot(role: role, frame: frame, title: title, isEnabled: enabled)
        self.nodes = nodes
        self.pressable = pressable
        self.latency = latency
    }

    init(_ role: String, _ frame: CGRect?, _ nodes: [FakeNode]) {
        self.init(role, frame, "", nodes)
    }

    func snapshot() -> NodeSnapshot? {
        if latency > 0 { Thread.sleep(forTimeInterval: latency) }
        return info
    }
    func children(role: String) -> [FakeNode] { nodes }
    func supportsPress() -> Bool { pressable }
    func isHit(at point: CGPoint) -> Bool? { hit }
}

@Suite struct ElementScannerTests {
    private let window = CGRect(x: 0, y: 0, width: 1000, height: 800)

    private func scan(
        _ nodes: [FakeNode], occluders: [CGRect] = [],
        scanner: ElementScanner = ElementScanner(deadline: .seconds(10))
    ) -> ScanResult {
        let root = FakeNode("AXWindow", window, nodes)
        return scanner.scanBlocking([ScanRoot(clip: window, occluders: occluders) { root }])
    }

    private func box(_ x: Int, _ y: Int, _ width: Int = 50, _ height: Int = 20) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    @Test func findsTargetsInReadingOrder() {
        let result = scan([
            FakeNode("AXButton", box(500, 10), "C"),
            FakeNode(
                "AXGroup", box(0, 0, 400, 400),
                [
                    FakeNode("AXButton", box(10, 100), "D"), FakeNode("AXButton", box(200, 10), "B"),
                ]),
            FakeNode("AXButton", box(10, 10), "A"),
        ])
        #expect(result.targets.map(\.title) == ["A", "B", "C", "D"])
    }

    @Test func skipsWhatCannotBeClicked() {
        let result = scan([
            FakeNode("AXButton", box(10, 10), "disabled", enabled: false),
            FakeNode("AXButton", box(5000, 10), "off screen"),
            FakeNode("AXButton", box(10, 10, 0, 0), "empty"),
            FakeNode("AXImage", box(10, 10), "picture"),
            FakeNode(
                "AXScrollBar", box(990, 0, 10, 800), [FakeNode("AXButton", box(990, 0, 10, 10), "arrow")]),
            FakeNode("AXGroup", window, "page handler", pressable: true),
        ])
        #expect(result.targets.isEmpty)
    }

    @Test func groupsCountOnlyIfPressable() {
        let result = scan([
            FakeNode("AXGroup", box(10, 10), "yes", pressable: true), FakeNode("AXGroup", box(100, 10), "no"),
        ])
        #expect(result.targets.map(\.title) == ["yes"])
    }

    @Test func descendsThroughContainersWithoutAFrame() {
        let button = FakeNode("AXButton", box(10, 10), "found")
        #expect(scan([FakeNode("AXGroup", nil, [button])]).targets.count == 1)
        #expect(scan([FakeNode("AXGroup", .zero, [button])]).targets.count == 1)
    }

    @Test func scrollAreasClipTheirContent() {
        let result = scan([
            FakeNode(
                "AXScrollArea", box(0, 0, 200, 100),
                [
                    FakeNode("AXButton", box(10, 10), "visible"),
                    FakeNode("AXButton", box(10, 300), "scrolled away"),
                ])
        ])
        #expect(result.targets.map(\.title) == ["visible"])
        #expect(result.scrollRegions.map(\.frame) == [box(0, 0, 200, 100)])
    }

    @Test func hiddenBehindAnotherWindow() {
        let result = scan(
            [FakeNode("AXButton", box(10, 10), "covered"), FakeNode("AXButton", box(600, 10), "free")],
            occluders: [box(0, 0, 500, 800)])
        #expect(result.targets.map(\.title) == ["free"])
    }

    /// Labels and outlines go by the frame, so it must not reach below the window in front.
    @Test func framesEndWhereAnotherWindowBegins() {
        let result = scan(
            [
                FakeNode("AXButton", box(400, 10, 200, 20), "half covered"),
                FakeNode("AXScrollArea", box(300, 100, 600, 400)),
            ],
            occluders: [box(0, 0, 520, 800)])
        #expect(result.targets.map(\.frame) == [box(520, 10, 80, 20)])
        #expect(result.scrollRegions.map(\.frame) == [box(520, 100, 380, 400)])
    }

    /// Menus list the items that only show while ⌥ is held, right after the item they replace.
    @Test func alternateMenuItemsAreNotTargets() {
        func item(_ row: Int, _ title: String, enabled: Bool = true, hit: Bool? = nil) -> FakeNode {
            var node = FakeNode("AXMenuItem", box(0, row * 24, 200, 24), title, enabled: enabled)
            node.hit = hit
            return node
        }
        let menu = FakeNode(
            "AXMenu", box(0, 0, 200, 96),
            [
                item(0, "Open"), item(0, "Open in New Window"), item(1, "Get Info"),
                item(1, "Show Inspector"),
                item(1, "Get Summary Info"),
                // Clicking here would hit the disabled item.
                item(2, "Rename", enabled: false, hit: true), item(2, "Rename All", hit: false),
                item(3, "Copy"),
            ])
        for _ in 0..<20 {
            #expect(scan([menu]).targets.map(\.title) == ["Open", "Get Info", "Copy"])
        }
    }

    /// In Finder, Get Info lost its label to the hidden item that replaces Move to Trash.
    @Test func hiddenMenuItemsDoNotTakeTheLabelOfTheNextItem() {
        func item(_ y: Int, _ height: Int, _ title: String, enabled: Bool = true) -> FakeNode {
            FakeNode("AXMenuItem", box(0, y, 200, height), title, enabled: enabled)
        }
        for enabled in [true, false] {
            for (y, height) in [(0, 24), (35, 24), (30, 24), (35, 2), (35, 8), (24, 60)] {
                let menu = FakeNode(
                    "AXMenu", box(0, 0, 200, 83),
                    [
                        item(0, 24, "Move to Trash"),
                        item(y, height, "Delete Immediately…", enabled: enabled),
                        item(24, 11, "", enabled: false),
                        item(35, 24, "Get Info"), item(59, 24, "Rename"),
                    ])
                #expect(
                    scan([menu]).targets.map(\.title) == ["Move to Trash", "Get Info", "Rename"],
                    "hidden item at \(y), \(height) high, enabled: \(enabled)")
            }
        }
    }

    /// Items of separate menus may lie on top of each other, for example in web pages.
    @Test func menuItemsCompareWithinTheirMenu() {
        let result = scan([
            FakeNode("AXMenu", box(0, 0, 200, 48), [FakeNode("AXMenuItem", box(0, 0, 200, 24), "A")]),
            FakeNode("AXMenu", box(0, 0, 200, 48), [FakeNode("AXMenuItem", box(0, 10, 200, 24), "B")]),
        ])
        #expect(result.targets.map(\.title) == ["A", "B"])
    }

    @Test func nestedTargetsOfTheSameSizeAreOne() {
        let frame = box(10, 10)
        let result = scan([
            FakeNode(
                "AXLink", frame, [FakeNode("AXButton", frame, [FakeNode("AXStaticText", frame, "Sign in")])])
        ])
        #expect(result.targets.map(\.role) == ["AXLink"])
        #expect(result.targets.map(\.title) == ["Sign in"])
    }

    @Test func titlesComeFromTextInside() {
        let result = scan([
            FakeNode(
                "AXLink", box(10, 10, 200, 20),
                [
                    FakeNode("AXStaticText", box(60, 10), "world"),
                    FakeNode("AXStaticText", box(10, 10), "Hello"),
                ])
        ])
        #expect(result.targets.map(\.title) == ["Hello world"])
    }

    @Test func largestScrollRegionFirstWithoutDuplicates() {
        let result = scan([
            FakeNode("AXScrollArea", box(0, 0, 200, 800)),
            FakeNode("AXScrollArea", box(200, 0, 800, 800), [FakeNode("AXWebArea", box(200, 0, 790, 790))]),
        ])
        #expect(result.scrollRegions.map(\.frame) == [box(200, 0, 800, 800), box(0, 0, 200, 800)])
    }

    @Test func countsWhatIsInsideAPage() {
        let page = FakeNode(
            "AXWebArea", box(0, 0, 500, 500),
            [FakeNode("AXGroup", box(0, 0, 400, 400), [FakeNode("AXLink", box(10, 10), "Link")])])
        #expect(scan([FakeNode("AXButton", box(600, 10), "Reload"), page]).webNodes == 2)
        #expect(scan([FakeNode("AXWebArea", box(0, 0, 500, 500))]).webNodes == 0)
    }

    @Test func closedMenusAreNotVisited() {
        let items = (0..<500).map { FakeNode("AXMenuItem", box(0, $0), "item") }
        let result = scan([FakeNode("AXMenuBarItem", box(0, 0), "File", items)])
        #expect(result.targets.map(\.title) == ["File"])
        #expect(result.visitedNodes == 2)
    }

    @Test func resultDoesNotDependOnTiming() {
        let nodes = (0..<300).map { FakeNode("AXButton", box(($0 % 20) * 50, ($0 / 20) * 25), "\($0)") }
        let expected = scan(nodes, scanner: ElementScanner(workers: 1, deadline: .seconds(10))).targets
        #expect(expected.count == 300)
        for _ in 0..<20 { #expect(scan(nodes).targets == expected) }
    }

    @Test func workersWaitForSlowAppsInParallel() {
        let nodes = (0..<80).map { FakeNode("AXButton", box(($0 % 20) * 50, ($0 / 20) * 25), latency: 0.005) }
        let serial = scan(nodes, scanner: ElementScanner(workers: 1, deadline: .seconds(10)))
        let parallel = scan(nodes, scanner: ElementScanner(workers: 8, deadline: .seconds(10)))
        #expect(serial.targets == parallel.targets)
        #expect(parallel.duration * 2 < serial.duration)
    }

    @Test func returnsWhatItHasAtTheDeadline() {
        let nodes = (0..<200).map { FakeNode("AXButton", box(($0 % 20) * 50, ($0 / 20) * 25), latency: 0.01) }
        let result = scan(nodes, scanner: ElementScanner(workers: 2, deadline: .milliseconds(100)))
        #expect(result.isPartial)
        #expect(!result.targets.isEmpty)
        #expect(result.targets.count < 200)
    }
}

/// Uses the real Accessibility API. A process may always inspect itself, so this needs no permission.
@MainActor
@Suite struct AXElementTests {
    @Test func readsAnAppKitWindow() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.finishLaunching()
        let window = NSWindow(
            contentRect: CGRect(x: 200, y: 200, width: 300, height: 200), styleMask: [.titled],
            backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let content = try #require(window.contentView)
        let button = NSButton(title: "Save", target: nil, action: nil)
        button.frame = CGRect(x: 20, y: 20, width: 80, height: 30)
        let field = NSTextField(string: "my secret")
        field.placeholderString = "Password hint"
        field.frame = CGRect(x: 20, y: 80, width: 150, height: 24)
        content.addSubview(button)
        content.addSubview(field)
        window.orderFrontRegardless()

        // Requests are answered by the main run loop, exactly as in any other app.
        let done = Mutex<ScanResult?>(nil)
        DispatchQueue.global().async {
            let app = AXElement.application(pid: getpid())
            let element = app.elements(kAXWindowsAttribute).first {
                $0.string(kAXRoleAttribute) == "AXWindow"
            }
            let root = ScanRoot(clip: .infinite) { element }
            let result = ElementScanner(deadline: .seconds(5)).scanBlocking([root])
            done.withLock { $0 = result }
        }
        let limit = Date(timeIntervalSinceNow: 10)
        while done.withLock({ $0 == nil }), Date() < limit {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        let result = try #require(done.withLock { $0 })

        #expect(result.targets.contains { $0.role == "AXButton" && $0.title == "Save" })
        let fieldTarget = try #require(result.targets.first { $0.role == "AXTextField" })
        #expect(fieldTarget.title == "Password hint", "The content of a text field must never be read")
    }
}

@Suite struct PreferencesTests {
    @Test func survivesSavingAndBadData() throws {
        let name = "hintkey-tests-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        #expect(Preferences.load(from: store) == .defaults)

        var changed = Preferences.defaults
        changed.restoresPointer = true
        changed.shortcuts[.scroll] = Shortcut(keyCode: 1, modifiers: .command)
        changed.save(to: store)
        #expect(Preferences.load(from: store) == changed)

        store.set(Data("nonsense".utf8), forKey: "preferences")
        #expect(Preferences.load(from: store) == .defaults)
    }

    @MainActor
    @Test func readsTheCurrentKeyboardLayout() {
        // Whatever the layout, it has letters, and control characters are left out.
        let layout = KeyboardLayout.current()
        #expect(layout.character(for: 3) != nil)
        #expect(layout.character(for: KeyCode.escape) == nil)
    }
}
