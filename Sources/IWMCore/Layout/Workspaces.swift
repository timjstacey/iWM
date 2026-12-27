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

/// A tile per Space, each display's viewport, and the active Space per display.
public struct Workspaces: Equatable, Sendable {
    private var viewports: [String: Viewport] = [:]
    private var tiles: [SpaceKey: Tile] = [:]
    private var active: [String: UInt64] = [:]
    private var pending: [SpaceKey: [PendingWindow]] = [:]
    /// Minimum widths by window, kept when a window leaves its tile.
    public private(set) var minimumWidths: [WindowID: CGFloat] = [:]
    /// Minimum heights by window, kept when a window leaves its tile.
    public private(set) var minimumHeights: [WindowID: CGFloat] = [:]
    /// The layout of a tile created from now on.
    public var defaultLayout: LayoutKind = .masterStack
    /// The most stack windows a master-stack tile holds before it becomes master-deck; 0 is no limit.
    public var stackLimit = 0

    /// A window queued for a Space whose display has no viewport yet.
    private struct PendingWindow: Equatable, Sendable {
        var window: WindowID
        var isAppend: Bool
    }

    public init() {}

    /// Stores the viewport and applies the windows queued for that display.
    public mutating func setViewport(_ viewport: Viewport, for display: String) {
        viewports[display] = viewport
        applyPending(on: display)
    }

    /// Records the window's minimum width; the layout of its tile uses it.
    public mutating func setMinimumWidth(_ width: CGFloat, for window: WindowID) {
        minimumWidths[window] = width
    }

    /// Records the window's minimum height; the layout of its tile uses it.
    public mutating func setMinimumHeight(_ height: CGFloat, for window: WindowID) {
        minimumHeights[window] = height
    }

    /// Windows queued per Space while its display has no viewport, in the order they will apply.
    public var pendingWindows: [SpaceKey: [WindowID]] {
        pending.mapValues { $0.map(\.window) }
    }

    /// Creates the Space's tile on first sight; other tiles are untouched.
    public mutating func setActiveSpace(_ space: UInt64, on display: String) {
        active[display] = space
        let key = SpaceKey(display: display, space: space)
        if tiles[key] == nil { tiles[key] = Tile(layout: defaultLayout) }
    }

    public func activeSpace(on display: String) -> UInt64? { active[display] }

    public func tile(_ key: SpaceKey) -> Tile? { tiles[key] }

    /// Every tile with its Space, active or not.
    public var allTiles: [(key: SpaceKey, tile: Tile)] {
        tiles.map { (key: $0.key, tile: $0.value) }
    }

    public func viewport(for display: String) -> Viewport? { viewports[display] }

    /// The widest frame the layout can give any window on the display; nil without a viewport.
    public func widestSlot(on display: String) -> CGFloat? {
        viewports[display].map { Solver.widestSlot(in: $0, orientation: $0.orientation) }
    }

    public func space(of window: WindowID) -> SpaceKey? {
        tiles.first { $0.value.contains(window) }?.key
    }

    /// Inserts into the Space's tile (created on first sight). False if the display has no
    /// viewport (the window is queued for it) or the window is already in any tile.
    @discardableResult
    public mutating func insert(_ window: WindowID, into key: SpaceKey) -> Bool {
        guard space(of: window) == nil else { return false }
        guard viewports[key.display] != nil else { return enqueue(window, isAppend: false, into: key) }
        dequeue(window)
        tiles[key, default: Tile(layout: defaultLayout)].insert(window)
        return true
    }

    /// As `insert`, but leaving the tile's focus alone.
    @discardableResult
    public mutating func append(_ window: WindowID, into key: SpaceKey) -> Bool {
        guard space(of: window) == nil else { return false }
        guard viewports[key.display] != nil else { return enqueue(window, isAppend: true, into: key) }
        dequeue(window)
        tiles[key, default: Tile(layout: defaultLayout)].append(window)
        return true
    }

    /// Orders every tile's deck depth by `frontToBack`; windows of other tiles in the list are ignored.
    public mutating func orderRecency(frontToBack: [WindowID]) {
        for key in tiles.keys { orderRecency(of: key, frontToBack: frontToBack) }
    }

    /// As `orderRecency(frontToBack:)`, for one Space's tile alone. Nothing without that tile.
    public mutating func orderRecency(of key: SpaceKey, frontToBack: [WindowID]) {
        tiles[key]?.orderRecency(frontToBack: frontToBack)
    }

