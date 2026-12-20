import AppKit
import HintkeyDesign
import SwiftUI

/// Look of the settings and onboarding windows. Values come from design/system/desktop.tokens.json and
/// design/ui/ui.css.
public struct WindowStyle: Equatable, Sendable {
    let isDark: Bool
    let background, surface, raised, ink, muted, rule, accent, onAccent: HintColor
    let title, titleShadow: HintColor
    let controlRadius, panelRadius, border: CGFloat
    let titleFont: String
    let titleSize: CGFloat

    static let acid = WindowStyle(
        isDark: true, background: HintColor(0x060606), surface: HintColor(0x101011),
        raised: HintColor(0x1A1A1B), ink: HintColor(0xF3EFE6), muted: HintColor(0xA39E95),
        rule: HintColor(0x3A3936), accent: HintPalette.magenta, onAccent: HintColor(0x060606),
        title: HintColor(0xF3EFE6), titleShadow: HintPalette.magenta, controlRadius: 2, panelRadius: 2,
        border: 1, titleFont: "HKDisplayDark-Regular", titleSize: 30)

    static let poster = WindowStyle(
        isDark: false, background: HintColor(0xEFE2C6), surface: HintColor(0xF7EDD8),
        raised: HintColor(0xFFF8E9), ink: HintColor(0x1B2232), muted: HintColor(0x5F584A),
        rule: HintColor(0xB9AD95), accent: HintPalette.vermilion, onAccent: HintColor(0x1B2232),
        title: HintPalette.teal, titleShadow: HintPalette.vermilion, controlRadius: 8, panelRadius: 14,
        border: 1.5, titleFont: "HKDisplayLight-Regular", titleSize: 24)

    /// For the window itself, behind its title bar.
    public static let windowBackground = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return (isDark ? acid : poster).background.nsColor
    }

    static func mono(_ size: CGFloat) -> Font { .custom(HintMetrics.fontName, size: size) }
}

extension EnvironmentValues {
    var windowStyle: WindowStyle { colorScheme == .dark ? .acid : .poster }
    /// Secondary text. Full strength with Increase Contrast.
    var mutedInk: Color {
        (colorSchemeContrast == .increased ? windowStyle.ink : windowStyle.muted).color
    }
}

extension HintColor {
    var color: Color { Color(cgColor: cgColor) }
}

// MARK: Text

/// Headline with one offset copy behind it. One per window.
struct DisplayTitle: View {
    let text: String
    @Environment(\.windowStyle) private var style

    var body: some View {
        let offset = style.titleSize * 0.045
        ZStack(alignment: .topLeading) {
            if style.isDark {
                // An outline: the accent, with the background cut out of it.
                let line = style.titleSize * 0.028
                copy(style.titleShadow).offset(x: offset + line, y: offset + line)
                copy(style.background).offset(x: offset, y: offset)
            } else {
                copy(style.titleShadow).offset(x: offset, y: offset)
            }
            copy(style.title)
        }
        .accessibilityElement()
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
    }

    private func copy(_ color: HintColor) -> some View {
        Text(text.uppercased()).font(.custom(style.titleFont, size: style.titleSize))
            .foregroundStyle(color.color).fixedSize()
    }
}

struct SectionTitle: View {
    let text: String
    @Environment(\.mutedInk) private var muted

    var body: some View {
        Text(text).font(WindowStyle.mono(12)).foregroundStyle(muted).accessibilityAddTraits(.isHeader)
    }
}

// MARK: Containers

struct Panel<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.windowStyle) private var style

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style.panelRadius)
        VStack(spacing: 0) { content }
            .background(style.surface.color, in: shape)
            .overlay(
                shape.strokeBorder((style.isDark ? style.rule : style.ink).color, lineWidth: style.border))
    }
}

struct Separator: View {
    var isVertical = false
    @Environment(\.windowStyle) private var style

    var body: some View {
        style.rule.color.frame(width: isVertical ? 1 : nil, height: isVertical ? nil : 1)
    }
}

struct Row<Trailing: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 20) {
            RowLabel(title: title, detail: detail)
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(minHeight: 46)
    }
}

