import CoreGraphics
import Testing

@testable import HintkeyCore

@Suite struct HitTesterTests {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 1000)
    private let frame = CGRect(x: 100, y: 100, width: 100, height: 40)

    @Test func prefersTheCenter() {
        #expect(HitTester.clickPoint(frame: frame, clip: screen, occluders: []) == CGPoint(x: 150, y: 120))
    }

    @Test func aimsAtTheVisiblePart() {
        let clip = CGRect(x: 0, y: 0, width: 120, height: 1000)
        #expect(HitTester.clickPoint(frame: frame, clip: clip, occluders: []) == CGPoint(x: 110, y: 120))
    }

    @Test func avoidsCoveringWindows() throws {
        let cover = CGRect(x: 0, y: 0, width: 160, height: 1000)
        let point = try #require(HitTester.clickPoint(frame: frame, clip: screen, occluders: [cover]))
        #expect(frame.contains(point))
        #expect(!cover.contains(point))
    }

    @Test func skipsWhatCannotBeHit() {
        #expect(HitTester.clickPoint(frame: frame, clip: screen, occluders: [screen]) == nil)
        #expect(
            HitTester.clickPoint(frame: frame.offsetBy(dx: 2000, dy: 0), clip: screen, occluders: []) == nil)
        let sliver = CGRect(x: 0, y: 0, width: 1, height: 200)
        #expect(HitTester.clickPoint(frame: sliver, clip: screen, occluders: []) == nil)
    }

    @Test func convertsFromAppKit() {
        // A display above a 900-point primary display has negative top-left coordinates.
        let above = CGRect(x: 0, y: 900, width: 1600, height: 1000)
        #expect(
            ScreenSpace.fromAppKit(above, primaryHeight: 900)
                == CGRect(x: 0, y: -1000, width: 1600, height: 1000))
    }
}

@Suite struct WindowPickerTests {
    private let left = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let right = CGRect(x: 1000, y: 0, width: 1000, height: 800)

    private func window(_ pid: pid_t, _ frame: CGRect, layer: Int = 0) -> WindowInfo {
        WindowInfo(pid: pid, frame: frame, layer: layer)
    }

    @Test func addsTheFrontWindowOfOtherDisplays() {
        let windows = [
            window(1, left.insetBy(dx: 10, dy: 10)), window(2, left),
            window(3, right.insetBy(dx: 10, dy: 10)), window(4, right),
        ]
        #expect(WindowPicker.pick(windows, activePID: 1, ownPID: 99, displays: [left, right]) == [0, 2])
    }

    @Test func takesEveryWindowOfTheActiveApp() {
        let windows = [window(1, left), window(2, right), window(1, right)]
        #expect(WindowPicker.pick(windows, activePID: 1, ownPID: 99, displays: [left, right]) == [0, 2])
    }

    @Test func skipsMenuBarWindowsAndItself() {
        let windows = [
            window(1, CGRect(x: 0, y: 0, width: 1000, height: 24), layer: 25), window(99, left),
            window(2, left),
        ]
        #expect(WindowPicker.pick(windows, activePID: 1, ownPID: 99, displays: [left]) == [2])
    }

    @Test func ignoresInvisibleMenuLevelWindows() {
        let menu = window(1, CGRect(x: 10, y: 30, width: 200, height: 300), layer: 101)
        let helper = window(2, CGRect(x: 0, y: 857, width: 20, height: 1), layer: 101)
        #expect(WindowPicker.menuCandidates([helper, menu, window(1, left)]) == [menu])
    }

    @Test func noticesAHiddenMenuBar() {
        let bar = CGRect(x: 0, y: 0, width: 1000, height: 24)
        #expect(WindowPicker.showsMenuBar([window(5, bar, layer: 24)], displays: [left]))
        #expect(
            !WindowPicker.showsMenuBar([window(5, bar.offsetBy(dx: 0, dy: -24), layer: 24)], displays: [left])
        )
        #expect(!WindowPicker.showsMenuBar([window(1, left)], displays: [left]))
    }

    @Test func onlyNormalWindowsInFrontOcclude() {
        let windows = [window(7, left, layer: 1000), window(2, right), window(1, left), window(3, left)]
        #expect(WindowPicker.occluders(of: 2, in: windows) == [right])
    }
}

@Suite struct HintLayoutTests {
    private let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let badge = CGSize(width: 24, height: 18)

    @Test func badgesStayOnScreen() {
        let corners = [
            CGRect(x: -5, y: -5, width: 10, height: 10), CGRect(x: 995, y: 795, width: 20, height: 20),
        ]
        for rect in HintLayout.place(targets: corners, sizes: [badge, badge], in: bounds) {
            #expect(bounds.contains(rect))
        }
    }

