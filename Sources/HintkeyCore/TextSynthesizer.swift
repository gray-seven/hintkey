import Carbon.HIToolbox
import CoreGraphics

/// Types text by posting key events. Needs the Accessibility permission.
public struct TextSynthesizer: Sendable {
    enum Stroke: Equatable {
        case text([UInt16])
        case key(UInt16)
    }

    public init() {}

    /// Input methods such as Telex or Pinyin would turn the typed letters into something else.
    @MainActor
    public static var isInputMethodActive: Bool {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
            let type = TISGetInputSourceProperty(source, kTISPropertyInputSourceType)
        else { return false }
        return !CFEqual(Unmanaged<CFString>.fromOpaque(type).takeUnretainedValue(), kTISTypeKeyboardLayout)
    }

    public func type(_ text: String) {
        for stroke in Self.strokes(text) {
            for isDown in [true, false] {
                var keyCode: UInt16 = 0
                if case .key(let code) = stroke { keyCode = code }
                guard let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: isDown)
                else { continue }
                if case .text(let units) = stroke {
                    event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                }
                event.flags = []
                event.setIntegerValueField(.eventSourceUserData, value: MouseSynthesizer.eventTag)
                event.post(tap: .cghidEventTap)
            }
            // Apps drop characters that arrive in one burst.
            usleep(4000)
        }
    }

    /// One event holds at most 20 UTF-16 units. Characters are never split. Return and Tab are real keys.
    static func strokes(_ text: String) -> [Stroke] {
        var strokes: [Stroke] = []
        var units: [UInt16] = []
        func flush() {
            if !units.isEmpty { strokes.append(.text(units)) }
            units = []
        }
        for character in text {
            switch character {
            case "\n", "\r\n", "\r":
                flush()
                strokes.append(.key(KeyCode.returnKey))
            case "\t":
                flush()
                strokes.append(.key(KeyCode.tab))
            default:
                let next = Array(character.utf16)
                if units.count + next.count > 20 { flush() }
                units += next
            }
        }
        flush()
        return strokes
    }
}
