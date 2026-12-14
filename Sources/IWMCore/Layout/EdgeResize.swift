import CoreGraphics

/// Turns the edges a user dragged into a tile's new ratio and weights. Only shared edges count:
/// every edge on the tile boundary is ignored.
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
            if !isMaster, edges.contains(.left) { return new.minX - g - (area.minX + g) }
            return nil
        }
        if isMaster, edges.contains(.bottom) { return new.maxY - (area.minY + g) }
        if window == tile.stack.first, edges.contains(.top) { return new.minY - g - (area.minY + g) }
        return nil
    }

    /// The ratio for a master extent, held to what can show (as the Solver lays it out), so no
    /// hidden ratio builds up.
    private func clampedRatio(_ extent: CGFloat) -> Double {
        let usable = usableExtent
        guard usable > 0 else { return tile.ratio }
        let (masterMinimum, stackMinimum) = extentMinimums(usable)
        let wanted = max(min(extent, usable - stackMinimum), masterMinimum)
        return Double(min(max(wanted, 0.1 * usable), 0.9 * usable) / usable)
    }

    /// The width (landscape) or height (portrait) the master and the stack share.
    private var usableExtent: CGFloat {
        let area = viewport.frame, g = viewport.gap
        if viewport.orientation == .landscape { return area.width - 3 * g }
        return area.height - CGFloat(tile.stack.count + 2) * g
    }

    /// The master's own minimum and what the stack needs, along the ratio's axis. Portrait
    /// minimums that do not all fit are ignored, as in the Solver.
    private func extentMinimums(_ usable: CGFloat) -> (master: CGFloat, stack: CGFloat) {
        guard let master = tile.master else { return (0, 0) }
        if viewport.orientation == .landscape {
            return (minimumWidths[master] ?? 0, tile.stack.map { minimumWidths[$0] ?? 0 }.max() ?? 0)
        }
        let masterMinimum = minimumHeights[master] ?? 0
        let stackMinimum = tile.stack.reduce(0) { $0 + (minimumHeights[$1] ?? 0) }
        return masterMinimum + stackMinimum > usable ? (0, 0) : (masterMinimum, stackMinimum)
    }

    // MARK: Weights

    /// The stack weights after the dragged top and bottom edges moved the boundaries they share
    /// with the rows above and below; nil if neither edge is a shared one.
    private func weights(of window: WindowID, _ edges: Edges, _ new: CGRect) -> [Double]? {
        guard let index = tile.stack.firstIndex(of: window), let firstTop = frames[tile.stack[0]]?.minY else { return nil }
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