    /// Removes the window from whichever tile holds it and returns that Space.
    @discardableResult
    public mutating func remove(_ window: WindowID) -> SpaceKey? {
        dequeue(window)
        guard let key = space(of: window) else { return nil }
        tiles[key]?.remove(window)
        return key
    }

    /// Removes a window that was closed or minimised. If it was the focused window of a deck or
    /// master-deck tile on its display's active Space, returns the window now in front, which the
    /// caller raises and focuses (macOS may have focused something else). Nil when no focus call is due.
    @discardableResult
    public mutating func removeClosed(_ window: WindowID) -> WindowID? {
        let key = space(of: window)
        let isActiveDeckFront = key.map { key in
            tiles[key]?.layout != .masterStack && tiles[key]?.focused == window && active[key.display] == key.space
        } ?? false
        remove(window)
        guard isActiveDeckFront, let key else { return nil }
        return tiles[key]?.focused
    }

    /// `new` takes `old`'s place in whichever tile holds `old` and the Space is returned. Nil (no
    /// change) if `old` is in no tile or `new` is in any tile. `old`'s minimum width and height carry
    /// over unless `new` has its own, which wins.
    @discardableResult
    public mutating func replace(_ old: WindowID, with new: WindowID) -> SpaceKey? {
        guard let key = space(of: old), space(of: new) == nil, tiles[key]?.replace(old, with: new) == true
        else { return nil }
        if minimumWidths[new] == nil { minimumWidths[new] = minimumWidths[old] }
        if minimumHeights[new] == nil { minimumHeights[new] = minimumHeights[old] }
        return key
    }

    /// Focuses the window in its tile, active Space or not. False if it is in no tile.
    @discardableResult
    public mutating func focus(_ window: WindowID) -> Bool {
        guard let key = space(of: window) else { return false }
        return tiles[key]?.focus(window) ?? false
    }

    /// Moves focus in the display's active tile.
    public mutating func focus(_ direction: Direction, on display: String) {
        guard let (key, viewport) = activeKey(on: display) else { return }
        tiles[key]?.focus(direction, viewport.orientation)
    }

    /// Focuses the next window of the display's active tile (the ring, or a step of the deck walk).
    public mutating func focusNext(on display: String) {
        guard let (key, _) = activeKey(on: display) else { return }
        tiles[key]?.focusNext()
    }

    /// As `focusNext`, the other way round.
    public mutating func focusPrevious(on display: String) {
        guard let (key, _) = activeKey(on: display) else { return }
        tiles[key]?.focusPrevious()
    }

    /// Ends the deck walk of every tile: the modifiers were released.
    public mutating func endCycles() {
        for key in tiles.keys { tiles[key]?.endCycle() }
    }

    /// Moves the display's active tile's focused window. Returns the window to raise when the move
    /// swapped a deck window into the master (`raiseAfterSwap`), else nil.
    @discardableResult
    public mutating func move(_ direction: Direction, on display: String) -> WindowID? {
        guard let (key, viewport) = activeKey(on: display) else { return nil }
        let oldMaster = tiles[key]?.master
        tiles[key]?.move(direction, viewport.orientation)
        guard tiles[key]?.master != oldMaster else { return nil }
        return raiseAfterSwap(on: display)
    }

    /// After a swap that brought a deck window to the master of the display's active master-deck
    /// tile, the old master: it is now the deck front, and has to be raised to show as that. Nil in
    /// any other layout, or unless the master is focused.
    public func raiseAfterSwap(on display: String) -> WindowID? {
        guard let (key, _) = activeKey(on: display), let tile = tiles[key], tile.layout == .masterDeck,
              tile.focused == tile.master else { return nil }
        return tile.deckFront
    }

    /// Rotates the display's active tile's windows one place on round the master and stack.
    public mutating func moveNext(on display: String) {
        guard let (key, _) = activeKey(on: display) else { return }
        tiles[key]?.moveNext()
    }

    /// As `moveNext`, the other way round.
    public mutating func movePrevious(on display: String) {
        guard let (key, _) = activeKey(on: display) else { return }
        tiles[key]?.movePrevious()
    }

