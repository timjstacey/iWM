import CoreGraphics

/// A window's CGWindowID.
public struct WindowID: Hashable, Comparable, ExpressibleByIntegerLiteral, Sendable {
    public let raw: UInt32

    public init(_ raw: UInt32) { self.raw = raw }
    public init(integerLiteral value: UInt32) { self.raw = value }

    public static func < (lhs: WindowID, rhs: WindowID) -> Bool { lhs.raw < rhs.raw }
}

/// How a tile is arranged: master left of the stack or deck, or master row above it.
public enum Orientation: Equatable, Sendable {
    case landscape, portrait
}

/// How a tile is arranged: a master and a stack, a master and the others layered in a deck, or every
/// window layered on top of the others.
public enum LayoutKind: Equatable, Sendable {
    case masterStack, masterDeck, deck
}

/// A direction in key order (h, j, k, l).
public enum Direction: String, CaseIterable, Hashable, Sendable {
    case left, down, up, right
}

/// The area a tile fills: a display's visible frame (global top-left coordinates) and the gap.
public struct Viewport: Equatable, Sendable {
    public var frame: CGRect
    public var gap: CGFloat
    /// How far each window of the full deck behind the front one is shifted up and left.
    public var deckOffset: CGSize
    /// As `deckOffset`, for the deck of the master-deck layout.
    public var masterDeckOffset: CGSize

    public init(frame: CGRect, gap: CGFloat, deckOffset: CGSize = .zero, masterDeckOffset: CGSize = .zero) {
        self.frame = frame
        self.gap = gap
        self.deckOffset = deckOffset
        self.masterDeckOffset = masterDeckOffset
    }

    /// Portrait iff the frame is taller than wide.
    public var orientation: Orientation {
        frame.height > frame.width ? .portrait : .landscape
    }
}

/// A deck walk in progress: the recency order frozen when it started and the position in it.
public struct DeckCycle: Equatable, Sendable {
    public var order: [WindowID]
    public var index: Int

    public init(order: [WindowID], index: Int) {
        self.order = order
        self.index = index
    }
}

/// One master window and a stack of the others, for one display and Space, shown as master and
/// stack, as master and deck or as a full deck. Weights belong to stack slots, not windows; any
/// window joining or leaving resets them and clears full screen.
public struct Tile: Equatable, Sendable {
    /// The master/stack split: the master's share of the width (landscape) or height (portrait).
    public private(set) var ratio = 0.5
    public private(set) var master: WindowID?
    /// Top to bottom.
    public private(set) var stack: [WindowID] = []
    /// One per stack slot; sums to 1.
    public private(set) var weights: [Double] = []
    /// nil iff the tile is empty.
    public private(set) var focused: WindowID?
    /// The stack window focused most recently; the top stack window when it leaves.
    public private(set) var lastStack: WindowID?
    public private(set) var fullScreen: WindowID?
    public private(set) var layout: LayoutKind
    /// Every window, the most recently focused first; the decks' depth order, kept in every layout.
    public private(set) var recency: [WindowID] = []
    /// The deck walk in progress (like a Cmd-Tab held down); nil when none.
    public private(set) var cycle: DeckCycle?

    /// The stack was over the limit at the last `applyStackLimit`.
    public private(set) var isOverLimit = false
    /// The stack limit put the tile in master-deck, so dropping back to the limit reverts it.
    public private(set) var isAutoDeck = false

    public init(layout: LayoutKind = .masterStack) {
        self.layout = layout
    }

    /// The most recently focused window of the stack: the front of the master-deck layout's deck.
    public var deckFront: WindowID? { recency.first(where: stack.contains) }

    /// Picks the layout by hand, so the stack limit no longer reverts it; windows, focus and order stay.
    public mutating func setLayout(_ layout: LayoutKind) {
        self.layout = layout
        cycle = nil
        isAutoDeck = false
    }

    /// Master-stack, then master-deck, then the deck, then round again.
    public mutating func cycleLayout() {
        switch layout {
        case .masterStack: setLayout(.masterDeck)
        case .masterDeck: setLayout(.deck)
        case .deck: setLayout(.masterStack)
        }
    }

