import Carbon.HIToolbox

/// Maps key codes to characters without going through the active input method.
///
/// Labels have to work while Telex, Pinyin, Kana or Gureum is selected, so this always reads the current
/// *ASCII-capable* layout instead of the characters attached to the key event.
public struct KeyboardLayout: Sendable, Equatable {
    private let plain: [UInt16: Character]
    private let shifted: [UInt16: Character]

    public init(plain: [UInt16: Character], shifted: [UInt16: Character] = [:]) {
        self.plain = plain
        self.shifted = shifted
    }

    public func character(for keyCode: UInt16, shift: Bool = false) -> Character? {
        (shift ? shifted[keyCode] : nil) ?? plain[keyCode]
    }

    /// Text Input Sources may only be used on the main thread.
    @MainActor
    public static func current() -> KeyboardLayout {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return KeyboardLayout(plain: [:]) }

        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else {
                return KeyboardLayout(plain: [:])
            }
            return KeyboardLayout(
                plain: table(layout, modifierState: 0),
                shifted: table(layout, modifierState: UInt32(shiftKey >> 8) & 0xFF)
            )
        }
    }

    private static func table(
        _ layout: UnsafePointer<UCKeyboardLayout>, modifierState: UInt32
    ) -> [UInt16: Character] {
        var result: [UInt16: Character] = [:]
        for keyCode in UInt16(0)..<127 {
            var deadKeys: UInt32 = 0
            var length = 0
            var units = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(
                layout, keyCode, UInt16(kUCKeyActionDown), modifierState, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, units.count, &length, &units)
            guard status == noErr, length > 0 else { continue }
            let text = String(utf16CodeUnits: units, count: length)
            guard let character = text.first, text.count == 1,
                character.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F })
            else { continue }
            result[keyCode] = character
        }
        return result
    }
}
