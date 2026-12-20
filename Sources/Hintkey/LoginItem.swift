import HintkeyUI
import ServiceManagement

/// Opens Hintkey at login. macOS keeps the setting and shows it in System Settings > General > Login Items.
@MainActor
enum LoginItem {
    static var state: LoginState {
        // `swift run` has no bundle to register.
        guard Bundle.main.bundleIdentifier != nil else { return .unavailable }
        return switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        case .notRegistered, .notFound: .off
        @unknown default: .off
        }
    }

    static func set(_ isOn: Bool) throws {
        if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    static func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