    /// Switches master-stack to master-deck when the stack goes over `limit` windows (0: never), and
    /// back when it no longer is, if the limit made the switch. Only a crossing since the last call
    /// counts. True if the layout changed.
    public mutating func applyStackLimit(_ limit: Int) -> Bool {
        let isOver = limit > 0 && stack.count > limit
        guard isOver != isOverLimit else { return false }
        isOverLimit = isOver
        if isOver, layout == .masterStack {
            setLayout(.masterDeck)
            isAutoDeck = true
            return true
        }
        guard !isOver, isAutoDeck else { return false }
        setLayout(.masterStack)
        return true
    }

    /// The master, then the stack top to bottom.
    public var windows: [WindowID] { (master.map { [$0] } ?? []) + stack }

    public func contains(_ window: WindowID) -> Bool {
        master == window || stack.contains(window)
    }

    // MARK: Adding and removing

    /// The window goes to the bottom of the stack (the master of an empty tile) and takes focus.
    /// False if already present.
    @discardableResult
    public mutating func insert(_ window: WindowID) -> Bool {
        guard add(window) else { return false }
        setFocus(window)
        return true
    }

    /// As `insert`, but the focus stays (an empty tile focuses the window). False if already present.
    @discardableResult
    public mutating func append(_ window: WindowID) -> Bool {
        guard add(window) else { return false }
        focused = focused ?? window
        recency.append(window)
        return true
    }

    /// The master leaving promotes the top stack window (master-deck: the deck front). Focus on the
    /// leaver goes to the window taking its place (in the deck, the next in recency; from the
    /// master-deck layout's deck, the new deck front, or the master of an empty deck). False if absent.
    @discardableResult
    public mutating func remove(_ window: WindowID) -> Bool {
        guard contains(window) else { return false }
        let wasFocused = focused == window
        if master == window {
            master = stack.isEmpty ? nil : stack.remove(at: promotedIndex)
            if wasFocused { focused = master }
        } else if let index = stack.firstIndex(of: window) {
            stack.remove(at: index)
            if wasFocused { focused = stack.indices.contains(index) ? stack[index] : (stack.last ?? master) }
            if wasFocused && layout == .masterDeck { focused = deckFront ?? master }
        }
        recency.removeAll { $0 == window }
        if wasFocused && layout == .deck { focused = recency.first }
        if wasFocused, let focused { bringToFront(focused) }
        resetSlots()
        if lastStack.map(stack.contains) != true { lastStack = stack.first }
        return true
    }

    /// `new` takes `old`'s place, focus, `lastStack` and full-screen role. False (no change) if
    /// `old` is absent or `new` is present.
    @discardableResult
    public mutating func replace(_ old: WindowID, with new: WindowID) -> Bool {
        guard contains(old), !contains(new) else { return false }
        func swapped(_ window: WindowID?) -> WindowID? { window == old ? new : window }
        master = swapped(master)
        stack = stack.map { $0 == old ? new : $0 }
        recency = recency.map { $0 == old ? new : $0 }
        if let order = cycle?.order { cycle?.order = order.map { $0 == old ? new : $0 } }
        focused = swapped(focused)
        lastStack = swapped(lastStack)
        fullScreen = swapped(fullScreen)
        return true
    }

    /// The tile's windows in `frontToBack` go first in that order, the rest keep their order after
    /// them; the front window takes focus.
    public mutating func orderRecency(frontToBack: [WindowID]) {
        var seen = Set<WindowID>()
        let listed = frontToBack.filter { contains($0) && seen.insert($0).inserted }
        recency = listed + recency.filter { !seen.contains($0) }
        guard let front = recency.first else { return }
        setFocus(front)
    }

    // MARK: Focus, full screen

    /// Focuses the window. False if absent.
    @discardableResult
    public mutating func focus(_ window: WindowID) -> Bool {
        guard contains(window) else { return false }
        setFocus(window)
        return true
    }

    /// Sets or clears full screen for the focused window.
    public mutating func toggleFullScreen() {
        guard let focused else { return }
        fullScreen = fullScreen == focused ? nil : focused
    }

