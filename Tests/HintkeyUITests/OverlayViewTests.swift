import AppKit
import HintkeyCore
import HintkeyDesign
import SwiftUI
import Testing

@testable import HintkeyUI

/// Renders into a bitmap. Set HINTKEY_SNAPSHOTS to a folder to look at the results.
@MainActor
@Suite struct OverlayViewTests {
    /// The app bundle registers its fonts itself. Tests have no bundle.
    private static let hasFonts: Bool = {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../design/system/fonts").standardizedFileURL
        return ["SpaceMono-Bold", "HKDisplayDark-Regular", "HKDisplayLight-Regular"].allSatisfy {
            CTFontManagerRegisterFontsForURL(
                folder.appendingPathComponent("\($0).ttf") as CFURL, .process, nil)
        }
    }()

    init() { #expect(Self.hasFonts) }

    private let screen = CGRect(x: 1000, y: -200, width: 600, height: 400)

    private func render(_ content: OverlayContent, name: String) throws -> NSBitmapImageRep {
        let view = OverlayView(screenFrame: screen)
        view.appearance = NSAppearance(named: .darkAqua)
        view.content = content
        return try snapshot(view, name)
    }

    private func snapshot(_ view: NSView, _ name: String) throws -> NSBitmapImageRep {
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        if let folder = ProcessInfo.processInfo.environment["HINTKEY_SNAPSHOTS"] {
            let url = URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")
            try bitmap.representation(using: .png, properties: [:])?.write(to: url)
        }
        return bitmap
    }

    private func isPainted(_ bitmap: NSBitmapImageRep, _ x: CGFloat, _ y: CGFloat) -> Bool {
        let scale = CGFloat(bitmap.pixelsWide) / screen.width
        return (bitmap.colorAt(x: Int(x * scale), y: Int(y * scale))?.alphaComponent ?? 0) > 0.5
    }

    private var badges: [OverlayContent.Badge] {
        [
            .init(text: "f", target: CGRect(x: 1020, y: -180, width: 160, height: 30)),
            .init(text: "ja", target: CGRect(x: 1300, y: 0, width: 24, height: 24)),
            .init(text: "jb", target: CGRect(x: 1330, y: 0, width: 24, height: 24)),
            .init(text: "k", target: CGRect(x: 0, y: 0, width: 100, height: 30)),
        ]
    }

    @Test func drawsBadgesOfItsOwnScreenOnly() throws {
        let bitmap = try render(.hints(badges: badges, typed: ""), name: "hints")
        // First badge: leading edge, vertically centered, relative to a screen with a negative origin.
        #expect(isPainted(bitmap, 24, 35))
        #expect(!isPainted(bitmap, 300, 350))
    }

    @Test func typingHidesOtherBadges() throws {
        let bitmap = try render(.hints(badges: badges, typed: "j"), name: "hints-typed")
        #expect(!isPainted(bitmap, 24, 35))
        #expect(isPainted(bitmap, 312, 220))
    }

    @Test func drawsSearchAndScroll() throws {
        let areas = [
            CGRect(x: 1020, y: -180, width: 200, height: 300),
            CGRect(x: 1240, y: -180, width: 300, height: 300),
        ]
        let search = try render(.search(query: "set", matches: areas, selected: 1), name: "search")
        #expect(isPainted(search, 300, 280))
        _ = try render(.scroll(areas: areas, selected: 0), name: "scroll")
    }

    /// Finder's columns: areas inside areas, several of them starting in the same corner.
    @Test func scrollNumbersDoNotCoverEachOther() throws {
        let areas = [
            CGRect(x: 1020, y: -180, width: 500, height: 340),
            CGRect(x: 1020, y: -180, width: 400, height: 340),
            CGRect(x: 1020, y: -180, width: 160, height: 340),
            CGRect(x: 1022, y: -176, width: 160, height: 300),
            CGRect(x: 1180, y: -180, width: 160, height: 340), CGRect(x: 1020, y: 100, width: 60, height: 60),
        ]
        let view = OverlayView(screenFrame: screen)
        view.content = .scroll(areas: areas, selected: 0)
        #expect(view.badges.map(\.text) == ["1", "2", "3", "4", "5", "6"])
        for (index, badge) in view.badges.enumerated() {
            #expect(!view.badges[(index + 1)...].contains { $0.rect.intersects(badge.rect) })
            #expect(areas[index].offsetBy(dx: -screen.minX, dy: -screen.minY).contains(badge.rect))
        }
        _ = try render(.scroll(areas: areas, selected: 0), name: "scroll-nested")
    }

    @Test func rendersWindows() throws {
        let shortcuts = Preferences.defaults.shortcuts
        var excluding = Preferences.defaults
        excluding.excludedApps = ["Terminal", "Blender"].map { ExcludedApp(bundleID: $0, name: $0) }
        func settings(_ tab: SettingsTab, _ preferences: Preferences = .defaults) -> AnyView {
            let model = SettingsModel(preferences: preferences, version: "1.2.3")
            model.tab = tab
            return AnyView(SettingsView(model: model))
        }
        let views: [(String, AnyView)] = [
            ("settings-keys", settings(.keys)), ("settings-labels", settings(.labels)),
            ("settings-apps", settings(.apps, excluding)), ("settings-apps-empty", settings(.apps)),
            ("settings-about", settings(.about)),
            (
                "onboarding",
                AnyView(
                    OnboardingView(
                        model: OnboardingModel(isTrusted: false, shortcuts: shortcuts), showsHelp: true))
            ),
            ("ready", AnyView(OnboardingView(model: OnboardingModel(isTrusted: true, shortcuts: shortcuts)))),
        ]
        for (name, view) in views {
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                let host = NSHostingView(rootView: view)
                host.appearance = NSAppearance(named: appearance)
                host.frame = CGRect(origin: .zero, size: host.fittingSize)
                #expect(host.fittingSize.width == 640)
                #expect(host.fittingSize.height > 200)
                host.layoutSubtreeIfNeeded()
                _ = try snapshot(host, "\(name)-\(appearance == .aqua ? "light" : "dark")")
            }
        }
    }

