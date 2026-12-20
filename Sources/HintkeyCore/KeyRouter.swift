public enum HotkeyAction: String, CaseIterable, Codable, Sendable {
    case hints, search, scroll
}

public struct KeyEvent: Equatable, Sendable {
    public enum Kind: Sendable { case down, up, modifiersChanged }

    public var kind: Kind
    public var keyCode: UInt16
    public var modifiers: Modifiers
    public var isRepeat: Bool

    public init(_ kind: Kind, keyCode: UInt16, modifiers: Modifiers = [], isRepeat: Bool = false) {
        self.kind = kind
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.isRepeat = isRepeat
    }
}

/// Decides, for each keyboard event, whether other apps get to see it.
///
/// The decision has to be made synchronously inside the event tap, before any scan has finished, so this is
/// a small value type with no dependencies. Three rules matter:
///
/// - Capturing starts with the hotkey itself. Keys typed before labels appear are delivered, not leaked.
/// - A key-up is swallowed only if its key-down was. Otherwise other apps see a key stuck up or down.
/// - Modifiers still held from the hotkey do not count until released. ⌃⌥F then a quick "J" is a plain J.
public struct KeyRouter: Sendable {
    public enum Decision: Equatable, Sendable {
        case pass
        case swallow
        /// Swallow, and start this mode.
        case begin(HotkeyAction)
        /// Swallow, and hand the event to the running mode.
        case deliver(KeyEvent)
        /// Let other apps see it, and hand it to the running mode as well.
        case observe(KeyEvent)
        /// Swallow, and leave the running mode. Capturing has already stopped.
        case cancel
    }

    public var bindings: [HotkeyAction: Shortcut]
    /// Set while the user records a new shortcut.
    public var isSuspended = false
    /// Set while an app is in front that Hintkey leaves alone.
    public var isInExcludedApp = false

    public private(set) var isCapturing = false
    /// Identifies the current capture, so a late `endCapture` cannot stop a newer one.
    public private(set) var generation = 0

    private var swallowedKeys: Set<UInt16> = []
    private var staleModifiers: Modifiers = []

    public init(bindings: [HotkeyAction: Shortcut]) {
        self.bindings = bindings
    }

    public mutating func endCapture(generation: Int) {
        if generation == self.generation { isCapturing = false }
    }

    public mutating func handle(_ event: KeyEvent) -> Decision {
        switch event.kind {
        case .modifiersChanged:
            staleModifiers.formIntersection(event.modifiers)
            return isCapturing ? .observe(fresh(event)) : .pass

        case .up:
            guard swallowedKeys.remove(event.keyCode) != nil else { return .pass }
            return isCapturing ? .deliver(fresh(event)) : .swallow

        case .down:
            return handleDown(event)
        }
    }

    private mutating func handleDown(_ event: KeyEvent) -> Decision {
        if event.isRepeat, swallowedKeys.contains(event.keyCode) {
            return isCapturing ? .deliver(fresh(event)) : .swallow
        }
        if (isSuspended || isInExcludedApp) && !isCapturing { return .pass }

        if !event.isRepeat, let action = action(for: event) {
            swallowedKeys.insert(event.keyCode)
            staleModifiers = event.modifiers
            isCapturing = true
            generation += 1
            return .begin(action)
        }
        guard isCapturing else {
            // A key-up can get lost, for example while a password field has secure input enabled.
            swallowedKeys.remove(event.keyCode)
            return .pass
        }

        swallowedKeys.insert(event.keyCode)
        // Handled here rather than by the app, so Escape frees the keyboard even if the main thread is stuck.
        if event.keyCode == KeyCode.escape {
            isCapturing = false
            return .cancel
        }
        return .deliver(fresh(event))
    }

    private func action(for event: KeyEvent) -> HotkeyAction? {
        let shortcut = Shortcut(keyCode: event.keyCode, modifiers: event.modifiers)
        return HotkeyAction.allCases.first { bindings[$0] == shortcut }
    }

    private func fresh(_ event: KeyEvent) -> KeyEvent {
        var event = event
        event.modifiers.subtract(staleModifiers)
        return event
    }
}