    @Test func badgesKeepTheirDistance() {
        let targets = [
            CGRect(x: 100, y: 100, width: 24, height: 18), CGRect(x: 125, y: 100, width: 24, height: 18),
        ]
        let placed = HintLayout.place(targets: targets, sizes: [badge, badge], gap: 3, in: bounds)
        #expect(!placed[0].insetBy(dx: -2.9, dy: -2.9).intersects(placed[1]))
    }

    @Test func badgesOfAToolbarDoNotOverlap() {
        let targets = (0..<20).map { CGRect(x: 100 + $0 * 20, y: 100, width: 18, height: 18) }
        let placed = HintLayout.place(targets: targets, sizes: targets.map { _ in badge }, in: bounds)
        for (index, rect) in placed.enumerated() {
            #expect(!placed[(index + 1)...].contains { $0.intersects(rect) })
        }
    }
}

/// A label on the wrong row makes people click the wrong thing.
@Suite struct HintLayoutOwnershipTests {
    private let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let badge = CGSize(width: 24, height: 19)

    /// Places the badges and checks that each one is readable and points at its own target.
    private func check(_ targets: [CGRect], _ comment: Comment) {
        let placed = HintLayout.place(targets: targets, sizes: targets.map { _ in badge }, gap: 3, in: bounds)
        for (index, rect) in placed.enumerated() {
            #expect(!placed[(index + 1)...].contains { $0.intersects(rect) }, comment)
            let own = targets[index]
            #expect(own.insetBy(dx: -8, dy: -8).intersects(rect), comment)
            for other in targets where other != own && !other.contains(own) {
                #expect(!other.contains(rect.center), comment)
            }
        }
    }

    /// Frames measured in Finder's column view. Short names used to get a lower badge, like an icon. It pushed
    /// the badge of the next row down, which pushed the next one.
    @Test func shortFileNamesKeepTheirRow() {
        let widths: [CGFloat] = [114, 160, 90, 97, 80, 107, 104, 29, 69, 59, 45, 78]
        let names = widths.enumerated().map {
            CGRect(x: 843, y: 118 + 30 * CGFloat($0.offset), width: $0.element, height: 26)
        }
        check(names, "column view")
        let placed = HintLayout.place(targets: names, sizes: names.map { _ in badge }, gap: 3, in: bounds)
        for (name, rect) in zip(names, placed) {
            #expect(name.minY <= rect.minY && rect.maxY <= name.maxY)
        }
    }

    @Test(arguments: [CGFloat(16), 17, 18, 19, 20, 21, 22, 23, 24, 28])
    func compactRowsKeepTheirBadge(pitch: CGFloat) {
        let rows = (0..<24).map { CGRect(x: 100, y: 100 + pitch * CGFloat($0), width: 200, height: pitch) }
        check(rows, "rows \(pitch) points apart")
        let names = (0..<24).map {
            CGRect(x: 100, y: 100 + pitch * CGFloat($0), width: CGFloat(20 + $0 * 37 % 90), height: pitch - 2)
        }
        check(names, "names \(pitch) points apart")
    }

    @Test func aRowLeavesRoomForTheButtonInside() {
        check(
            [
                CGRect(x: 100, y: 100, width: 300, height: 24), CGRect(x: 100, y: 102, width: 60, height: 20),
                CGRect(x: 376, y: 102, width: 20, height: 20),
            ], "button inside a row")
    }

    @Test func hopelesslyCrowdedBadgesStayWithTheirTargets() {
        let dots = (0..<100).map { (index: Int) -> CGRect in
            let column = index % 10
            let row = index / 10
            return CGRect(x: 100 + column * 8, y: 100 + row * 8, width: 7, height: 7)
        }
        let placed = HintLayout.place(targets: dots, sizes: dots.map { _ in badge }, gap: 3, in: bounds)
        for (dot, rect) in zip(dots, placed) { #expect(dot.insetBy(dx: -8, dy: -8).intersects(rect)) }
    }
}

@Suite struct SearchFilterTests {
    private let filter = SearchFilter(titles: ["Open Settings", "Settings", "Cài đặt", "Reset all", ""])

    @Test func ranksBetterMatchesFirst() {
        #expect(filter.matches("set") == [1, 0, 3])
        #expect(filter.matches("settings") == [1, 0])
    }

    @Test func ignoresCaseAndDiacritics() {
        #expect(filter.matches("CAI DAT") == [2])
        #expect(filter.matches("đặt") == [2])
    }

    @Test func needsEveryWord() {
        #expect(filter.matches("settings open") == [0])
        #expect(filter.matches("open file").isEmpty)
        #expect(filter.matches("  ").isEmpty)
    }
}
