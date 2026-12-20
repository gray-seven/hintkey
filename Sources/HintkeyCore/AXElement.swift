import ApplicationServices

/// A thin wrapper around `AXUIElement`.
///
/// `AXUIElement` is an immutable reference to a process and a token, and the C API may be called from any
/// thread, so sharing it is safe.
public struct AXElement: AccessibleNode, @unchecked Sendable {
    let raw: AXUIElement

    init(_ raw: AXUIElement) { self.raw = raw }

    public static func application(pid: pid_t) -> AXElement {
        AXElement(AXUIElementCreateApplication(pid))
    }

    static let systemWide = AXElement(AXUIElementCreateSystemWide())

    /// The app that gets the keys.
    public static var focusedAppPID: pid_t? { systemWide.element(kAXFocusedApplicationAttribute)?.pid }

    /// The app a click at this point would reach.
    public static func appPID(at point: CGPoint) -> pid_t? { systemWide.element(at: point)?.pid }

    /// Works from any process with the permission, unlike `NSRunningApplication.activate`.
    public func bringToFront() {
        set(kAXFrontmostAttribute, true)
    }

    /// How long any call may block before a hung app is skipped. The system default is six seconds.
    static func setGlobalTimeout(_ seconds: Float) {
        AXUIElementSetMessagingTimeout(systemWide.raw, seconds)
    }

    func setTimeout(_ seconds: Float) {
        AXUIElementSetMessagingTimeout(raw, seconds)
    }

    // MARK: AccessibleNode

    // Never mutated after creation.
    private nonisolated(unsafe) static let snapshotAttributes =
        [
            kAXRoleAttribute, kAXSubroleAttribute, kAXPositionAttribute, kAXSizeAttribute,
            kAXEnabledAttribute,
            kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXPlaceholderValueAttribute,
            kAXHelpAttribute,
        ] as CFArray

    public func snapshot() -> NodeSnapshot? {
        var array: CFArray?
        guard
            AXUIElementCopyMultipleAttributeValues(raw, Self.snapshotAttributes, [], &array) == .success,
            let values = array as? [AnyObject], values.count == 10,
            let role = values[0] as? String
        else { return nil }

        var frame: CGRect?
        if let position = Self.point(values[2]), let size = Self.size(values[3]) {
            frame = CGRect(origin: position, size: size)
        }
        // Text fields: never the content. It may be private, and can be megabytes long.
        let isEditable = role == kAXTextFieldRole || role == kAXTextAreaRole || role == kAXComboBoxRole
        let titleIndices = isEditable ? [5, 6, 8, 9] : [5, 6, 7, 9]
        let title = titleIndices.lazy.compactMap { values[$0] as? String }.first { !$0.isEmpty } ?? ""

        return NodeSnapshot(
            role: role,
            subrole: values[1] as? String,
            frame: frame,
            title: String(title.prefix(200)),
            isEnabled: values[4] as? Bool ?? true
        )
    }

    public func children(role: String) -> [AXElement] {
        switch role {
        case kAXTableRole, kAXOutlineRole:
            // Asking a 10,000-row table for all children takes seconds.
            let rows = elements(kAXVisibleRowsAttribute)
            return rows.isEmpty ? firstChildren() : rows
        case kAXListRole:
            let visible = elements(kAXVisibleChildrenAttribute)
            return visible.isEmpty ? firstChildren() : visible
        default:
            return firstChildren()
        }
    }

    public func supportsPress() -> Bool {
        var names: CFArray?
        guard AXUIElementCopyActionNames(raw, &names) == .success else { return false }
        return (names as? [String])?.contains(kAXPressAction) ?? false
    }

    public func isHit(at point: CGPoint) -> Bool? {
        guard let pid else { return nil }
        var element = AXElement.application(pid: pid).element(at: point)
        // The answer may be something inside the item.
        for _ in 0..<4 {
            guard let current = element else { return nil }
            if current.string(kAXRoleAttribute) == kAXMenuItemRole { return CFEqual(current.raw, raw) }
            element = current.element(kAXParentAttribute)
        }
        return nil
    }

    // MARK: Attributes

    private static let maximumChildren = 1500

    private func firstChildren() -> [AXElement] {
        var values: CFArray?
        let status = AXUIElementCopyAttributeValues(
            raw, kAXChildrenAttribute as CFString, 0, Self.maximumChildren, &values)
        guard status == .success, let values = values as? [AXUIElement] else { return [] }
        return values.map(AXElement.init)
    }

    func elements(_ attribute: String) -> [AXElement] {
        (value(attribute) as? [AXUIElement])?.map(AXElement.init) ?? []
    }

    func element(_ attribute: String) -> AXElement? {
        guard let value = value(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return AXElement(value as! AXUIElement)
    }

    func string(_ attribute: String) -> String? {
        value(attribute) as? String
    }

    func bool(_ attribute: String) -> Bool? {
        value(attribute) as? Bool
    }

    func set(_ attribute: String, _ value: Bool) {
        AXUIElementSetAttributeValue(raw, attribute as CFString, value as CFBoolean)
    }

    var frame: CGRect? {
        guard let position = value(kAXPositionAttribute).flatMap(Self.point),
            let size = value(kAXSizeAttribute).flatMap(Self.size)
        else { return nil }
        return CGRect(origin: position, size: size)
    }

    var pid: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(raw, &pid) == .success ? pid : nil
    }

    func element(at point: CGPoint) -> AXElement? {
        var result: AXUIElement?
        guard AXUIElementCopyElementAtPosition(raw, Float(point.x), Float(point.y), &result) == .success
        else { return nil }
        return result.map(AXElement.init)
    }

    private func value(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(raw, attribute as CFString, &value) == .success ? value : nil
    }

    private static func point(_ value: AnyObject) -> CGPoint? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    private static func size(_ value: AnyObject) -> CGSize? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }
}
