import HintkeyCore
import HintkeyDesign
import SwiftUI

/// Fills the whole window. The tabs sit next to the window buttons.
public struct SettingsView: View {
    @Bindable var model: SettingsModel
    @Environment(\.windowStyle) private var style

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 0) {
            TabBar(titles: SettingsTab.allCases.map(\.rawValue), selected: model.tab.rawValue) {
                model.tab = SettingsTab(rawValue: $0) ?? .keys
            }
            Separator()
            switch model.tab {
            case .keys: page { KeySettings(model: model) }
            case .labels: page { LabelSettings(model: model) }
            case .apps where model.preferences.excludedApps.isEmpty: NoExcludedApps(model: model)
            case .apps: page { AppSettings(model: model) }
            case .about: page { AboutView(version: model.version) }
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(style.ink.color)
        .frame(width: 640)
        .fixedSize(horizontal: false, vertical: true)
        .background(style.background.color)
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
    }
}

// MARK: Keys

private struct KeySettings: View {
    @Bindable var model: SettingsModel

    var body: some View {
        SectionTitle(text: "Shortcuts").padding(.bottom, 8)
        Panel {
            ForEach(HotkeyAction.allCases, id: \.self) { action in
                if action != HotkeyAction.allCases.first { Separator() }
                Row(title: action.title, detail: action.explanation) {
                    ShortcutRecorder(
                        name: action.title, shortcut: binding(for: action), taken: taken(except: action),
                        onRecordingChange: model.onRecordingChange)
                }
            }
        }
        .padding(.bottom, 20)

        SectionTitle(text: "On the last letter").padding(.bottom, 8)
        Panel {
            HStack(spacing: 0) {
                sample(.click, "", "Click")
                Separator(isVertical: true)
                sample(.rightClick, "⇧", "Right-click")
                Separator(isVertical: true)
                sample(.doubleClick, "⌘", "Double-click")
                Separator(isVertical: true)
                sample(.move, "⌥", "Move only")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 20)

        Panel {
            toggle(
                "Return the pointer after clicking", "Leave this off if menus or tooltips close too early.",
                $model.preferences.restoresPointer)
            Separator()
            toggle("Open at login", loginDetail, opensAtLogin).disabled(model.loginState == .unavailable)
            if model.loginState == .needsApproval {
                Button("Open Login Items Settings", action: model.onOpenLoginSettings)
                    .buttonStyle(QuietButtonStyle())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .bottom], 14)
            }
        }
        .padding(.bottom, 20)

        Button("Restore Defaults") {
            model.preferences.shortcuts = Preferences.defaults.shortcuts
            model.preferences.restoresPointer = Preferences.defaults.restoresPointer
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(
            model.preferences.shortcuts == Preferences.defaults.shortcuts
                && model.preferences.restoresPointer == Preferences.defaults.restoresPointer)
    }

    private var loginDetail: String {
        if let problem = model.loginProblem { return problem }
        return switch model.loginState {
        case .needsApproval: "macOS is blocking this. Turn on Hintkey under Login Items."
        case .unavailable: "Only available in the Hintkey app."
        case .on, .off: ""
        }
    }

    private var opensAtLogin: Binding<Bool> {
        Binding {
            model.loginState == .on || model.loginState == .needsApproval
        } set: {
            model.onLoginChange($0)
        }
    }

    private func toggle(_ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { RowLabel(title: title, detail: detail) }
            .toggleStyle(SwitchStyle())
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(minHeight: 46)
    }

    private func sample(_ mode: HintMode, _ key: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            LabelSample(mode: mode)
            HStack(spacing: 8) {
                if !key.isEmpty { Text(key) }
                Text(title)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func binding(for action: HotkeyAction) -> Binding<Shortcut> {
        Binding {
            model.preferences.shortcuts[action] ?? Preferences.defaults.shortcuts[action]!
        } set: {
            model.preferences.shortcuts[action] = $0
        }
    }

    private func taken(except action: HotkeyAction) -> [Shortcut] {
        model.preferences.shortcuts.filter { $0.key != action }.map(\.value)
    }
}

extension HotkeyAction {
    public var title: String {
        switch self {
        case .hints: "Show Hints"
        case .search: "Search"
        case .scroll: "Scroll"
        }
    }

    var explanation: String {
        switch self {
        case .hints: "Label everything you can click"
        case .search: "Find a button or link by name"
        case .scroll: "Scroll with H J K L"
        }
    }
}
