import CoreGraphics
import Foundation
import HintkeyCore

/// Sees every key press before other apps do.
///
/// The tap runs on its own thread. macOS holds back all keyboard input until the callback returns, so it must
/// not wait for the main thread, which may be busy drawing.
final class EventTap: @unchecked Sendable {
    enum Output: Sendable {
        case begin(HotkeyAction, generation: Int)
        case deliver(KeyEvent)
        case cancel
    }

    private let lock = NSLock()
    private var router: KeyRouter  // guarded by `lock`
    private var port: CFMachPort?  // guarded by `lock`
    private var runLoop: CFRunLoop?  // guarded by `lock`
    private let onOutput: @MainActor @Sendable (Output) -> Void

    init(bindings: [HotkeyAction: Shortcut], onOutput: @escaping @MainActor @Sendable (Output) -> Void) {
        router = KeyRouter(bindings: bindings)
        self.onOutput = onOutput
    }

    var isRunning: Bool { lock.withLock { port != nil } }

    func setBindings(_ bindings: [HotkeyAction: Shortcut]) {
        lock.withLock { router.bindings = bindings }
    }

    func setSuspended(_ isSuspended: Bool) {
        lock.withLock { router.isSuspended = isSuspended }
    }

    func setInExcludedApp(_ isExcluded: Bool) {
        lock.withLock { router.isInExcludedApp = isExcluded }
    }

    func endCapture(generation: Int) {
        lock.withLock { router.endCapture(generation: generation) }
    }

    /// Returns false without the Accessibility permission.
    func start() -> Bool {
        guard !isRunning else { return true }
        let types: [CGEventType] = [
            .keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard
            let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: mask,
                callback: { _, type, event, context in
                    guard let context else { return Unmanaged.passUnretained(event) }
                    let tap = Unmanaged<EventTap>.fromOpaque(context).takeUnretainedValue()
                    return tap.handle(type, event) ? nil : Unmanaged.passUnretained(event)
                },
                userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        lock.withLock { self.port = port }

        let thread = Thread { [self] in
            guard let port = lock.withLock({ self.port }) else { return }
            let source = CFMachPortCreateRunLoopSource(nil, port, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            lock.withLock { runLoop = CFRunLoopGetCurrent() }
            CFRunLoopRun()
        }
        thread.name = "Hintkey event tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    func stop() {
        let (port, runLoop) = lock.withLock {
            defer {
                self.port = nil
                self.runLoop = nil
                router.endCapture(generation: router.generation)
            }
            return (self.port, self.runLoop)
        }
        if let port { CFMachPortInvalidate(port) }
        if let runLoop { CFRunLoopStop(runLoop) }
    }

    /// Returns true to swallow the event.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let kind: KeyEvent.Kind
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let port = lock.withLock({ port }) { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            // The user reached for the mouse, so get out of the way. Our own clicks do not count.
            if event.getIntegerValueField(.eventSourceUserData) != MouseSynthesizer.eventTag {
                cancelCapture()
            }
            return false
        case .keyDown: kind = .down
        case .keyUp: kind = .up
        case .flagsChanged: kind = .modifiersChanged
        default: return false
        }

        let key = KeyEvent(
            kind, keyCode: UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
            modifiers: Modifiers(event.flags),
            isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
        let (decision, generation) = lock.withLock { (router.handle(key), router.generation) }
        switch decision {
        case .pass: return false
        case .swallow: break
        case .observe(let key):
            send(.deliver(key))
            return false
        case .begin(let action): send(.begin(action, generation: generation))
        case .deliver(let key): send(.deliver(key))
        case .cancel: send(.cancel)
        }
        return true
    }

    private func cancelCapture() {
        let wasCapturing = lock.withLock {
            defer { router.endCapture(generation: router.generation) }
            return router.isCapturing
        }
        if wasCapturing { send(.cancel) }
    }

    /// The main queue is serial, so keys arrive in the order they were typed.
    private func send(_ output: Output) {
        DispatchQueue.main.async { [onOutput] in onOutput(output) }
    }
}
