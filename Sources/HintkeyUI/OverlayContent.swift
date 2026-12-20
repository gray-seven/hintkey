import CoreGraphics
import HintkeyCore

/// What the overlay shows. Coordinates are global with a top-left origin, like everything in HintkeyCore.
public enum OverlayContent: Equatable, Sendable {
    public struct Badge: Equatable, Sendable {
        public var text: String
        public var target: CGRect

        public init(text: String, target: CGRect) {
            self.text = text
            self.target = target
        }
    }

    /// Badges that still match `typed` are drawn, the rest disappear. `action` is what a click would do now.
    case hints(badges: [Badge], typed: String, action: ClickAction = .click)
    case search(query: String, matches: [CGRect], selected: Int)
    case scroll(areas: [CGRect], selected: Int)
    case message(String)
}
