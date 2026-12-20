public enum ScrollDirection: Hashable, Sendable {
    case up, down, left, right
}

public enum ScrollCommand: Equatable, Sendable {
    case start(ScrollDirection, fast: Bool)
    case stop(ScrollDirection)
    case halfPage(ScrollDirection)
    case jump(ScrollDirection)
    case cycleArea(forward: Bool)
    case selectArea(Int)
}

/// Turns key events into Vim-style scroll commands.
public struct ScrollKeyParser: Sendable {
    private var pendingG = false

    public init() {}

    public mutating func handle(_ event: KeyEvent, layout: KeyboardLayout) -> ScrollCommand? {
        guard event.kind != .modifiersChanged else { return nil }
        let direction = direction(for: event.keyCode, layout: layout)

        if event.kind == .up { return direction.map { .stop($0) } }
        guard !event.isRepeat else { return nil }

        let completesG = pendingG
        pendingG = false
        let shift = event.modifiers.contains(.shift)

        if let direction { return .start(direction, fast: shift) }
        if event.keyCode == KeyCode.tab { return .cycleArea(forward: !shift) }
        if let digit = KeyCode.digit(event.keyCode), digit > 0 { return .selectArea(digit - 1) }

        switch layout.character(for: event.keyCode) {
        case "d": return .halfPage(.down)
        case "u": return .halfPage(.up)
        case "g" where shift: return .jump(.down)
        case "g" where completesG: return .jump(.up)
        case "g":
            pendingG = true
            return nil
        default: return nil
        }
    }

    private func direction(for keyCode: UInt16, layout: KeyboardLayout) -> ScrollDirection? {
        switch keyCode {
        case KeyCode.leftArrow: return .left
        case KeyCode.downArrow: return .down
        case KeyCode.upArrow: return .up
        case KeyCode.rightArrow: return .right
        default: break
        }
        switch layout.character(for: keyCode) {
        case "h": return .left
        case "j": return .down
        case "k": return .up
        case "l": return .right
        default: return nil
        }
    }
}
