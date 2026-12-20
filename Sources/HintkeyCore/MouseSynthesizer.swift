import CoreGraphics

public enum ClickAction: Equatable, Sendable {
    case click, rightClick, doubleClick, move

    /// ⇧ right-clicks, ⌘ double-clicks, ⌥ only moves the pointer.
    public init(modifiers: Modifiers) {
        if modifiers.contains(.option) {
            self = .move
        } else if modifiers.contains(.shift) {
            self = .rightClick
        } else if modifiers.contains(.command) {
            self = .doubleClick
        } else {
            self = .click
        }
    }
}

/// Posts mouse events. Needs the Accessibility permission.
public struct MouseSynthesizer: Sendable {
    /// Marks our own events, so the event tap does not mistake them for the user's.
    public static let eventTag: Int64 = 0x48_4B_45_59

    public init() {}

    public var location: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    public func perform(_ action: ClickAction, at point: CGPoint) {
        post(.mouseMoved, at: point)
        switch action {
        case .move: break
        case .click: press(.left, at: point, count: 1)
        case .rightClick: press(.right, at: point, count: 1)
        case .doubleClick:
            press(.left, at: point, count: 1)
            press(.left, at: point, count: 2)
        }
    }

    public func move(to point: CGPoint) {
        post(.mouseMoved, at: point)
    }

    /// Positive `dy` moves towards the end of the document, positive `dx` to the right.
    public func scroll(dx: Int, dy: Int) {
        guard
            let event = CGEvent(
                scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                wheel1: Int32(clamping: -dy), wheel2: Int32(clamping: -dx), wheel3: 0)
        else { return }
        send(event)
    }

    private func press(_ button: CGMouseButton, at point: CGPoint, count: Int64) {
        let types: [CGEventType] =
            button == .left ? [.leftMouseDown, .leftMouseUp] : [.rightMouseDown, .rightMouseUp]
        for type in types { post(type, at: point, button: button, count: count) }
    }

    private func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton = .left, count: Int64 = 0)
    {
        guard
            let event = CGEvent(
                mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)
        else { return }
        event.setIntegerValueField(.mouseEventClickState, value: count)
        send(event)
    }

    private func send(_ event: CGEvent) {
        // The user is often still holding ⇧ or ⌘ from the label. Apps must not see a ⇧-click.
        event.flags = []
        event.setIntegerValueField(.eventSourceUserData, value: Self.eventTag)
        event.post(tap: .cghidEventTap)
    }
}