struct RowLabel: View {
    let title: String
    let detail: String
    @Environment(\.mutedInk) private var muted

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if !detail.isEmpty { Text(detail).font(.system(size: 12)).foregroundStyle(muted) }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Keys and labels

struct KeyCaps: View {
    let keys: [String]
    @Environment(\.windowStyle) private var style

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 13, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.bottom, 2)
                    .frame(minWidth: 26, minHeight: 26)
                    .background(style.raised.color, in: shape)
                    .overlay(alignment: .bottom) {
                        // Thicker lower edge, like the front of a key.
                        style.ink.color.frame(height: 3).clipShape(
                            UnevenRoundedRectangle(bottomLeadingRadius: 3, bottomTrailingRadius: 3))
                    }
                    .overlay(shape.strokeBorder(style.ink.color, lineWidth: style.border))
            }
        }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 3) }
}

/// A label as it looks on screen, enlarged.
struct LabelSample: View {
    var mode = HintMode.click
    var scale: CGFloat = 2.2
    /// Nil follows the window.
    var theme: HintTheme?
    @Environment(\.windowStyle) private var style
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let theme = theme ?? (contrast == .increased ? .contrast : style.isDark ? .acid : .poster)
        let painter = HintLabelPainter(theme: theme)
        let body = painter.size(count: 2)
        let margin: CGFloat = 4
        let size = CGSize(
            width: (body.width + margin * 2) * scale, height: (body.height + margin * 2) * scale)
        Image(
            nsImage: NSImage(size: size, flipped: true) { _ in
                guard let context = NSGraphicsContext.current?.cgContext else { return false }
                context.scaleBy(x: scale, y: scale)
                painter.draw("FJ", mode: mode, at: CGPoint(x: margin, y: margin))
                return true
            }
        )
        .padding(-margin * scale + 2)
        .accessibilityHidden(true)
    }
}

/// Labels in front of light, medium, busy and dark backgrounds.
struct LabelPreview: View {
    let theme: HintTheme
    let metrics: HintMetrics
    @Environment(\.windowStyle) private var style

