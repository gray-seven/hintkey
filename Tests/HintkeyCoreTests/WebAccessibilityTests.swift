import CoreGraphics
import Foundation
import Testing

@testable import HintkeyCore

@Suite struct WebAccessibilityTests {
    /// Stands in for the switches of other apps.
    private final class Switches: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String: Bool] = [:]
        private(set) var changes: [String] = []

        func set(_ pid: pid_t, _ name: String, _ value: Bool) {
            lock.withLock {
                values["\(pid) \(name)"] = value
                changes.append("\(pid) \(name) \(value)")
            }
        }
        func isOn(_ pid: pid_t, _ name: String) -> Bool {
            lock.withLock { values["\(pid) \(name)"] ?? false }
        }
        var access: WebAccessibility.Access {
            .init(isOn: { self.isOn($0, $1) }, set: { self.set($0, $1, $2) })
        }
    }

    private func scan(
        _ web: WebAccessibility, pid: pid_t = 7, engine: WebAccessibility.Engine? = .chromium, pages: [Int],
        limit: Duration = .seconds(5), isCancelled: () -> Bool = { false }
    ) -> (nodes: Int, scans: Int, waits: Int) {
        var scans = 0
        var waits = 0
        func next() -> ScanResult {
            var result = ScanResult()
            result.webNodes = pages[min(scans, pages.count - 1)]
            scans += 1
            return result
        }
        let result = web.scanBlocking(
            pid: pid, engine: engine, limit: limit, pause: .milliseconds(1), onWait: { waits += 1 },
            isCancelled: isCancelled, next)
        return (result.webNodes, scans, waits)
    }

    @Test func waitsUntilThePageIsComplete() {
        let switches = Switches()
        let web = WebAccessibility(access: switches.access)
        #expect(scan(web, pages: [0, 0, 3, 90, 90, 500]) == (90, 5, 1))
        #expect(switches.changes == ["7 AXEnhancedUserInterface true"])
        // From then on it is as fast as anywhere else.
        #expect(scan(web, pages: [80, 81]) == (80, 1, 0))
        #expect(switches.changes.count == 1)
    }

    @Test func usesTheQuieterSwitchForElectron() {
        let switches = Switches()
        _ = scan(WebAccessibility(access: switches.access), engine: .electron, pages: [5])
        #expect(switches.changes == ["7 AXManualAccessibility true"])
    }

    @Test func leavesOtherAppsAlone() {
        let switches = Switches()
        #expect(scan(WebAccessibility(access: switches.access), engine: nil, pages: [0]) == (0, 1, 0))
        #expect(switches.changes.isEmpty)
    }

    @Test func givesUpAndDoesNotWaitAgain() {
        let web = WebAccessibility(access: Switches().access)
        let first = scan(web, pages: [0], limit: .milliseconds(30))
        #expect(first.nodes == 0 && first.scans > 1 && first.waits == 1)
        #expect(scan(web, pages: [0]) == (0, 1, 0))
    }

    @Test func stopsWaitingWhenCancelled() {
        let web = WebAccessibility(access: Switches().access)
        #expect(scan(web, pages: [0], isCancelled: { true }).scans == 1)
        // The page was not seen yet, so the next attempt still waits for it.
        #expect(scan(web, pages: [0, 4, 4]) == (4, 3, 1))
    }

    @Test func takesBackOnlyWhatItTurnedOn() {
        let switches = Switches()
        // VoiceOver was here first.
        switches.set(8, "AXEnhancedUserInterface", true)
        let web = WebAccessibility(access: switches.access)
        _ = scan(web, pid: 7, pages: [5])
        _ = scan(web, pid: 8, pages: [5])
        web.release(unusedFor: .seconds(60))
        #expect(switches.isOn(7, "AXEnhancedUserInterface"))
        web.release()
        #expect(!switches.isOn(7, "AXEnhancedUserInterface"))
        #expect(switches.isOn(8, "AXEnhancedUserInterface"))
    }

    @Test func recognizesAppsByTheirFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "hintkey-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        func app(_ name: String, _ contents: [String]) throws -> URL {
            let app = folder.appendingPathComponent(name)
            for path in contents + ["Frameworks/Sparkle.framework"] {
                try FileManager.default.createDirectory(
                    at: app.appendingPathComponent("Contents/\(path)"), withIntermediateDirectories: true)
            }
            return app
        }
        // Copied from Slack-like apps, Chrome, and apps that embed Chromium.
        let electron = try app(
            "A.app", ["Frameworks/Electron Framework.framework", "Frameworks/A Helper (Renderer).app"])
        let browser = try app("B.app", ["Frameworks/B Framework.framework/Helpers/B Helper (Renderer).app"])
        let embedded = try app("C.app", ["Frameworks/C Helper (Renderer).app"])
        #expect(WebAccessibility.findEngine(in: electron) == .electron)
        #expect(WebAccessibility.findEngine(in: browser) == .chromium)
        #expect(WebAccessibility.findEngine(in: embedded) == .chromium)
        #expect(WebAccessibility.findEngine(in: try app("D.app", [])) == nil)
        #expect(WebAccessibility.findEngine(in: folder.appendingPathComponent("missing.app")) == nil)
    }
}

