import CoreGraphics

/// What the scanner needs to know about one element. Fetched in a single round trip.
public struct NodeSnapshot: Sendable {
    public var role: String
    public var subrole: String?
    /// Nil when the element does not report a position.
    public var frame: CGRect?
    public var title: String
    public var isEnabled: Bool

    public init(
        role: String, subrole: String? = nil, frame: CGRect?, title: String = "", isEnabled: Bool = true
    ) {
        self.role = role
        self.subrole = subrole
        self.frame = frame
        self.title = title
        self.isEnabled = isEnabled
    }
}

/// An element in an accessibility tree. `AXElement` is the real one, tests use an in-memory tree.
/// Every call may block on another process.
public protocol AccessibleNode: Sendable {
    func snapshot() -> NodeSnapshot?
    /// Children worth visiting. Tables return only their visible rows.
    func children(role: String) -> [Self]
    func supportsPress() -> Bool
    /// Whether a click at this point reaches this menu item rather than another. Nil if that is unknown.
    func isHit(at point: CGPoint) -> Bool?
}

extension AccessibleNode {
    public func isHit(at point: CGPoint) -> Bool? { nil }
}

/// How the scanner treats each role.
enum RoleRules {
    enum Kind {
        /// Always a target.
        case target
        /// A target only if it supports the press action, which costs another round trip to find out.
        case maybeTarget
        case container
        /// Neither a target nor worth descending into.
        case ignored
    }

    static func kind(of role: String) -> Kind {
        switch role {
        case "AXButton", "AXLink", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton",
            "AXMenuItem",
            "AXMenuBarItem", "AXTextField", "AXTextArea", "AXComboBox", "AXDisclosureTriangle", "AXSlider",
            "AXIncrementor", "AXColorWell", "AXDockItem", "AXDateField", "AXTimeField", "AXRow":
            .target
        case "AXGroup", "AXImage", "AXCell", "AXUnknown", "AXGenericElement", "AXHeading":
            .maybeTarget
        case "AXScrollBar", "AXSplitter", "AXGrowArea", "AXRuler", "AXValueIndicator":
            .ignored
        default:
            .container
        }
    }

    /// Roles whose children are cut off at their own frame.
    static func clipsChildren(_ role: String) -> Bool {
        role == "AXScrollArea" || role == "AXWebArea" || role == "AXWindow"
    }

    static func isScrollable(_ role: String) -> Bool {
        role == "AXScrollArea" || role == "AXWebArea"
    }

    /// Nothing inside these is a separate target. Closed menus hang below menu bar items and are huge.
    static func isLeaf(_ role: String) -> Bool {
        switch role {
        case "AXMenuBarItem", "AXMenuItem", "AXDockItem", "AXCheckBox", "AXRadioButton", "AXPopUpButton",
            "AXMenuButton", "AXSlider", "AXStaticText", "AXTextField", "AXTextArea", "AXDisclosureTriangle":
            true
        default: false
        }
    }
}
