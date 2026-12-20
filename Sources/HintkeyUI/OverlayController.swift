import AppKit
import HintkeyCore
import HintkeyDesign

/// Owns one transparent window per display.
@MainActor
public final class OverlayController {
    private var panels: [(panel: NSPanel, view: OverlayView)] = []
    private let images = LabelImages()
    private var labelTheme = LabelTheme.auto
    private var warmUpTask: Task<Void, Never>?
    private var observer: (any NSObjectProtocol)?

    public init() {
        rebuild()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
    }

    /// - Parameter focus: The display containing this point gets the query bar.
    public func show(_ content: OverlayContent, focus: CGPoint) {
        let focused = panels.firstIndex { $0.view.screenFrame.contains(focus) } ?? 0
        for (index, entry) in panels.enumerated() {
            entry.view.showsBar = index == focused
            entry.view.content = content
            entry.view.displayIfNeeded()
            entry.panel.orderFrontRegardless()
        }
    }

    public func setStyle(theme: LabelTheme, size: LabelSize) {
        labelTheme = theme
        images.metrics = size.metrics
        for entry in panels { entry.view.labelTheme = theme }
    }

    public func warmUp(labels: [String]) {
        let scales = Set(panels.map(\.panel.backingScaleFactor))
        let theme = labelTheme.resolved(for: NSApp.effectiveAppearance)
        warmUpTask?.cancel()
        warmUpTask = Task { [images] in
            for scale in scales {
                for label in labels where !Task.isCancelled {
                    _ = images.image(for: label.uppercased(), theme: theme, scale: scale)
                    // In small steps. A key press in between must not wait.
                    await Task.yield()
                }
            }
        }
    }

    public func hide() {
        for entry in panels {
            entry.panel.orderOut(nil)
            entry.view.content = nil
        }
    }

    private func rebuild() {
        for entry in panels { entry.panel.close() }
        let screens = NSScreen.screens
        let primaryHeight = screens.first?.frame.height ?? 0
        panels = screens.map { screen in
            let panel = NSPanel(
                contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
                defer: false)
            panel.isReleasedWhenClosed = false
            // Above open menus. Never key, never clickable: menus close when another window takes focus.
            panel.level = .screenSaver
            panel.ignoresMouseEvents = true
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.animationBehavior = .none
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            let view = OverlayView(
                screenFrame: ScreenSpace.fromAppKit(screen.frame, primaryHeight: primaryHeight),
                images: images)
            view.labelTheme = labelTheme
            panel.contentView = view
            panel.setFrame(screen.frame, display: false)
            return (panel, view)
        }
    }
}
