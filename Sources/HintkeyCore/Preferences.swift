import Foundation

public enum LabelTheme: String, CaseIterable, Codable, Sendable {
    /// Follows dark mode, light mode and Increase Contrast.
    case auto
    case acid, poster, contrast
}

public enum LabelSize: String, CaseIterable, Codable, Sendable {
    case small, medium, large
}

/// An app that Hintkey leaves alone.
public struct ExcludedApp: Codable, Hashable, Sendable {
    public var bundleID: String
    /// As it was when the app was added, because the app may not be installed any more.
    public var name: String

    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}

public struct Preferences: Codable, Equatable, Sendable {
    public var shortcuts: [HotkeyAction: Shortcut]
    /// Puts the pointer back where it was after a click.
    public var restoresPointer = false
    public var labelAlphabet = Labeler.defaultAlphabet
    public var labelTheme = LabelTheme.auto
    public var labelSize = LabelSize.medium
    public var excludedApps: [ExcludedApp] = []

    public static let defaults = Preferences(shortcuts: [
        .hints: Shortcut(keyCode: 3, modifiers: [.control, .option]),  // F
        .search: Shortcut(keyCode: 44, modifiers: [.control, .option]),  // Slash
        .scroll: Shortcut(keyCode: 38, modifiers: [.control, .option]),  // J
    ])

    private static let key = "preferences"
    /// The default until December 2026. Nobody could choose it, so saved copies move to the new default.
    private static let formerAlphabet = "fjdkslaghrueiwovncm"

    public init(shortcuts: [HotkeyAction: Shortcut]) {
        self.shortcuts = shortcuts
    }

    /// Whatever is missing or unknown gets its default, so updates and downgrades keep the rest.
    public init(from decoder: any Decoder) throws {
        self = .defaults
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        func read<Value: Decodable>(_ key: CodingKeys, into value: inout Value) {
            if let new = try? saved.decode(Value.self, forKey: key) { value = new }
        }
        read(.shortcuts, into: &shortcuts)
        read(.restoresPointer, into: &restoresPointer)
        read(.labelAlphabet, into: &labelAlphabet)
        read(.labelTheme, into: &labelTheme)
        read(.labelSize, into: &labelSize)
        read(.excludedApps, into: &excludedApps)
        if labelAlphabet == Self.formerAlphabet { labelAlphabet = Labeler.defaultAlphabet }
    }

    /// Unreadable data falls back to the defaults.
    public static func load(from store: UserDefaults = .standard) -> Preferences {
        guard let data = store.data(forKey: key) else { return .defaults }
        return (try? JSONDecoder().decode(Preferences.self, from: data)) ?? .defaults
    }

    public func save(to store: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        store.set(data, forKey: Self.key)
    }

    public func excludes(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return excludedApps.contains { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame }
    }
}
