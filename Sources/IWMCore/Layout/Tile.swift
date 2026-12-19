import CoreGraphics

/// A window's CGWindowID.
public struct WindowID: Hashable, Comparable, ExpressibleByIntegerLiteral, Sendable {
    public let raw: UInt32

    public init(_ raw: UInt32) { self.raw = raw }
    public init(integerLiteral value: UInt32) { self.raw = value }

    public static func < (lhs: WindowID, rhs: WindowID) -> Bool { lhs.raw < rhs.raw }
}

/// How a tile is arranged: master left of the stack, or master row above the stack rows.
public enum Orientation: Equatable, Sendable {
    case landscape, portrait
}

/// How a tile is arranged: a master and a stack, or every window layered on top of the others.
public enum LayoutKind: Equatable, Sendable {
    case masterStack, deck
}

/// A direction in key order (h, j, k, l).
public enum Direction: String, CaseIterable, Hashable, Sendable {
    case left, down, up, right
}

/// The area a tile fills: a display's visible frame (global top-left coordinates) and the gap.
public struct Viewport: Equatable, Sendable {
    public var frame: CGRect
    public var gap: CGFloat
    /// How far each deck window behind the front one is shifted up and left.
    public var deckOffset: CGSize

    public init(frame: CGRect, gap: CGFloat, deckOffset: CGSize = .zero) {
        self.frame = frame
        self.gap = gap
        self.deckOffset = deckOffset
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
/// stack or as a deck. Weights belong to stack slots, not windows; any window joining or leaving
/// resets them and clears full screen.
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
    /// Every window, the most recently focused first; the deck's depth order, kept in both layouts.
    public private(set) var recency: [WindowID] = []
    /// The deck walk in progress (like a Cmd-Tab held down); nil when none.
    public private(set) var cycle: DeckCycle?

    public init(layout: LayoutKind = .masterStack) {
        self.layout = layout
    }

    /// Switches between master/stack and the deck; windows, focus and order stay.
    public mutating func toggleLayout() {
        layout = layout == .deck ? .masterStack : .deck
        cycle = nil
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

    /// The master leaving promotes the top stack window. Focus on the leaver goes to the window
    /// taking its place (in the deck, the next in recency). False if absent.
    @discardableResult
    public mutating func remove(_ window: WindowID) -> Bool {
        guard contains(window) else { return false }
        let wasFocused = focused == window
        if master == window {
            master = stack.isEmpty ? nil : stack.removeFirst()
            if wasFocused { focused = master }
        } else if let index = stack.firstIndex(of: window) {
            stack.remove(at: index)
            if wasFocused { focused = stack.indices.contains(index) ? stack[index] : (stack.last ?? master) }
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
    /// down is `focusNext` and up is `focusPrevious`; left and right do nothing.
    public mutating func focus(_ direction: Direction, _ orientation: Orientation) {
        guard let focused else { return }
        guard layout == .masterStack else {
            focusInDeck(direction)
            return
        }
        guard let target = neighbour(of: focused, direction, orientation) else { return }
        setFocus(target)
    }

    /// Focus moves to the next window: master/stack walks the ring (master, then the stack top to
    /// bottom, wrapping); the deck walks its frozen order back to front. Nothing with under two windows.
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

    /// The focused window swaps with its neighbour in `direction` and keeps focus. Nothing in the deck.
    public mutating func move(_ direction: Direction, _ orientation: Orientation) {
        guard layout == .masterStack, let focused, let target = neighbour(of: focused, direction, orientation) else { return }
        guard let a = windows.firstIndex(of: focused), let b = windows.firstIndex(of: target) else { return }
        swapSlots(a, b)
    }

    /// `window` and `other` swap slots and `window` takes focus; sizes stay with the slots. False,
    /// tile untouched, in the deck or if either is not in the tile, or they are the same window.
    @discardableResult
    public mutating func swap(_ window: WindowID, with other: WindowID) -> Bool {
        guard layout == .masterStack, window != other,
              let a = windows.firstIndex(of: window), let b = windows.firstIndex(of: other) else { return false }
        swapSlots(a, b)
        setFocus(window)
        return true
    }

    /// Every window moves one place on round the ring (master, then the stack top to bottom,
    /// wrapping), the last into the master; sizes stay with the places. Nothing in the deck.
    public mutating func moveNext() {
        rotate(1)
    }

    /// As `moveNext`, the other way round.
    public mutating func movePrevious() {
        rotate(-1)
    }

    // MARK: Resize

    /// Moves the focused window's shared edge in `direction`: the ratio by `ratioStep`, or the
    /// weights of the two windows sharing the edge by `weightStep`. Nothing in the deck.
    public mutating func resize(_ direction: Direction, _ orientation: Orientation, ratioStep: Double, weightStep: Double) {
        guard layout == .masterStack, let focused else { return }
        let forward = direction == .down || direction == .right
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
        var walk = liveCycle(focused)
        walk.index = (walk.index - delta + walk.order.count) % walk.order.count
        cycle = walk
        setFocus(walk.order[walk.index])
    }

    /// The walk in progress, or a new one over the current recency when none is running, focus
    /// moved elsewhere, or a window joined or left.
    private func liveCycle(_ focused: WindowID) -> DeckCycle {
        if let cycle, cycle.order.indices.contains(cycle.index), cycle.order[cycle.index] == focused,
           Set(cycle.order) == Set(windows), cycle.order.count == recency.count { return cycle }
        return DeckCycle(order: recency, index: 0)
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

    /// The window in `direction` from `window`: where focus goes, and what a move swaps with.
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
        guard layout == .masterStack, let focused, windows.count > 1,
              let from = windows.firstIndex(of: focused) else { return }
        let old = windows
        var all = old
        for (i, window) in old.enumerated() { all[(i + delta + old.count) % old.count] = window }
        master = all.first
        stack = Array(all.dropFirst())
        lastStack = all.first == focused ? all[from] : focused
    }
}
