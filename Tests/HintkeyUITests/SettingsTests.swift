import AppKit
import HintkeyCore
import HintkeyDesign
import SwiftUI
import Testing

@testable import HintkeyUI

@MainActor
@Suite struct SettingsTests {
    /// Same setup as in the app, but never shown.
    private func window(_ model: SettingsModel) -> NSWindow {
        let controller = NSHostingController(rootView: SettingsView(model: model))
        controller.safeAreaRegions = []
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        return window
    }

    private func settle() { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1)) }

    @Test func windowFollowsTheTab() throws {
        let model = SettingsModel(preferences: .defaults)
        let window = window(model)
        defer { window.close() }
        settle()
        var heights: [CGFloat] = []
        for tab in SettingsTab.allCases {
            model.tab = tab
            let content = try #require(window.contentView)
            // SwiftUI resizes the window a moment later, and slow machines need longer.
            let deadline = Date(timeIntervalSinceNow: 5)
            repeat {
                settle()
                window.layoutIfNeeded()
            } while abs(content.frame.height - content.fittingSize.height) >= 1 && Date() < deadline
            #expect(content.frame.width == 640)
            #expect(abs(content.frame.height - content.fittingSize.height) < 1, "\(tab)")
            heights.append(content.frame.height)
        }
        #expect(Set(heights).count > 1)
    }

    /// The tabs lie where the title bar would be. Clicks have to get through to them.
    @Test func tabsCanBeClicked() throws {
        let model = SettingsModel(preferences: .defaults)
        let window = window(model)
        defer { window.close() }
        settle()
        let content = try #require(window.contentView)
        let frameView = try #require(content.superview)
        for y in stride(from: CGFloat(4), to: 44, by: 8) {
            let point = CGPoint(x: 190, y: frameView.bounds.height - y)
            let hit = frameView.hitTest(point)
            #expect(hit?.isDescendant(of: content) == true, "\(y): \(String(describing: hit))")
        }
    }

    @Test func addsAndRemovesApps() {
        let model = SettingsModel(preferences: .defaults)
        let zed = ExcludedApp(bundleID: "z", name: "Zed")
        let blender = ExcludedApp(bundleID: "b", name: "Blender")
        model.onChooseApps = { [zed, blender, zed] }
        model.addApps()
        #expect(model.preferences.excludedApps == [blender, zed])
        model.remove(blender)
        #expect(model.preferences.excludedApps == [zed])
    }

    @Test func labelsFollowTheChosenLook() throws {
        let images = LabelImages()
        let medium = images.size(count: 2, theme: .acid)
        _ = images.image(for: "FJ", theme: .acid, scale: 1)
        images.metrics = .large
        #expect(images.size(count: 2, theme: .acid).height > medium.height)
        _ = images.image(for: "FJ", theme: .acid, scale: 1)
        #expect(images.misses == 2)

        #expect(LabelTheme.auto.resolved(isDark: true, increaseContrast: false) == .acid)
        #expect(LabelTheme.auto.resolved(isDark: true, increaseContrast: true) == .contrast)
        #expect(LabelTheme.poster.resolved(isDark: true, increaseContrast: true) == .poster)
    }
}