    /// Focus moves to the neighbour in `direction`; nothing there, nothing happens. In the deck,
    /// down is `focusNext` and up is `focusPrevious`; left and right do nothing. In master-deck,
    /// left and right cross the split, and down and up walk the deck.
    public mutating func focus(_ direction: Direction, _ orientation: Orientation) {
        guard let focused else { return }
        switch layout {
        case .masterStack:
            guard let target = neighbour(of: focused, direction, orientation) else { return }
            setFocus(target)
        case .masterDeck: focusInMasterDeck(focused, direction, orientation)
        case .deck: focusInDeck(direction)
        }
    }

    /// Focus moves to the next window: master/stack and master-deck walk the ring (master, then the
    /// stack top to bottom, wrapping); the deck walks its frozen order back to front. Nothing with
    /// under two windows.
    public mutating func focusNext() {
        step(1)
    }

    /// As `focusNext`, the other way round.
    public mutating func focusPrevious() {
        step(-1)
    }

    /// Ends the deck walk; the next deck step starts a new one from the current recency.
    public mutating func endCycle() {
        cycle = nil
    }

    // MARK: Move

    /// The focused window swaps with its neighbour in `direction` and keeps focus. In master-deck,
    /// left and right swap across the split. Nothing in the deck.
    public mutating func move(_ direction: Direction, _ orientation: Orientation) {
        guard let focused, let target = moveTarget(of: focused, direction, orientation) else { return }
        guard let a = windows.firstIndex(of: focused), let b = windows.firstIndex(of: target) else { return }
        exchange(a, b)
    }

    /// `window` and `other` swap slots and `window` takes focus; sizes stay with the slots. False,
    /// tile untouched, in the deck, for two windows of the master-deck layout's deck, if either is
    /// not in the tile, or they are the same window.
    @discardableResult
    public mutating func swap(_ window: WindowID, with other: WindowID) -> Bool {
        guard layout != .deck, window != other,
              let a = windows.firstIndex(of: window), let b = windows.firstIndex(of: other) else { return false }
        guard layout == .masterStack || min(a, b) == 0 else { return false }
        let oldMaster = master
        swapSlots(a, b)
        setFocus(window)
        placeBehindFocused(oldMaster)
        return true
    }

    /// Every window moves one place on round the ring (master, then the stack top to bottom,
    /// wrapping), the last into the master; sizes stay with the places, depths with the windows.
    /// Nothing in the deck.
    public mutating func moveNext() {
        rotate(1)
    }

    /// As `moveNext`, the other way round.
    public mutating func movePrevious() {
        rotate(-1)
    }

    // MARK: Resize

    /// Moves the focused window's shared edge in `direction`: the ratio by `ratioStep`, or the
    /// weights of the two windows sharing the edge by `weightStep`. Master-deck moves the ratio alone.
    /// Nothing in the deck.
    public mutating func resize(_ direction: Direction, _ orientation: Orientation, ratioStep: Double, weightStep: Double) {
        guard layout != .deck, let focused else { return }
        let forward = direction == .down || direction == .right
        if layout == .masterDeck {
            resizeSplit(direction, orientation, by: forward ? ratioStep : -ratioStep)
            return
        }
        if direction == .left || direction == .right {
            if orientation == .landscape { moveRatio(by: forward ? ratioStep : -ratioStep) }
            return
        }
        resizeVertically(focused, orientation, forward: forward, ratioStep: ratioStep, weightStep: weightStep)
    }

    /// Sets the master/stack split, clamped to 0.1...0.9. Focus, full screen and weights stay.
    public mutating func setRatio(_ value: Double) {
        ratio = min(max(value, 0.1), 0.9)
    }

    /// Sets the stack weights, normalised to sum 1; ignored unless there is one positive weight
    /// per stack slot. Focus, full screen and the ratio stay.
    public mutating func setWeights(_ values: [Double]) {
        guard values.count == stack.count, values.allSatisfy({ $0 > 0 }) else { return }
        let total = values.reduce(0, +)
        weights = values.map { $0 / total }
    }

    // MARK: Private

