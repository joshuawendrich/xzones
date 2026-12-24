import AppKit
import ApplicationServices

/// A window of another app, controlled through the Accessibility (AX) API. This is the macOS
/// counterpart of an HWND plus `SetWindowPos`. Every call is synchronous IPC to the target app.
struct AXWindow {
    let element: AXUIElement
    let pid: pid_t

    /// AX calls block until the target app answers. The default timeout is about 6 seconds, so a
    /// hung app would freeze XZones. Fail fast instead.
    private static let messagingTimeout: Float = 0.25

    /// The window under a screen point (Quartz coordinates), e.g. the title bar that was clicked.
    static func at(_ point: CGPoint) -> AXWindow? {
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, messagingTimeout)

        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hit) == .success,
              var current = hit else { return nil }

        // The hit is usually a child (a button, the title, a web view). Walk up to its window.
        for _ in 0..<32 {
            if current.string(kAXRoleAttribute) == kAXWindowRole {
                return AXWindow(current)
            }
            if let window = current.element(kAXWindowAttribute) {
                return AXWindow(window)
            }
            guard let parent = current.element(kAXParentAttribute) else { return nil }
            current = parent
        }
        return nil
    }

    private init?(_ element: AXUIElement) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return nil }
        AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
        self.element = element
        self.pid = pid
    }

    var position: CGPoint? { element.point(kAXPositionAttribute) }
    var size: CGSize? { element.size(kAXSizeAttribute) }

    /// Full-screen windows live in their own Space and can't be moved into a zone.
    var canBeSnapped: Bool {
        var settable = DarwinBoolean(false)
        let positionSettable = AXUIElementIsAttributeSettable(element, kAXPositionAttribute as CFString, &settable) == .success && settable.boolValue
        let isFullScreen = element.bool("AXFullScreen") ?? false
        return positionSettable && !isFullScreen
    }

    /// Moves and resizes the window. `frame` uses Quartz coordinates.
    func setFrame(_ frame: CGRect) {
        // Some apps (Chromium, Electron, Office) animate or misplace AX-driven frame changes while
        // "enhanced user interface" is on. Turning it off for the duration is a well-known fix
        // used by window managers such as Rectangle.
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
        let enhancedUI = "AXEnhancedUserInterface"
        let wasEnhanced = app.bool(enhancedUI) == true
        if wasEnhanced { app.set(enhancedUI, kCFBooleanFalse) }
        defer { if wasEnhanced { app.set(enhancedUI, kCFBooleanTrue) } }

        // Size, position, size: macOS clamps a window to the screen it is on. Resizing first keeps
        // a large window from being clamped when it moves, and resizing again fixes a size that
        // was clamped at the old position.
        setSize(frame.size)
        setPosition(frame.origin)
        setSize(frame.size)
    }

    private func setPosition(_ point: CGPoint) {
        var point = point
        if let value = AXValueCreate(.cgPoint, &point) {
            element.set(kAXPositionAttribute, value)
        }
    }

    private func setSize(_ size: CGSize) {
        var size = size
        if let value = AXValueCreate(.cgSize, &size) {
            element.set(kAXSizeAttribute, value)
        }
    }
}

// MARK: - Typed attribute access

private extension AXUIElement {
    func value(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    func string(_ attribute: String) -> String? {
        value(attribute) as? String
    }

    func bool(_ attribute: String) -> Bool? {
        value(attribute) as? Bool
    }

    /// CF types can't be checked with `as?`, so compare the CF type ID before casting.
    func element(_ attribute: String) -> AXUIElement? {
        guard let value = value(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    func point(_ attribute: String) -> CGPoint? {
        guard let value = axValue(attribute) else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value, .cgPoint, &point) ? point : nil
    }

    func size(_ attribute: String) -> CGSize? {
        guard let value = axValue(attribute) else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value, .cgSize, &size) ? size : nil
    }

    private func axValue(_ attribute: String) -> AXValue? {
        guard let value = value(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return (value as! AXValue)
    }

    @discardableResult
    func set(_ attribute: String, _ value: CFTypeRef) -> AXError {
        AXUIElementSetAttributeValue(self, attribute as CFString, value)
    }
}
