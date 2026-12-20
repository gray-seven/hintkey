import HintkeyCore
import Observation

public enum SettingsTab: String, CaseIterable, Sendable {
    case keys = "Keys"
    case labels = "Labels"
    case apps = "Apps"
    case about = "About"
}

/// Whether macOS opens Hintkey at login. The system keeps this, not the preferences, because people can also
/// change it in System Settings.
public enum LoginState: Equatable, Sendable {
    case off, on
    /// Turned on here, but switched off in System Settings.
    case needsApproval
    /// Not running from an app bundle.
    case unavailable
}

@MainActor
@Observable
public final class SettingsModel {
    public var tab = SettingsTab.keys
    public var preferences: Preferences {
        didSet { if preferences != oldValue { onChange(preferences) } }
    }
    public var loginState = LoginState.off
    /// Why the last change to the login state failed.
    public var loginProblem: String?
    public let version: String

    @ObservationIgnored public var onChange: (Preferences) -> Void = { _ in }
    @ObservationIgnored public var onRecordingChange: (Bool) -> Void = { _ in }
    @ObservationIgnored public var onLoginChange: (Bool) -> Void = { _ in }
    @ObservationIgnored public var onOpenLoginSettings: () -> Void = {}
    /// Lets the user pick apps, and returns them.
    @ObservationIgnored public var onChooseApps: () -> [ExcludedApp] = { [] }

    public init(preferences: Preferences, version: String = "") {
        self.preferences = preferences
        self.version = version
    }

    func addApps() {
        for app in onChooseApps() where !preferences.excludes(app.bundleID) {
            preferences.excludedApps.append(app)
        }
        preferences.excludedApps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func remove(_ app: ExcludedApp) {
        preferences.excludedApps.removeAll { $0 == app }
    }
}