    var body: some View {
        HStack(spacing: 0) {
            board { HintColor(0xFFFFFF).color }
            board { HintColor(0x8A8F98).color }
            board {
                if let photo = Self.photo {
                    Image(nsImage: photo).resizable().scaledToFill()
                } else {
                    // `swift run` and tests have no bundle.
                    LinearGradient(
                        colors: [HintPalette.teal.color, HintPalette.magenta.color, HintPalette.paper.color],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            board { HintColor(0x111111).color }
        }
        .frame(height: 104)
        .clipShape(RoundedRectangle(cornerRadius: max(0, style.panelRadius - 1)))
        .padding(style.border)
        .accessibilityElement()
        .accessibilityLabel("Preview of the labels")
    }

    /// NASA photo, see design/LICENSES.md.
    @MainActor private static let photo = Bundle.main.url(forResource: "reef", withExtension: "jpg")
        .flatMap { NSImage(contentsOf: $0) }

    private func board(@ViewBuilder _ background: () -> some View) -> some View {
        Color.clear.overlay(content: background).clipped().overlay {
            Canvas { context, _ in
                context.withCGContext { context in
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
                    let painter = HintLabelPainter(theme: theme, metrics: metrics)
                    painter.draw("FJ", at: CGPoint(x: 16, y: 20))
                    painter.draw("DK", typed: 1, at: CGPoint(x: 70, y: 20))
                    painter.draw("SL", at: CGPoint(x: 96, y: 64))
                    NSGraphicsContext.restoreGraphicsState()
                }
            }
        }
    }
}

// MARK: Controls

/// Text tabs with the bar of the labels under the current one.
struct TabBar: View {
    let titles: [String]
    let selected: String
    let select: (String) -> Void
    @Environment(\.windowStyle) private var style
    @Environment(\.mutedInk) private var muted

    var body: some View {
        HStack(spacing: 4) {
            ForEach(titles, id: \.self) { title in
                let isSelected = title == selected
                Button {
                    select(title)
                } label: {
                    Text(title).font(WindowStyle.mono(12))
                        .foregroundStyle(isSelected ? style.ink.color : muted)
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Capsule().fill(style.accent.color).frame(width: 18, height: 3)
                                    .padding(.bottom, 6)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        // Room for the window buttons.
        .padding(.leading, 92)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings sections")
    }
}

/// One of several pictures to choose from.
struct ChoiceCard<Picture: View>: View {
    let title: String
    let isSelected: Bool
    let select: () -> Void
    @ViewBuilder let picture: Picture
    @Environment(\.windowStyle) private var style

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style.panelRadius)
        Button(action: select) {
            VStack(alignment: .leading, spacing: 6) {
                picture.frame(height: 44)
                Text(title).font(WindowStyle.mono(12))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(style.surface.color, in: shape)
            .overlay {
                shape.strokeBorder(
                    (isSelected ? style.ink : style.rule).color, lineWidth: isSelected ? 2 : style.border)
            }
            .overlay(alignment: .bottomTrailing) {
                if isSelected {
                    Capsule().fill(style.accent.color).frame(width: 16, height: 4)
                        .padding(.trailing, 10).padding(.bottom, 16)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, select)
    }
}

/// Looks like the design, but VoiceOver still gets a native picker.
struct Segments<Value: Hashable>: View {
    let name: String
    let options: [(value: Value, short: String, long: String)]
    @Binding var selection: Value
    @Environment(\.windowStyle) private var style

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style.controlRadius)
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.short).font(WindowStyle.mono(12))
                        .foregroundStyle((isSelected ? style.background : style.ink).color)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 5)
                        .background(isSelected ? style.ink.color : .clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(style.ink.color, lineWidth: style.border))
        .accessibilityRepresentation {
            Picker(name, selection: $selection) {
                ForEach(options, id: \.value) { Text($0.long).tag($0.value) }
            }
        }
    }
}

struct LettersField: View {
    let name: String
    @Binding var text: String
    @Environment(\.windowStyle) private var style

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style.controlRadius)
        TextField("", text: $text)
            .textFieldStyle(.plain)
            .font(WindowStyle.mono(13))
            .kerning(0.8)
            .autocorrectionDisabled()
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(width: 230)
            .background(style.raised.color, in: shape)
            .overlay(shape.strokeBorder(style.ink.color, lineWidth: style.border))
            .accessibilityLabel(name)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.windowStyle) private var style
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: style.controlRadius)
        // Navy on orange is only 3.8:1, hence the large bold text and the swap for Increase Contrast.
        let swaps = !style.isDark && contrast == .increased
        let shadow: CGFloat = style.isDark ? 0 : 3
        let pressed = configuration.isPressed
        return configuration.label
            .font(WindowStyle.mono(14))
            .foregroundStyle((swaps ? style.raised : style.onAccent).color)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background((swaps ? style.ink : style.accent).color, in: shape)
            .overlay { if !style.isDark { shape.strokeBorder(style.ink.color, lineWidth: style.border) } }
            .offset(x: pressed ? shadow : 0, y: pressed ? shadow : 0)
            .background { if !style.isDark { shape.fill(style.ink.color).offset(x: shadow, y: shadow) } }
            .opacity(pressed && style.isDark ? 0.8 : 1)
            .contentShape(shape)
    }
}

struct QuietButtonStyle: ButtonStyle {
    @Environment(\.windowStyle) private var style
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: style.controlRadius)
        return configuration.label
            .font(WindowStyle.mono(12))
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(configuration.isPressed ? style.raised.color : .clear, in: shape)
            .overlay(shape.strokeBorder(style.ink.color, lineWidth: style.border))
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// Looks like the design, but VoiceOver still gets a native switch.
struct SwitchStyle: ToggleStyle {
    @Environment(\.windowStyle) private var style

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 20) {
            configuration.label
            Spacer(minLength: 0)
            Button {
                configuration.isOn.toggle()
            } label: {
                let isOn = configuration.isOn
                Capsule()
                    .fill((isOn ? style.accent : style.ink).color)
                    .overlay {
                        if !isOn { Capsule().fill(style.surface.color).padding(style.border) }
                    }
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Circle().fill((isOn ? style.onAccent : style.ink).color).frame(width: 14)
                            .padding(.horizontal, 4)
                    }
                    .frame(width: 38, height: 22)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}