    private mutating func add(_ window: WindowID) -> Bool {
        guard !contains(window) else { return false }
        if master == nil {
            master = window
            focused = window
        } else {
            stack.append(window)
            lastStack = lastStack ?? window
        }
        resetSlots()
        return true
    }

    /// Equal weights, no full screen: the state after any window joins or leaves.
    private mutating func resetSlots() {
        weights = [Double](repeating: 1 / Double(max(stack.count, 1)), count: stack.count)
        fullScreen = nil
    }

    private mutating func focusInDeck(_ direction: Direction) {
        switch direction {
        case .down: focusNext()
        case .up: focusPrevious()
        case .left, .right: break
        }
    }

    private mutating func focusInMasterDeck(_ focused: WindowID, _ direction: Direction, _ orientation: Orientation) {
        let isMaster = focused == master
        switch direction {
        case .left, .right:
            guard let target = acrossSplit(from: focused, direction) else { return }
            setFocus(target)
        case .down:
            guard isMaster else { return walkDeck(focused, 1) }
            guard orientation == .portrait, let front = deckFront else { return }
            setFocus(front)
        case .up:
            guard !isMaster else { return }
            walkDeck(focused, -1)
        }
    }

    /// `delta` is 1 for next, -1 for previous.
    private mutating func step(_ delta: Int) {
        guard let focused, windows.count > 1 else { return }
        guard layout == .deck else {
            cycle = nil
            let all = windows
            guard let index = all.firstIndex(of: focused) else { return }
            setFocus(all[(index + delta + all.count) % all.count])
            return
        }
        walkDeck(focused, delta)
    }

    /// One step of the deck walk; `delta` is 1 for back to front, -1 for the other way. Nothing with
    /// under two deck windows.
    private mutating func walkDeck(_ focused: WindowID, _ delta: Int) {
        let deck = layout == .masterDeck ? recency.filter(stack.contains) : recency
        guard deck.count > 1 else { return }
        var walk = liveCycle(focused, over: deck)
        walk.index = (walk.index - delta + walk.order.count) % walk.order.count
        cycle = walk
        setFocus(walk.order[walk.index])
    }

    /// The walk in progress, or a new one over `deck` (front to back) when none is running, focus
    /// moved elsewhere, or a window joined or left.
    private func liveCycle(_ focused: WindowID, over deck: [WindowID]) -> DeckCycle {
        if let cycle, cycle.order.indices.contains(cycle.index), cycle.order[cycle.index] == focused,
           Set(cycle.order) == Set(deck), cycle.order.count == deck.count { return cycle }
        return DeckCycle(order: deck, index: 0)
    }

    private mutating func setFocus(_ window: WindowID) {
        focused = window
        bringToFront(window)
        if stack.contains(window) { lastStack = window }
    }

    private mutating func bringToFront(_ window: WindowID) {
        recency.removeAll { $0 == window }
        recency.insert(window, at: 0)
    }

    /// Master-deck: only the keys along the split's axis do anything.
    private mutating func resizeSplit(_ direction: Direction, _ orientation: Orientation, by delta: Double) {
        let isHorizontal = direction == .left || direction == .right
        guard isHorizontal == (orientation == .landscape) else { return }
        moveRatio(by: delta)
    }

    /// Down / up: the focused window's lower edge (the bottom stack window: its top edge). In
    /// portrait the master's lower edge is the ratio.
    private mutating func resizeVertically(
        _ window: WindowID, _ orientation: Orientation, forward: Bool, ratioStep: Double, weightStep: Double
    ) {
        guard let index = stack.firstIndex(of: window) else {
            if orientation == .portrait { moveRatio(by: forward ? ratioStep : -ratioStep) }
            return
        }
        if orientation == .portrait, stack.count == 1 {
            moveRatio(by: forward ? ratioStep : -ratioStep)
            return
        }
        guard stack.count > 1 else { return }
        let boundary = index == stack.count - 1 ? index - 1 : index
        moveWeights(boundary: boundary, by: forward ? weightStep : -weightStep, minimum: weightStep)
    }

    private mutating func moveRatio(by delta: Double) {
        ratio = min(max(ratio + delta, 0.1), 0.9)
    }

