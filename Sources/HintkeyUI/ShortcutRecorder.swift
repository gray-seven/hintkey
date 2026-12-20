import AppKit
import HintkeyCore
import SwiftUI

/// A button that records the next key combination.
struct ShortcutRecorder: View {
    let name: String
    @Binding var shortcut: Shortcut
    /// Shortcuts used by the other actions.
    let taken: [Shortcut]
    /// Global hotkeys have to be paused, or they would swallow the keys being recorded.
    let onRecordingChange: (Bool) -> Void

    @State private var monitor: Any?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Button(action: toggle) {
                if monitor == nil {
                    KeyCaps(keys: shortcut.keyCaps(layout: .current()))
                } else {
                    Text("Press keys…").font(WindowStyle.mono(12)).frame(minHeight: 26)
                }
            }
            .buttonStyle(.plain)
            .help("Click to record a new shortcut")
            .accessibilityLabel("\(name) shortcut")
            .accessibilityValue(shortcut.displayString(layout: .current()))
            if let problem {
                Text(problem).font(.caption).foregroundStyle(.red)
            }
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop()
        }
    }

    private func toggle() {
        if monitor != nil { return stop() }
        problem = nil
        onRecordingChange(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            record(event)
            return nil
        }
    }

    private func record(_ event: NSEvent) {
        let modifiers = event.cgEvent.map { Modifiers($0.flags) } ?? []
        if event.keyCode == KeyCode.escape { return stop() }
        let candidate = Shortcut(keyCode: event.keyCode, modifiers: modifiers)
        if !candidate.isUsableGlobally {
            problem = "Add ⌃, ⌥ or ⌘"
        } else if taken.contains(candidate) {
            problem = "Already in use"
        } else {
            problem = nil
            shortcut = candidate
            stop()
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        onRecordingChange(false)
    }
}

extension Shortcut {
    /// One string per key, in the order macOS menus use.
    func keyCaps(layout: KeyboardLayout) -> [String] {
        let key = displayString(layout: layout).dropFirst(modifiers.symbols.count)
        return modifiers.symbols.map(String.init) + [String(key)]
    }
}
