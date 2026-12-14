/// Resize mode: on for one window, off otherwise. Every change reports whether the mode changed.
public struct ResizeMode: Equatable, Sendable {
    /// The window the mode resizes; nil while off.
    public private(set) var window: WindowID?

    public init() {}

    public var isOn: Bool { window != nil }

    /// Off turns on for `focused` (stays off for nil); on turns off.
    @discardableResult
    public mutating func toggle(focused: WindowID?) -> Bool {
        if isOn { return exit() }
        guard let focused else { return false }
        window = focused
        return true
    }

    @discardableResult
    public mutating func exit() -> Bool {
        guard isOn else { return false }
        window = nil
        return true
    }

    /// Turns off unless the new focus is the mode's window.
    @discardableResult
    public mutating func focusChanged(to focused: WindowID?) -> Bool {
        guard isOn, focused != window else { return false }
        return exit()
    }

    /// Turns off if `left` is the mode's window.
    @discardableResult
    public mutating func windowLeft(_ left: WindowID) -> Bool {
        guard left == window else { return false }
        return exit()
    }
}
