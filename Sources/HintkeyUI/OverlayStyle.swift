import AppKit
import HintkeyCore
import HintkeyDesign

/// Values for the query bar and the outlines. Label values are in design/tokens/HintkeyTokens.swift.
enum OverlayStyle {
    static let barSize = CGSize(width: 480, height: 48)
    /// Distance from the bottom of the screen, or from the top if the bar has to move.
    static let barMargin: CGFloat = 96
    static let barPadding: CGFloat = 16
    static let barRadius: CGFloat = 4
    static let barFontSize: CGFloat = 18
    static let caretSize = CGSize(width: 10, height: 2.5)

    static let outlineRadius: CGFloat = 4
    static let selectedOutline: CGFloat = 2.5
    static let otherOutline: CGFloat = 1
    /// Black line on both sides of an outline, so it shows on any background.
    static let outlineEdge: CGFloat = 1.5

    @MainActor static let barFont =
        NSFont(name: HintMetrics.fontName, size: barFontSize)
        ?? .monospacedSystemFont(ofSize: barFontSize, weight: .bold)
}

extension HintTheme {
    /// Dark or light like the system, or high contrast if the user asks for it.
    @MainActor static func automatic(
        for appearance: NSAppearance,
        increaseContrast: Bool = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    ) -> HintTheme {
        LabelTheme.auto.resolved(for: appearance, increaseContrast: increaseContrast)
    }

    /// Keyline and halo, drawn outside the body.
    var outline: CGFloat { keylineWidth + haloWidth }
    /// Space between two label bodies.
    var gap: CGFloat { self == .contrast ? 5 : 3 }
}

extension LabelTheme {
    func resolved(isDark: Bool, increaseContrast: Bool) -> HintTheme {
        switch self {
        case .auto: increaseContrast ? .contrast : isDark ? .acid : .poster
        case .acid: .acid
        case .poster: .poster
        case .contrast: .contrast
        }
    }

    @MainActor func resolved(
        for appearance: NSAppearance,
        increaseContrast: Bool = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    ) -> HintTheme {
        resolved(
            isDark: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua,
            increaseContrast: increaseContrast)
    }
}

extension LabelSize {
    var metrics: HintMetrics {
        switch self {
        case .small: .small
        case .medium: .medium
        case .large: .large
        }
    }
}

extension HintColor {
    var nsColor: NSColor { NSColor(cgColor: cgColor) ?? .black }
}

extension HintMode {
    init(_ action: ClickAction) {
        switch action {
        case .click: self = .click
        case .rightClick: self = .rightClick
        case .doubleClick: self = .doubleClick
        case .move: self = .move
        }
    }
}
