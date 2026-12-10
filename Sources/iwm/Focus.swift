import ApplicationServices

/// "AXRole/AXSubrole" of the system-wide focused element, or "?" if unreadable or not trusted.
func focusedElementDescription() -> String {
    guard AXIsProcessTrusted() else { return "?" }
    let system = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(system, 0.1)
    guard let value = copyAttribute(system, "AXFocusedUIElement"),
        CFGetTypeID(value) == AXUIElementGetTypeID()
    else { return "?" }
    let element = unsafeDowncast(value, to: AXUIElement.self)
    AXUIElementSetMessagingTimeout(element, 0.1)
    guard let role = copyAttribute(element, "AXRole") as? String else { return "?" }
    let subrole = copyAttribute(element, "AXSubrole") as? String ?? "-"
    return "\(role)/\(subrole)"
}

private func copyAttribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}
