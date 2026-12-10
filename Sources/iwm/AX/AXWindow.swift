import ApplicationServices
import IWMCore

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ wid: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Read side of a window's AX element. Nothing here writes a frame or changes focus.
enum AXWindow {
    private static let timeout: Float = 0.25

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

    static func frame(_ element: AXUIElement) -> CGRect? {
        guard let position: CGPoint = axValue(element, kAXPositionAttribute, .cgPoint),
            let size: CGSize = axValue(element, kAXSizeAttribute, .cgSize)
        else { return nil }
        return CGRect(origin: position, size: size)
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

    private static func read(_ element: AXUIElement, _ attribute: String) -> Read {
        AXUIElementSetMessagingTimeout(element, timeout)
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, attribute as CFString, &value) {
        case .success: return value.map { .success($0) } ?? .absent
        case .noValue, .attributeUnsupported: return .absent
        default: return .failed
        }
    }

    private static func copy(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
        guard case .success(let value) = read(element, attribute) else { return nil }
        return value
    }

    private static func axValue<T>(_ element: AXUIElement, _ attribute: String, _ type: AXValueType) -> T? {
        guard let raw = copy(element, attribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        let value = unsafeDowncast(raw, to: AXValue.self)
        let storage = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { storage.deallocate() }
        guard AXValueGetValue(value, type, storage) else { return nil }
        return storage.pointee
    }
}