    /// Moves an edge of the display's active tile's focused window by 5% of the viewport. A step
    /// that moves no frame is taken again, up to `maxHiddenSteps` times, so weights or a ratio left
    /// past a minimum learned later are walked back at once; if no frame moves at all (a limit, a
    /// minimum), the tile is restored, so nothing builds up.
    public mutating func resize(_ direction: Direction, on display: String) {
        guard let (key, viewport) = activeKey(on: display), let tile = tiles[key], tile.layout != .deck
        else { return }
        guard let before = layout(on: display) else { return }
        for _ in 0..<Self.maxHiddenSteps {
            guard let current = tiles[key], let steps = Self.steps(for: current, in: viewport) else { break }
            tiles[key]?.resize(direction, viewport.orientation, ratioStep: steps.ratio, weightStep: steps.weight)
            guard tiles[key] != current else { break }
            guard let after = layout(on: display), Self.sameFrames(before, after) else { return }
        }
        tiles[key] = tile
    }

    /// The most steps one resize press takes looking for a visible change (a ratio or weight runs
    /// 0.1–0.9 in 5% steps, so 20 covers the whole range).
    private static let maxHiddenSteps = 20

    private static func sameFrames(_ a: Layout, _ b: Layout, tolerance: CGFloat = 0.5) -> Bool {
        guard a.frames.keys == b.frames.keys else { return false }
        return a.frames.allSatisfy { window, frame in
            guard let other = b.frames[window] else { return false }
            return [frame.minX - other.minX, frame.minY - other.minY, frame.width - other.width, frame.height - other.height]
                .allSatisfy { abs($0) <= tolerance }
        }
    }

    /// Applies a user drag of `window` from its last read-back frame `old` to `new`. A title-bar
    /// drag onto another display moves the window to that display's active tile; a title-bar drag
    /// on the same display swaps it with `onto`, the window under the cursor, if that is another
    /// window of the same tile, which is not a full deck and has no full-screen window (master-deck:
    /// only across the split, the master swapping with the deck front); a drag of shared edges sets the tile's ratio
    /// or weights (held to the learned minimums); anything else, or a drag
    /// that changes nothing visible, is a snap back with the tile untouched.
    public mutating func drop(
        _ window: WindowID, from old: CGRect, to new: CGRect, onto: WindowID? = nil
    ) -> DropResult {
        guard let key = space(of: window), let (active, viewport) = activeKey(on: key.display), active == key,
              let tile = tiles[key] else { return .unchanged }
        switch EdgeDrag.classify(old: old, new: new) {
        case .none: return .unchanged
        case .move: return dropMove(window, to: new, from: key, onto: onto)
        case .resize(let edges):
            guard !isMove(edges, to: new, from: key) else { return dropMove(window, to: new, from: key, onto: onto) }
            return dropResize(window, edges, to: new, in: key, tile, viewport)
        }
    }

    /// A resize that is really a move: both opposite edges changed, or the frame is mostly on
    /// another display.
    private func isMove(_ edges: Edges, to new: CGRect, from key: SpaceKey) -> Bool {
        if edges.isSuperset(of: [.left, .right]) || edges.isSuperset(of: [.top, .bottom]) { return true }
        guard let target = dropTarget(for: new) else { return false }
        return target != key.display
    }

    /// The display whose viewport frame overlaps `frame` the most; nil if it overlaps none.
    public func dropTarget(for frame: CGRect) -> String? {
        let overlaps = displays.compactMap { display -> (display: String, area: CGFloat)? in
            guard let viewport = viewports[display] else { return nil }
            let overlap = frame.intersection(viewport.frame)
            guard !overlap.isNull, overlap.width * overlap.height > 0 else { return nil }
            return (display, overlap.width * overlap.height)
        }
        return overlaps.reduce(nil as (display: String, area: CGFloat)?) { best, next in
            guard let best, best.area >= next.area else { return next }
            return best
        }?.display
    }

    /// Takes the window out of its tile and inserts it into the display's active tile (bottom of
    /// the stack, focused) and returns that Space. Nil, nothing changed, if the window is in no
    /// tile or already on the display, or the display has no viewport or active Space.
    @discardableResult
    public mutating func moveToDisplay(_ window: WindowID, to display: String) -> SpaceKey? {
        guard let from = space(of: window), from.display != display, let (target, _) = activeKey(on: display)
        else { return nil }
        remove(window)
        insert(window, into: target)
        return target
    }

