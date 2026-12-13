import CoreGraphics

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
    private var pending: [SpaceKey: [PendingWindow]] = [:]
    /// Minimum widths by window, kept when a window leaves its strip.
    public private(set) var minimumWidths: [WindowID: CGFloat] = [:]

    /// A window queued for a Space whose display has no viewport yet.
    private struct PendingWindow: Equatable, Sendable {
        var window: WindowID
        var isAppend: Bool
    }

    public init() {}

    /// Stores the viewport, refits that display's strips and applies the windows queued for it.
    public mutating func setViewport(_ viewport: Viewport, for display: String) {
        viewports[display] = viewport
        for key in strips.keys where key.display == display {
            strips[key]?.fit(in: viewport)
        }
        applyPending(on: display)
    }

    /// Records the window's minimum width and applies it if the window is in a strip with a viewport.
    public mutating func setMinimumWidth(_ width: CGFloat, for window: WindowID) {
        minimumWidths[window] = width
        guard let key = space(of: window), let viewport = viewports[key.display] else { return }
        strips[key]?.setMinimumWidth(width, for: window, in: viewport)
    }

    /// Windows queued per Space while its display has no viewport, in the order they will apply.
    public var pendingWindows: [SpaceKey: [WindowID]] {
        pending.mapValues { $0.map(\.window) }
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
    /// viewport (the window is queued for it) or the window is already in any strip.
    @discardableResult
    public mutating func insert(_ window: WindowID, into key: SpaceKey) -> Bool {
        guard space(of: window) == nil else { return false }
        guard let viewport = viewports[key.display] else { return enqueue(window, isAppend: false, into: key) }
        dequeue(window)
        var strip = strips[key] ?? Strip()
        strip.insert(window, in: viewport, minimumWidth: minimumWidths[window] ?? 0)
        strips[key] = strip
        return true
    }

    /// As `insert`, but at the right end of the strip, leaving its focus alone.
    @discardableResult
    public mutating func append(_ window: WindowID, into key: SpaceKey) -> Bool {
        guard space(of: window) == nil else { return false }
        guard let viewport = viewports[key.display] else { return enqueue(window, isAppend: true, into: key) }
        dequeue(window)
        var strip = strips[key] ?? Strip()
        strip.append(window, in: viewport, minimumWidth: minimumWidths[window] ?? 0)
        strips[key] = strip
        return true
    }

    /// Removes the window from whichever strip holds it and returns that Space.
    @discardableResult
    public mutating func remove(_ window: WindowID) -> SpaceKey? {
        dequeue(window)
        guard let key = space(of: window), let viewport = viewports[key.display] else { return nil }
        strips[key]?.remove(window, in: viewport)
        return key
    }

    /// `new` takes `old`'s place in whichever strip holds `old` and the Space is returned. Nil (no
    /// change) if `old` is in no strip or `new` is in any strip. `old`'s minimum width carries over
    /// unless `new` has its own, which wins.
    @discardableResult
    public mutating func replace(_ old: WindowID, with new: WindowID) -> SpaceKey? {
        guard let key = space(of: old), space(of: new) == nil, let viewport = viewports[key.display],
            strips[key]?.replace(old, with: new, in: viewport) == true
        else { return nil }
        if minimumWidths[new] == nil { minimumWidths[new] = minimumWidths[old] }
        if let width = minimumWidths[new] { strips[key]?.setMinimumWidth(width, for: new, in: viewport) }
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

    /// Maximises or restores the display's active strip's focused column.
    public mutating func toggleMaximize(on display: String) {
        guard let (key, viewport) = activeKey(on: display) else { return }
        strips[key]?.toggleMaximize(in: viewport)
    }

    /// Moves the display's active strip's focused column left.
    public mutating func moveLeft(on display: String) {
        guard let (key, viewport) = activeKey(on: display) else { return }
        strips[key]?.moveLeft(in: viewport)
    }

    /// Moves the display's active strip's focused column right.
    public mutating func moveRight(on display: String) {
        guard let (key, viewport) = activeKey(on: display) else { return }
        strips[key]?.moveRight(in: viewport)
    }

    /// Drops the Space's strip and returns its windows in strip order, for re-insertion.
    @discardableResult
    public mutating func removeSpace(_ key: SpaceKey) -> [WindowID] {
        let windows = strips.removeValue(forKey: key)?.windows ?? []
        pending[key] = nil
        if active[key.display] == key.space { active[key.display] = nil }
        return windows
    }

    /// Drops the display's viewport, active Space and strips; returns their windows (strips in
    /// ascending Space order, then strip order). Empty for an unknown display.
    @discardableResult
    public mutating func removeDisplay(_ display: String) -> [WindowID] {
        let keys = strips.keys.filter { $0.display == display }.sorted { $0.space < $1.space }
        var windows = keys.flatMap { strips.removeValue(forKey: $0)?.windows ?? [] }
        let queued = pending.keys.filter { $0.display == display }.sorted { $0.space < $1.space }
        windows += queued.flatMap { pending.removeValue(forKey: $0)?.map(\.window) ?? [] }
        viewports[display] = nil
        active[display] = nil
        return windows
    }

    /// The displays that have a viewport, sorted.
    public var displays: [String] { viewports.keys.sorted() }

    public func layout(on display: String) -> Layout? {
        guard let (key, viewport) = activeKey(on: display), let strip = strips[key] else { return nil }
        return Solver.solve(strip, in: viewport)
    }

    /// Queues the window for a Space without a viewport, moving it if it was queued elsewhere. Always false.
    private mutating func enqueue(_ window: WindowID, isAppend: Bool, into key: SpaceKey) -> Bool {
        dequeue(window)
        pending[key, default: []].append(PendingWindow(window: window, isAppend: isAppend))
        return false
    }

    private mutating func dequeue(_ window: WindowID) {
        for key in pending.keys {
            pending[key]?.removeAll { $0.window == window }
            if pending[key]?.isEmpty == true { pending[key] = nil }
        }
    }

    private mutating func applyPending(on display: String) {
        let keys = pending.keys.filter { $0.display == display }
        for key in keys {
            let queued = pending.removeValue(forKey: key) ?? []
            for item in queued {
                if item.isAppend { append(item.window, into: key) } else { insert(item.window, into: key) }
            }
        }
    }

    private func activeKey(on display: String) -> (SpaceKey, Viewport)? {
        guard let space = active[display], let viewport = viewports[display] else { return nil }
        return (SpaceKey(display: display, space: space), viewport)
    }
}
