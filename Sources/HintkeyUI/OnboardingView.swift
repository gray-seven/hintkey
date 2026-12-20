import HintkeyCore
import SwiftUI

@MainActor
@Observable
public final class OnboardingModel {
    public var isTrusted: Bool
    public var shortcuts: [HotkeyAction: Shortcut]
    @ObservationIgnored public var onOpenSettings: () -> Void = {}
    @ObservationIgnored public var onDone: () -> Void = {}

    public init(isTrusted: Bool, shortcuts: [HotkeyAction: Shortcut]) {
        self.isTrusted = isTrusted
        self.shortcuts = shortcuts
    }
}

/// Asks for the Accessibility permission, then turns into a short cheat sheet once it is granted.
public struct OnboardingView: View {
    let model: OnboardingModel
    @State private var showsHelp: Bool
    @Environment(\.windowStyle) private var style
    @Environment(\.mutedInk) private var muted

    public init(model: OnboardingModel) {
        self.init(model: model, showsHelp: false)
    }

    init(model: OnboardingModel, showsHelp: Bool) {
        self.model = model
        _showsHelp = State(initialValue: showsHelp)
    }

    public var body: some View {
        HStack(spacing: 0) {
            // From Assets.xcassets in the app bundle. Awake while waiting, asleep once there is nothing to do.
            Image(model.isTrusted ? "MouseAsleep" : "MouseAwake")
                .frame(width: 240, height: 470)
                .accessibilityHidden(true)
            Separator(isVertical: true)
            VStack(alignment: .leading, spacing: 0) {
                if model.isTrusted { ready } else { request }
            }
            .font(.system(size: 13))
            .lineSpacing(2)
            .padding(.top, 34)
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 640, height: 470)
        .foregroundStyle(style.ink.color)
        .background(style.background.color)
    }

    @ViewBuilder private var request: some View {
        DisplayTitle(text: "One switch")
        paragraph(
            "macOS calls it Accessibility. Hintkey uses it to find the buttons on your screen, read the keys you type while hints are showing, and click for you."
        )
        .padding(.top, 12)
        VStack(alignment: .leading, spacing: 8) {
            step(1, "Open Accessibility settings with the button below.")
            step(2, "Turn on the switch next to Hintkey. macOS may ask for your password.")
            step(3, "Come back here. This window updates by itself.")
        }
        .padding(.vertical, 14)
        Text("Nothing you type or see leaves your Mac.")
            .padding(.leading, 12)
            .overlay(alignment: .leading) { style.accent.color.frame(width: 3) }
        Button("Open Accessibility Settings", action: model.onOpenSettings)
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
            .padding(.top, 14)
        HStack(spacing: 8) {
            Circle().strokeBorder(style.accent.color, lineWidth: 2).frame(width: 10, height: 10)
            Text("Waiting for the switch").font(WindowStyle.mono(12))
        }
        .padding(.top, 14)
        DisclosureGroup("The switch is on, but nothing happens", isExpanded: $showsHelp) {
            paragraph(
                "macOS sometimes keeps the permission of an older copy. Select Hintkey in the list, remove it with the – button, then add it again with +."
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
        }
        .font(.system(size: 12))
        .foregroundStyle(muted)
        .padding(.top, 8)
    }

    @ViewBuilder private var ready: some View {
        DisplayTitle(text: "You’re set")
        Text("Switch to any app and try these.").padding(.vertical, 12)
        Panel {
            ForEach(HotkeyAction.allCases, id: \.self) { action in
                if action != HotkeyAction.allCases.first { Separator() }
                Row(title: action.title, detail: action.explanation) {
                    if let shortcut = model.shortcuts[action] {
                        KeyCaps(keys: shortcut.keyCaps(layout: .current()))
                            .accessibilityElement()
                            .accessibilityLabel(shortcut.displayString(layout: .current()))
                    }
                }
            }
        }
        paragraph(
            "Type a label to click it. Hold ⇧ on the last letter to right-click, ⌘ to double-click, ⌥ to only move the pointer. Esc leaves any mode."
        )
        .foregroundStyle(muted)
        .padding(.vertical, 14)
        Button("Done", action: model.onDone)
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).fixedSize(horizontal: false, vertical: true)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(number)").font(WindowStyle.mono(13)).foregroundStyle(muted)
                .frame(width: 26, alignment: .leading)
            paragraph(text)
        }
        .accessibilityElement(children: .combine)
    }
}