    /// The windows in any tile whose learned minimum width is over the widest slot of their
    /// display, sorted.
    public var tooWide: [WindowID] {
        tiles.flatMap { key, tile -> [WindowID] in
            guard let widest = widestSlot(on: key.display) else { return [] }
            return tile.windows.filter { (minimumWidths[$0] ?? 0) > widest }
        }.sorted()
    }

    private mutating func dropMove(
        _ window: WindowID, to new: CGRect, from key: SpaceKey, onto: WindowID?
    ) -> DropResult {
        guard let target = dropTarget(for: new), target != key.display else { return dropSwap(window, onto: onto, in: key) }
        guard let moved = moveToDisplay(window, to: target) else { return .snapBack }
        return .moved(moved)
    }

    /// Swaps the window with `onto` in a tile that is not a full deck and has no full-screen window;
    /// else a snap back.
    private mutating func dropSwap(_ window: WindowID, onto: WindowID?, in key: SpaceKey) -> DropResult {
        guard let onto, let tile = tiles[key], tile.fullScreen == nil else { return .snapBack }
        let target = Self.swapTarget(of: window, onto: onto, in: tile)
        guard tiles[key]?.swap(window, with: target) == true else { return .snapBack }
        return .swapped(target)
    }

    /// A master dropped on any window of the master-deck layout's deck swaps with the deck front,
    /// whichever of them is under the cursor.
    private static func swapTarget(of window: WindowID, onto: WindowID, in tile: Tile) -> WindowID {
        guard tile.layout == .masterDeck, window == tile.master, tile.stack.contains(onto) else { return onto }
        return tile.deckFront ?? onto
    }

    private mutating func dropResize(
        _ window: WindowID, _ edges: Edges, to new: CGRect, in key: SpaceKey, _ tile: Tile, _ viewport: Viewport
    ) -> DropResult {
        guard tile.layout != .deck else { return .snapBack }
        guard let before = layout(on: key.display) else { return .unchanged }
        guard let resized = resizedTile(window, edges, to: new, tile, viewport, before: before) else { return .snapBack }
        tiles[key] = resized
        guard let after = layout(on: key.display), !Self.sameFrames(before, after) else {
            tiles[key] = tile
            return .snapBack
        }
        return .resized
    }

    /// The tile after the edge drag of `window` to `new`, held to the learned minimums; nil if no
    /// shared edge moved. `before` is the tile's solved layout before the drag.
    private func resizedTile(
        _ window: WindowID, _ edges: Edges, to new: CGRect, _ tile: Tile, _ viewport: Viewport, before: Layout
    ) -> Tile? {
        EdgeResize(tile: tile, viewport: viewport, frames: before.frames, minimumWidths: minimumWidths,
                   minimumHeights: minimumHeights).resized(window, edges: edges, to: new)
    }

    /// The display's layout as `drop` would leave it for the same drag of `window` from `old` to
    /// `new`, with the tiles untouched. Nil for anything but an edge drag of a master/stack or
    /// master-deck tile on its display's active Space, and when the layout would not change.
    public func previewDrop(_ window: WindowID, from old: CGRect, to new: CGRect) -> Layout? {
        guard let key = space(of: window), let (active, viewport) = activeKey(on: key.display), active == key,
              let tile = tiles[key], tile.layout != .deck,
              case .resize(let edges) = EdgeDrag.classify(old: old, new: new), !isMove(edges, to: new, from: key),
              let before = layout(on: key.display),
              let resized = resizedTile(window, edges, to: new, tile, viewport, before: before)
        else { return nil }
        let after = Solver.solve(resized, in: viewport, orientation: viewport.orientation, minimumWidths: minimumWidths,
                                 minimumHeights: minimumHeights)
        return Self.sameFrames(before, after) ? nil : after
    }

    /// The windows of the active tile of every display with a viewport.
    public var activeWindows: Set<WindowID> {
        Set(displays.compactMap { activeKey(on: $0) }.flatMap { tiles[$0.0]?.windows ?? [] })
    }

    /// Sets or clears full screen for the display's active tile's focused window.
    public mutating func toggleFullScreen(on display: String) {
        guard let (key, _) = activeKey(on: display) else { return }
        tiles[key]?.toggleFullScreen()
    }