    @Test func heldModifierChangesTheLabels() throws {
        let click = try render(.hints(badges: badges, typed: ""), name: "hints")
        let right = try render(.hints(badges: badges, typed: "", action: .rightClick), name: "hints-right")
        #expect(click.tiffRepresentation != right.tiffRepresentation)
    }

    @Test func searchBarMovesAwayFromTheSelectedMatch() throws {
        let bounds = CGRect(x: 0, y: 0, width: 600, height: 400)
        let bottom = OverlayView.barFrame(in: bounds, avoiding: nil)
        #expect(
            OverlayView.barFrame(in: bounds, avoiding: CGRect(x: 0, y: 0, width: 50, height: 20)) == bottom)

        let covered = CGRect(x: bottom.midX, y: bottom.midY, width: 60, height: 20)
        let moved = OverlayView.barFrame(in: bounds, avoiding: covered)
        #expect(!moved.intersects(covered))
        #expect(bounds.contains(moved))
        // Touching the outline counts as covering.
        let below = CGRect(x: bottom.midX, y: bottom.maxY + 2, width: 60, height: 20)
        #expect(OverlayView.barFrame(in: bounds, avoiding: below) == moved)
        // Nowhere to go.
        #expect(OverlayView.barFrame(in: bounds, avoiding: bounds) == bottom)

        _ = try render(
            .search(query: "set", matches: [covered.offsetBy(dx: screen.minX, dy: screen.minY)], selected: 0),
            name: "search-moved")
    }

    @Test func drawsEachLabelOnce() throws {
        let images = LabelImages()
        let first = try #require(images.image(for: "FJ", theme: .acid, scale: 2))
        let again = try #require(images.image(for: "FJ", theme: .acid, scale: 2))
        #expect(first.image === again.image)
        #expect(images.misses == 1)
        // Anything that changes the pixels needs its own image.
        _ = images.image(for: "FJ", typed: 1, theme: .acid, scale: 2)
        _ = images.image(for: "FJ", mode: .move, theme: .acid, scale: 2)
        _ = images.image(for: "FJ", theme: .poster, scale: 2)
        _ = images.image(for: "FJ", theme: .acid, scale: 1)
        #expect(images.misses == 5)
    }

    @Test func choosesAThemeFromTheSystem() throws {
        let light = try #require(NSAppearance(named: .aqua))
        let dark = try #require(NSAppearance(named: .darkAqua))
        #expect(HintTheme.automatic(for: light, increaseContrast: false) == .poster)
        #expect(HintTheme.automatic(for: dark, increaseContrast: false) == .acid)
        #expect(HintTheme.automatic(for: dark, increaseContrast: true) == .contrast)
    }
}