@Suite struct ExcludedAppTests {
    @Test func hotkeysReachExcludedApps() {
        let hotkey = Shortcut(keyCode: 3, modifiers: [.control, .option])
        var router = KeyRouter(bindings: [.hints: hotkey])
        let down = KeyEvent(.down, keyCode: 3, modifiers: hotkey.modifiers)
        let up = KeyEvent(.up, keyCode: 3, modifiers: hotkey.modifiers)
        router.isInExcludedApp = true
        #expect(router.handle(down) == .pass)
        #expect(router.handle(up) == .pass)
        router.isInExcludedApp = false
        #expect(router.handle(down) == .begin(.hints))
        // A mode that is running can still be left.
        router.isInExcludedApp = true
        #expect(router.handle(KeyEvent(.down, keyCode: KeyCode.escape)) == .cancel)
        #expect(router.handle(KeyEvent(.down, keyCode: 5)) == .pass)
    }

    @Test func noLabelsOnOtherDisplaysEither() {
        let displays = [
            CGRect(x: 0, y: 0, width: 1000, height: 800), CGRect(x: 1000, y: 0, width: 1000, height: 800),
        ]
        let windows = [
            WindowInfo(pid: 1, frame: CGRect(x: 0, y: 0, width: 500, height: 500), layer: 0),
            WindowInfo(pid: 2, frame: CGRect(x: 1100, y: 0, width: 500, height: 500), layer: 0),
            WindowInfo(pid: 3, frame: CGRect(x: 1100, y: 0, width: 500, height: 500), layer: 0),
        ]
        func pick(_ excluded: Set<pid_t>) -> [Int] {
            WindowPicker.pick(windows, activePID: 1, ownPID: 99, displays: displays, excludedPIDs: excluded)
        }
        #expect(pick([]) == [0, 1])
        // The window behind it is covered, so it gets no labels.
        #expect(pick([2]) == [0])
    }

    @Test func settingsSurviveUpdates() throws {
        // Saved by a version that knew only these three.
        struct Old: Encodable {
            var shortcuts = [HotkeyAction.hints: Shortcut(keyCode: 9, modifiers: .command)]
            var restoresPointer = true
            var labelAlphabet = "abcdefgh"
        }
        let old = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(Old()))
        #expect(old.shortcuts[.hints]?.keyCode == 9)
        #expect(old.restoresPointer)
        #expect(old.labelAlphabet == "abcdefgh")
        #expect(old.labelTheme == .auto && old.labelSize == .medium && old.excludedApps.isEmpty)

        var new = Preferences.defaults
        new.labelTheme = .poster
        new.labelSize = .large
        new.excludedApps = [ExcludedApp(bundleID: "com.example.Term", name: "Term")]
        #expect(try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(new)) == new)
        #expect(new.excludes("com.example.term"))
        #expect(!new.excludes("com.example.other"))
        #expect(!new.excludes(nil))
    }
}