    /// Moves the display's active tile on to the next layout. Into master-deck or the deck, that
    /// tile's depth order is first set from `frontToBack`; into master/stack, the order is ignored.
    public mutating func cycleLayout(on display: String, frontToBack: [WindowID] = []) {
        guard let (key, _) = activeKey(on: display) else { return }
        tiles[key]?.cycleLayout()
        guard tiles[key]?.layout != .masterStack, !frontToBack.isEmpty else { return }
        tiles[key]?.orderRecency(frontToBack: frontToBack)
    }

    /// Applies `stackLimit` to every tile, active or not, and returns the Spaces whose layout
    /// changed, sorted by display then Space.
    @discardableResult
    public mutating func applyStackLimit() -> [SpaceKey] {
        tiles.keys.sorted { ($0.display, $0.space) < ($1.display, $1.space) }
            .filter { tiles[$0]?.applyStackLimit(stackLimit) == true }
    }

    /// Drops the Space's tile and returns its windows (master, then stack), for re-insertion.
    @discardableResult
    public mutating func removeSpace(_ key: SpaceKey) -> [WindowID] {
        let windows = tiles.removeValue(forKey: key)?.windows ?? []
        pending[key] = nil
        if active[key.display] == key.space { active[key.display] = nil }
        return windows
    }

    /// Drops the display's viewport, active Space and tiles; returns their windows (tiles in
    /// ascending Space order, each master then stack). Empty for an unknown display.
    @discardableResult
    public mutating func removeDisplay(_ display: String) -> [WindowID] {
        let keys = tiles.keys.filter { $0.display == display }.sorted { $0.space < $1.space }
        var windows = keys.flatMap { tiles.removeValue(forKey: $0)?.windows ?? [] }
        let queued = pending.keys.filter { $0.display == display }.sorted { $0.space < $1.space }
        windows += queued.flatMap { pending.removeValue(forKey: $0)?.map(\.window) ?? [] }
        viewports[display] = nil
        active[display] = nil
        return windows
    }

    /// The displays that have a viewport, sorted.
    public var displays: [String] { viewports.keys.sorted() }

    public func layout(on display: String) -> Layout? {
        guard let space = active[display] else { return nil }
        return layout(of: SpaceKey(display: display, space: space))
    }

    /// The layout of any tile, active or not. Nil without a tile or a viewport for its display.
    public func layout(of key: SpaceKey) -> Layout? {
        guard let tile = tiles[key], let viewport = viewports[key.display] else { return nil }
        return Solver.solve(tile, in: viewport, orientation: viewport.orientation, minimumWidths: minimumWidths,
                            minimumHeights: minimumHeights)
    }

    /// The layout of every tile whose display has a viewport.
    public var allLayouts: [SpaceKey: Layout] {
        Dictionary(uniqueKeysWithValues: tiles.keys.compactMap { key in layout(of: key).map { (key, $0) } })
    }

    /// 5% of the viewport as a ratio step and a weight step for `tile`. Nil if the gaps leave
    /// no room.
    private static func steps(for tile: Tile, in viewport: Viewport) -> (ratio: Double, weight: Double)? {
        let frame = viewport.frame, g = viewport.gap
        let k = CGFloat(tile.stack.count)
        guard k > 0 else { return nil }
        if tile.layout == .masterDeck { return splitStep(for: tile, in: viewport) }
        switch viewport.orientation {
        case .landscape:
            let width = frame.width - 3 * g, height = frame.height - (k + 1) * g
            guard width > 0, height > 0 else { return nil }
            return (Double(0.05 * frame.width / width), Double(0.05 * frame.height / height))
        case .portrait:
            let height = frame.height - (k + 2) * g
            guard height > 0 else { return nil }
            let stackShare = CGFloat(1 - tile.ratio) * height
            return (Double(0.05 * frame.height / height), Double(0.05 * frame.height / stackShare))
        }
    }

    /// The ratio step for a master-deck tile, which has no weights. Nil if the gaps leave no room.
    private static func splitStep(for tile: Tile, in viewport: Viewport) -> (ratio: Double, weight: Double)? {
        let length = viewport.orientation == .landscape ? viewport.frame.width : viewport.frame.height
        let usable = MasterDeckSplit(tile, viewport, viewport.orientation, minimumWidths: [:], minimumHeights: [:]).usable
        guard usable > 0 else { return nil }
        return (Double(0.05 * length / usable), 0)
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
