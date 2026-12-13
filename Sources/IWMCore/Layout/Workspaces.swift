/// A Space on a display.
public struct SpaceKey: Hashable, Sendable {
    /// Display UUID.
    public var display: String
    public var space: UInt64

    public init(display: String, space: UInt64) {
        self.display = display
        self.space = space
    }
}

/// A strip per Space, each display's viewport, and the active Space per display.
public struct Workspaces: Equatable, Sendable {
    private var viewports: [String: Viewport] = [:]
    private var strips: [SpaceKey: Strip] = [:]
    private var active: [String: UInt64] = [:]

    public init() {}

    /// Stores the viewport and refits that display's strips.
    public mutating func setViewport(_ viewport: Viewport, for display: String) {
        viewports[display] = viewport
        for key in strips.keys where key.display == display {
            strips[key]?.fit(in: viewport)
        }
    }

    /// Creates the Space's strip on first sight; other strips are untouched.
    public mutating func setActiveSpace(_ space: UInt64, on display: String) {
        active[display] = space
        let key = SpaceKey(display: display, space: space)
        if strips[key] == nil { strips[key] = Strip() }
    }

    public func activeSpace(on display: String) -> UInt64? { active[display] }

    public func strip(_ key: SpaceKey) -> Strip? { strips[key] }

    /// Every strip with its Space, active or not.
    public var allStrips: [(key: SpaceKey, strip: Strip)] {
        strips.map { (key: $0.key, strip: $0.value) }
    }

    public func viewport(for display: String) -> Viewport? { viewports[display] }

    public func space(of window: WindowID) -> SpaceKey? {
        strips.first { $0.value.contains(window) }?.key
    }

    /// Inserts into the Space's strip (created on first sight). False if the display has no
    /// viewport or the window is already in any strip.
    @discardableResult
    public mutating func insert(_ window: WindowID, into key: SpaceKey) -> Bool {
        guard let viewport = viewports[key.display], space(of: window) == nil else { return false }
        var strip = strips[key] ?? Strip()
        strip.insert(window, in: viewport)
        strips[key] = strip
        return true
    }

    /// Removes the window from whichever strip holds it and returns that Space.
    @discardableResult
    public mutating func remove(_ window: WindowID) -> SpaceKey? {
        guard let key = space(of: window), let viewport = viewports[key.display] else { return nil }
        strips[key]?.remove(window, in: viewport)
        return key
    }

    /// `new` takes `old`'s place in whichever strip holds `old` and the Space is returned. Nil (no
    /// change) if `old` is in no strip or `new` is in any strip.
    @discardableResult
    public mutating func replace(_ old: WindowID, with new: WindowID) -> SpaceKey? {
        guard let key = space(of: old), space(of: new) == nil, let viewport = viewports[key.display],
            strips[key]?.replace(old, with: new, in: viewport) == true
        else { return nil }
        return key
    }

    /// Focuses the window in its strip, active Space or not. False if it is in no strip.
    @discardableResult
    public mutating func focus(_ window: WindowID) -> Bool {
        guard let key = space(of: window), let viewport = viewports[key.display] else { return false }
        return strips[key]?.focus(window, in: viewport) ?? false
    }

    public mutating func focusLeft(on display: String) {
        guard let (key, viewport) = activeKey(on: display) else { return }
        strips[key]?.focusLeft(in: viewport)
    }

    public mutating func focusRight(on display: String) {
        guard let (key, viewport) = activeKey(on: display) else { return }
        strips[key]?.focusRight(in: viewport)
    }

    /// Drops the Space's strip and returns its windows in strip order, for re-insertion.
    @discardableResult
    public mutating func removeSpace(_ key: SpaceKey) -> [WindowID] {
        let windows = strips.removeValue(forKey: key)?.windows ?? []
        if active[key.display] == key.space { active[key.display] = nil }
        return windows
    }

    public func layout(on display: String) -> Layout? {
        guard let (key, viewport) = activeKey(on: display), let strip = strips[key] else { return nil }
        return Solver.solve(strip, in: viewport)
    }

    private func activeKey(on display: String) -> (SpaceKey, Viewport)? {
        guard let space = active[display], let viewport = viewports[display] else { return nil }
        return (SpaceKey(display: display, space: space), viewport)
    }
}
