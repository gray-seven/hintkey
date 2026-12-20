import CoreGraphics

public struct Modifiers: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let control = Modifiers(rawValue: 1 << 0)
    public static let option = Modifiers(rawValue: 1 << 1)
    public static let shift = Modifiers(rawValue: 1 << 2)
    public static let command = Modifiers(rawValue: 1 << 3)

    public init(_ flags: CGEventFlags) {
        var value: Modifiers = []
        if flags.contains(.maskControl) { value.insert(.control) }
        if flags.contains(.maskAlternate) { value.insert(.option) }
        if flags.contains(.maskShift) { value.insert(.shift) }
        if flags.contains(.maskCommand) { value.insert(.command) }
        self = value
    }

    /// Symbols in the order macOS menus use.
    public var symbols: String {
        var text = ""
        if contains(.control) { text += "⌃" }
        if contains(.option) { text += "⌥" }
        if contains(.shift) { text += "⇧" }
        if contains(.command) { text += "⌘" }
        return text
    }
}

/// Virtual key codes that mean the same on every keyboard layout.
public enum KeyCode {
    public static let returnKey: UInt16 = 36
    public static let tab: UInt16 = 48
    public static let space: UInt16 = 49
    public static let delete: UInt16 = 51
    public static let escape: UInt16 = 53
    public static let keypadEnter: UInt16 = 76
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126

    /// The number row by position, for layouts such as AZERTY where digits need Shift.
    public static func digit(_ keyCode: UInt16) -> Int? {
        [18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9, 29: 0][keyCode]
    }

    static let names: [UInt16: String] = [
        returnKey: "↩", tab: "⇥", space: "Space", delete: "⌫", escape: "⎋", keypadEnter: "⌤",
        leftArrow: "←", rightArrow: "→", downArrow: "↓", upArrow: "↑",
        115: "↖", 119: "↘", 116: "⇞", 121: "⇟", 117: "⌦",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]

    static func isFunctionKey(_ keyCode: UInt16) -> Bool {
        names[keyCode]?.first == "F"
    }
}

/// A global shortcut. Stored by physical key, so it survives switching input sources.
public struct Shortcut: Hashable, Codable, Sendable {
    public var keyCode: UInt16
    public var modifiers: Modifiers

    public init(keyCode: UInt16, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Plain letters, or letters with only Shift, would swallow normal typing.
    public var isUsableGlobally: Bool {
        guard keyCode != KeyCode.escape else { return false }
        return KeyCode.isFunctionKey(keyCode) || !modifiers.subtracting(.shift).isEmpty
    }

    public func displayString(layout: KeyboardLayout) -> String {
        let key =
            KeyCode.names[keyCode]
            ?? layout.character(for: keyCode).map { String($0).uppercased() }
            ?? "Key \(keyCode)"
        return modifiers.symbols + key
    }
}