    /// Grows `weights[boundary]` by `delta` and shrinks the next slot, unless a slot would fall
    /// below `minimum`.
    private mutating func moveWeights(boundary: Int, by delta: Double, minimum: Double) {
        let upper = weights[boundary] + delta, lower = weights[boundary + 1] - delta
        guard upper >= minimum - 1e-9, lower >= minimum - 1e-9 else { return }
        weights[boundary] = upper
        weights[boundary + 1] = lower
    }

    /// Master-deck: the window over the split from `window`, the master from the deck and the deck
    /// front from the master.
    private func acrossSplit(from window: WindowID, _ direction: Direction) -> WindowID? {
        switch direction {
        case .left: return stack.contains(window) ? master : nil
        case .right: return window == master ? deckFront : nil
        case .up, .down: return nil
        }
    }

    /// What a move of `window` in `direction` swaps it with; nil in the deck.
    private func moveTarget(of window: WindowID, _ direction: Direction, _ orientation: Orientation) -> WindowID? {
        switch layout {
        case .masterStack: return neighbour(of: window, direction, orientation)
        case .masterDeck: return acrossSplit(from: window, direction)
        case .deck: return nil
        }
    }

    /// Master/stack: the window in `direction` from `window`, where focus goes and what a move swaps with.
    private func neighbour(of window: WindowID, _ direction: Direction, _ orientation: Orientation) -> WindowID? {
        let isStack = stack.contains(window)
        switch (orientation, direction) {
        case (.landscape, .left): return isStack ? master : nil
        case (.landscape, .right): return isStack ? nil : lastStack
        case (.portrait, .left), (.portrait, .right): return nil
        case (_, .down): return vertical(of: window, down: true, orientation)
        case (_, .up): return vertical(of: window, down: false, orientation)
        }
    }

    private func vertical(of window: WindowID, down: Bool, _ orientation: Orientation) -> WindowID? {
        let rows = orientation == .portrait ? windows : stack
        guard let index = rows.firstIndex(of: window) else { return nil }
        let target = down ? index + 1 : index - 1
        return rows.indices.contains(target) ? rows[target] : nil
    }

    /// Swaps two positions for a move, keeping the depth order true to what is on screen.
    private mutating func exchange(_ a: Int, _ b: Int) {
        let oldMaster = master
        swapSlots(a, b)
        placeBehindFocused(oldMaster)
    }

    /// Master-deck: a master sent into the deck goes directly behind the focused window in recency,
    /// which the Controller matches on screen by raising it. Nothing if it is the focused window.
    private mutating func placeBehindFocused(_ oldMaster: WindowID?) {
        guard layout == .masterDeck, let oldMaster, oldMaster != master, oldMaster != focused else { return }
        recency.removeAll { $0 == oldMaster }
        recency.insert(oldMaster, at: min(1, recency.count))
    }

    /// Where in the stack the window that replaces a leaving master is.
    private var promotedIndex: Int {
        guard layout == .masterDeck, let front = deckFront else { return 0 }
        return stack.firstIndex(of: front) ?? 0
    }

    /// Swaps the windows at two positions of `windows`; weights, ratio and focus stay. The stack
    /// slot involved becomes `lastStack`.
    private mutating func swapSlots(_ a: Int, _ b: Int) {
        var all = windows
        all.swapAt(a, b)
        master = all.first
        stack = Array(all.dropFirst())
        lastStack = min(a, b) == 0 ? all[max(a, b)] : focused
    }

    /// The window at place `i` goes to `i + delta`, wrapping; `delta` is 1 for next, -1 for previous.
    /// `lastStack` is the focused window, or the one in the stack place it left if it is now the master.
    private mutating func rotate(_ delta: Int) {
        guard layout != .deck, let focused, windows.count > 1,
              let from = windows.firstIndex(of: focused) else { return }
        let old = windows
        var all = old
        for (i, window) in old.enumerated() { all[(i + delta + old.count) % old.count] = window }
        master = all.first
        stack = Array(all.dropFirst())
        lastStack = all.first == focused ? all[from] : focused
    }
}
