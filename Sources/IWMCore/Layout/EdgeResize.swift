import CoreGraphics

/// Turns the edges a user dragged into a tile's new ratio and weights (master-deck: the ratio
/// alone). Only shared edges count: every edge on the tile boundary is ignored.
struct EdgeResize {
    let tile: Tile
    let viewport: Viewport
    /// The tile's solved frames before the drag.
    let frames: [WindowID: CGRect]
    let minimumWidths: [WindowID: CGFloat]
    let minimumHeights: [WindowID: CGFloat]

    /// A row keeps at least this share of the viewport height (the keyboard step's floor).
    private static let minimumRowShare: CGFloat = 0.05

    /// The tile after the drag; nil if no shared edge moved, or the tile is alone or has a full-screen window.
    func resized(_ window: WindowID, edges: Edges, to new: CGRect) -> Tile? {
        guard tile.fullScreen == nil, !tile.stack.isEmpty else { return nil }
        var result = tile
        var changed = false
        if let extent = masterExtent(of: window, edges, new) {
            result.setRatio(clampedRatio(extent))
            changed = true
        }
        if let weights = weights(of: window, edges, new) {
            result.setWeights(weights)
            changed = true
        }
        return changed ? result : nil
    }

    // MARK: Ratio

    /// The master's width (landscape) or height (portrait) the dragged edge asks for; nil if the
    /// window has no shared edge of the ratio among `edges`.
    private func masterExtent(of window: WindowID, _ edges: Edges, _ new: CGRect) -> CGFloat? {
        let area = viewport.frame, g = viewport.gap
        let isMaster = tile.master == window
        if viewport.orientation == .landscape {
            if isMaster, edges.contains(.right) { return new.maxX - (area.minX + g) }
            if !isMaster, edges.contains(.left) { return new.minX - deckShift(of: window).width - g - (area.minX + g) }
            return nil
        }
        if isMaster, edges.contains(.bottom) { return new.maxY - (area.minY + g) }
        if !isMaster, isAtSplit(window), edges.contains(.top) {
            return new.minY - deckShift(of: window).height - g - (area.minY + g)
        }
        return nil
    }

    /// Portrait: whether the stack window's top edge is the ratio's: every deck window's, else the
    /// top row's.
    private func isAtSplit(_ window: WindowID) -> Bool {
        tile.layout == .masterDeck || window == tile.stack.first
    }

    /// How far a master-deck layout's deck window sits from the deck area's origin; zero for a stack window.
    private func deckShift(of window: WindowID) -> CGSize {
        guard tile.layout == .masterDeck, let frame = frames[window] else { return .zero }
        let deck = tile.stack.compactMap { frames[$0] }
        guard let x = deck.map(\.minX).min(), let y = deck.map(\.minY).min() else { return .zero }
        return CGSize(width: frame.minX - x, height: frame.minY - y)
    }

    /// The ratio for a master extent, held to what can show (as the Solver lays it out), so no
    /// hidden ratio builds up.
    private func clampedRatio(_ extent: CGFloat) -> Double {
        let (usable, minimums) = splitLimits
        guard usable > 0 else { return tile.ratio }
        let wanted = Solver.yieldingExtent(extent, of: usable, minimums)
        return Double(Solver.heldExtent(wanted, of: usable) / usable)
    }

    /// The width (landscape) or height (portrait) the two sides of the split share, and each side's
    /// minimum along it. Portrait minimums that do not all fit are ignored, as in the Solver.
    private var splitLimits: (usable: CGFloat, minimums: (master: CGFloat, other: CGFloat)) {
        if tile.layout == .masterDeck {
            let split = MasterDeckSplit(
                tile, viewport, viewport.orientation, minimumWidths: minimumWidths, minimumHeights: minimumHeights)
            return (split.usable, split.minimums)
        }
        let area = viewport.frame, g = viewport.gap
        guard let master = tile.master else { return (0, (0, 0)) }
        if viewport.orientation == .landscape {
            let stackMinimum = tile.stack.map { minimumWidths[$0] ?? 0 }.max() ?? 0
            return (area.width - 3 * g, (minimumWidths[master] ?? 0, stackMinimum))
        }
        let usable = area.height - CGFloat(tile.stack.count + 2) * g
        let masterMinimum = minimumHeights[master] ?? 0
        let stackMinimum = tile.stack.reduce(0) { $0 + (minimumHeights[$1] ?? 0) }
        return (usable, masterMinimum + stackMinimum > usable ? (0, 0) : (masterMinimum, stackMinimum))
    }

    // MARK: Weights

    /// The stack weights after the dragged top and bottom edges moved the boundaries they share
    /// with the rows above and below; nil if neither edge is a shared one, or the tile has no rows.
    private func weights(of window: WindowID, _ edges: Edges, _ new: CGRect) -> [Double]? {
        guard tile.layout == .masterStack, let index = tile.stack.firstIndex(of: window), let firstTop = frames[tile.stack[0]]?.minY else { return nil }
        var heights = tile.stack.map { frames[$0]?.height ?? 0 }
        let upperBoundary = edges.contains(.top) && index > 0
        let lowerBoundary = edges.contains(.bottom) && index < tile.stack.count - 1
        guard upperBoundary || lowerBoundary else { return nil }
        if upperBoundary { moveBoundary(index - 1, to: new.minY - viewport.gap, &heights, firstTop: firstTop) }
        if lowerBoundary { moveBoundary(index, to: new.maxY, &heights, firstTop: firstTop) }
        let total = heights.reduce(0, +)
        guard total > 0 else { return nil }
        return heights.map { Double($0 / total) }
    }

    /// Puts the bottom edge of row `boundary` at `edge`; the next row takes the rest of the pair.
    /// Each keeps at least its learned minimum height and the row floor.
    private func moveBoundary(_ boundary: Int, to edge: CGFloat, _ heights: inout [CGFloat], firstTop: CGFloat) {
        let rows = tile.stack, floor = Self.minimumRowShare * viewport.frame.height
        let pair = heights[boundary] + heights[boundary + 1]
        let low = max(minimumHeights[rows[boundary]] ?? 0, floor)
        let high = pair - max(minimumHeights[rows[boundary + 1]] ?? 0, floor)
        guard low <= high else { return }
        let top = firstTop + heights[..<boundary].reduce(0) { $0 + $1 + viewport.gap }
        let upper = min(max(edge - top, low), high)
        heights[boundary] = upper
        heights[boundary + 1] = pair - upper
    }
}
