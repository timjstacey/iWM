import ApplicationServices
import IWMCore

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ wid: UnsafeMutablePointer<CGWindowID>) -> AXError

/// A window's AX element. The read side is used on the main actor; the write side runs on the
/// per-pid queues of `FrameWriter`.
enum AXWindow {
    static let timeout: Float = 0.25

    /// The CGWindowID behind the element; nil when AX has none (a dead element, a non-window).
    static func windowID(_ element: AXUIElement) -> WindowID? {
        var wid: CGWindowID = 0
        guard _AXUIElementGetWindow(element, &wid) == .success, wid != 0 else { return nil }
        return WindowID(wid)
    }

    /// The app's `kAXWindows`.
    static func windows(of pid: Int32) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        return copy(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
    }

    /// Every read and write sets the timeout on the element before the call. All callers use the same
    /// 0.25 s: the timeout is a property of the shared element, so a per-call value set on the writer
    /// queue could leak into a main-actor read.
    static func frame(_ element: AXUIElement, timeout: Float = timeout) -> CGRect? {
        guard let position: CGPoint = axValue(element, kAXPositionAttribute, .cgPoint, timeout: timeout),
            let size: CGSize = axValue(element, kAXSizeAttribute, .cgSize, timeout: timeout)
        else { return nil }
        return CGRect(origin: position, size: size)
    }

    /// The frame of the window's close button; nil when it has none (hidden decorations) or it cannot be read.
    static func closeButtonFrame(_ element: AXUIElement) -> CGRect? {
        guard let value = copy(element, kAXCloseButtonAttribute), CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return frame(value as! AXUIElement)
    }

    static func title(_ element: AXUIElement) -> String? {
        copy(element, kAXTitleAttribute) as? String
    }

    /// One read of everything admission and the Registry need. The layer comes from CGWindowList.
    /// Nil when the role, subrole or zoom button cannot be read (a failed read, unlike an absent attribute).
    static func facts(of element: AXUIElement, layer: Int) -> WindowFacts? {
        let role = read(element, kAXRoleAttribute)
        let subrole = read(element, kAXSubroleAttribute)
        let zoom = read(element, kAXZoomButtonAttribute)
        guard let roleText = role.string, !subrole.isFailed, !zoom.isFailed else { return nil }
        return WindowFacts(
            role: roleText, subrole: subrole.string, hasZoomButton: zoom.isPresent, layer: layer,
            isFullScreen: flag(element, "AXFullScreen"), isMinimised: flag(element, kAXMinimizedAttribute),
            title: title(element), frame: frame(element))
    }

    private static func flag(_ element: AXUIElement, _ attribute: String) -> Bool {
        (copy(element, attribute) as? Bool) ?? false
    }

    private enum Read {
        case success(AnyObject)
        /// `.noValue` or `.attributeUnsupported`: the window has no such attribute.
        case absent
        case failed

        var isFailed: Bool {
            guard case .failed = self else { return false }
            return true
        }

        var isPresent: Bool {
            guard case .success = self else { return false }
            return true
        }

        var string: String? {
            guard case .success(let value) = self else { return nil }
            return value as? String
        }
    }

    private static func read(_ element: AXUIElement, _ attribute: String, timeout: Float = timeout) -> Read {
        AXUIElementSetMessagingTimeout(element, timeout)
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, attribute as CFString, &value) {
        case .success: return value.map { .success($0) } ?? .absent
        case .noValue, .attributeUnsupported: return .absent
        default: return .failed
        }
    }

    private static func copy(_ element: AXUIElement, _ attribute: String, timeout: Float = timeout) -> AnyObject? {
        guard case .success(let value) = read(element, attribute, timeout: timeout) else { return nil }
        return value
    }

    private static func axValue<T>(
        _ element: AXUIElement, _ attribute: String, _ type: AXValueType, timeout: Float = timeout
    ) -> T? {
        guard let raw = copy(element, attribute, timeout: timeout), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        let value = unsafeDowncast(raw, to: AXValue.self)
        let storage = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { storage.deallocate() }
        guard AXValueGetValue(value, type, storage) else { return nil }
        return storage.pointee
    }
}

// MARK: Write side

extension AXWindow {
    private static let enhancedUIAttribute = "AXEnhancedUserInterface"

    /// The AX element of the app itself.
    static func application(_ pid: Int32) -> AXUIElement {
        AXUIElementCreateApplication(pid)
    }

    /// The app's focused window; nil when it has none or cannot be read.
    static func focusedWindow(of pid: Int32) -> AXUIElement? {
        guard let value = copy(application(pid), kAXFocusedWindowAttribute),
            CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    static func setPosition(_ element: AXUIElement, _ position: CGPoint, timeout: Float = timeout) -> AXError {
        var point = position
        guard let value = AXValueCreate(.cgPoint, &point) else { return .failure }
        AXUIElementSetMessagingTimeout(element, timeout)
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
    }

    static func setSize(_ element: AXUIElement, _ size: CGSize, timeout: Float = timeout) -> AXError {
        var dimensions = size
        guard let value = AXValueCreate(.cgSize, &dimensions) else { return .failure }
        AXUIElementSetMessagingTimeout(element, timeout)
        return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
    }

    /// Asks the app to come to the front.
    static func setFrontmost(_ app: AXUIElement) -> AXError {
        AXUIElementSetMessagingTimeout(app, timeout)
        return AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    static func raise(_ element: AXUIElement) -> AXError {
        AXUIElementSetMessagingTimeout(element, timeout)
        return AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }

    static func makeMain(_ element: AXUIElement) -> AXError {
        AXUIElementSetMessagingTimeout(element, timeout)
        return AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
    }

    /// The app's enhanced-UI flag; nil when it cannot be read.
    static func enhancedUI(_ app: AXUIElement) -> Bool? {
        copy(app, enhancedUIAttribute) as? Bool
    }

    static func setEnhancedUI(_ app: AXUIElement, _ on: Bool) {
        AXUIElementSetMessagingTimeout(app, timeout)
        _ = AXUIElementSetAttributeValue(app, enhancedUIAttribute as CFString, on ? kCFBooleanTrue : kCFBooleanFalse)
    }
}
