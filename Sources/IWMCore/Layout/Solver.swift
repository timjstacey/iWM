import CoreGraphics

/// A frame for every window of a tile.
public struct Layout: Equatable, Sendable {
    public var frames: [WindowID: CGRect]
    /// Its frame is already the whole visible frame; the Controller raises it.
    public var fullScreen: WindowID?
}

public enum Solver {
    /// Frames for the tile's windows inside `viewport`, with the gap between windows and at the
    /// frame's edges. `minimumWidths` only matter in landscape.
    public static func solve(
        _ tile: Tile, in viewport: Viewport, orientation: Orientation, minimumWidths: [WindowID: CGFloat] = [:],
        minimumHeights: [WindowID: CGFloat] = [:]
    ) -> Layout {
        var layout = Layout(frames: [:], fullScreen: tile.fullScreen)
        guard let master = tile.master else { return layout }
        let whole = viewport.frame.insetBy(dx: viewport.gap, dy: viewport.gap)
        layout.frames[master] = whole
        if tile.layout == .deck {
            layout.frames = deck(tile, whole, viewport.deckOffset)
        } else if !tile.stack.isEmpty {
            switch orientation {
            case .landscape: layout.frames = landscape(tile, master, viewport, minimumWidths, minimumHeights)
            case .portrait: layout.frames = portrait(tile, master, viewport, minimumHeights)
            }
        }
        if let fullScreen = tile.fullScreen { layout.frames[fullScreen] = whole }
        return layout
    }

    /// Every window the same size, the front one at the bottom right of a cascade; each window
    /// behind it sits one offset further up and left, and those deeper than the cap share the
    /// backmost slot. The cap keeps the total offset within a quarter of `whole` on each axis.
    private static func deck(_ tile: Tile, _ whole: CGRect, _ offset: CGSize) -> [WindowID: CGRect] {
        let steps = min(tile.recency.count - 1, deckCap(whole.width, offset.width), deckCap(whole.height, offset.height))
        let size = CGSize(width: whole.width - CGFloat(steps) * offset.width, height: whole.height - CGFloat(steps) * offset.height)
        var frames: [WindowID: CGRect] = [:]
        for (depth, window) in tile.recency.enumerated() {
            let back = CGFloat(steps - min(depth, steps))
            let origin = CGPoint(x: whole.minX + back * offset.width, y: whole.minY + back * offset.height)
            frames[window] = CGRect(origin: origin, size: size)
        }
        return frames
    }

    /// The most offset steps that fit in a quarter of `length`; unlimited for no offset.
    private static func deckCap(_ length: CGFloat, _ step: CGFloat) -> Int {
        guard step > 0 else { return Int.max }
        let cap = (length / 4 / step).rounded(.down)
        guard cap.isFinite else { return Int.max }
        return Int(min(max(cap, 0), CGFloat(Int32.max)))
    }

    /// The widest frame the layout gives any window: landscape caps the master at this share of
    /// the usable width, portrait rows are full width.
    private static let widestMasterShare: CGFloat = 0.9

    /// The widest frame width any window can get in `viewport`.
    public static func widestSlot(in viewport: Viewport, orientation: Orientation) -> CGFloat {
        switch orientation {
        case .landscape: return widestMasterShare * (viewport.frame.width - 3 * viewport.gap)
        case .portrait: return viewport.frame.width - 2 * viewport.gap
        }
    }

    /// Master left, the stack right; the master gives way to the largest stack minimum, but its
    /// own minimum wins. Neither side gets less than a tenth of the usable width. The stack rows
    /// share the height by weight, each at least its minimum height.
    private static func landscape(
        _ tile: Tile, _ master: WindowID, _ viewport: Viewport, _ minimumWidths: [WindowID: CGFloat],
        _ minimumHeights: [WindowID: CGFloat]
    ) -> [WindowID: CGRect] {
        let area = viewport.frame, g = viewport.gap
        let usable = area.width - 3 * g
        let stackMinimum = tile.stack.map { minimumWidths[$0] ?? 0 }.max() ?? 0
        let wanted = max(min(CGFloat(tile.ratio) * usable, usable - stackMinimum), minimumWidths[master] ?? 0)
        let masterWidth = min(max(wanted, 0.1 * usable), widestMasterShare * usable)
        let stackX = area.minX + g + masterWidth + g
        var frames = [master: CGRect(x: area.minX + g, y: area.minY + g, width: masterWidth, height: area.height - 2 * g)]
        let total = area.height - CGFloat(tile.stack.count + 1) * g
        let heights = distribute(total, tile.weights, tile.stack.map { minimumHeights[$0] ?? 0 })
        stackRows(tile.stack, heights, x: stackX, width: area.maxX - g - stackX, top: area.minY + g, gap: g, into: &frames)
        return frames
    }

    /// Master row above the stack rows, all full width. The master gives way to the rows' minimum
    /// heights but keeps its own; minimums that do not all fit are ignored.
    private static func portrait(
        _ tile: Tile, _ master: WindowID, _ viewport: Viewport, _ minimumHeights: [WindowID: CGFloat]
    ) -> [WindowID: CGRect] {
        let area = viewport.frame, g = viewport.gap
        let usable = area.height - CGFloat(tile.stack.count + 2) * g
        var rowMinimums = tile.stack.map { minimumHeights[$0] ?? 0 }
        var masterMinimum = minimumHeights[master] ?? 0
        if masterMinimum + rowMinimums.reduce(0, +) > usable {
            masterMinimum = 0
            rowMinimums = rowMinimums.map { _ in 0 }
        }
        let masterHeight = max(min(CGFloat(tile.ratio) * usable, usable - rowMinimums.reduce(0, +)), masterMinimum)
        let width = area.width - 2 * g
        var frames = [master: CGRect(x: area.minX + g, y: area.minY + g, width: width, height: masterHeight)]
        let heights = distribute(usable - masterHeight, tile.weights, rowMinimums)
        stackRows(tile.stack, heights, x: area.minX + g, width: width, top: area.minY + 2 * g + masterHeight, gap: g, into: &frames)
        return frames
    }

    /// Splits `total` by `weights`, giving a row under its minimum that minimum and the rest to the
    /// other rows by weight, repeated until none is under. Minimums summing to more than `total`
    /// are all ignored.
    private static func distribute(_ total: CGFloat, _ weights: [Double], _ minimums: [CGFloat]) -> [CGFloat] {
        var fixed = Set<Int>()
        guard minimums.reduce(0, +) <= total else { return weights.map { CGFloat($0) * total } }
        var heights = weights.map { CGFloat($0) * total }
        while true {
            let free = weights.indices.filter { !fixed.contains($0) }
            let remaining = total - fixed.reduce(0) { $0 + minimums[$1] }
            let weightSum = free.reduce(0) { $0 + CGFloat(weights[$1]) }
            guard weightSum > 0 else { return heights }
            for row in free { heights[row] = remaining * CGFloat(weights[row]) / weightSum }
            let under = free.filter { heights[$0] < minimums[$0] }
            guard !under.isEmpty else { return heights }
            for row in under {
                fixed.insert(row)
                heights[row] = minimums[row]
            }
        }
    }

    /// Stacks `windows` top to bottom from `top`, a gap apart.
    private static func stackRows(
        _ windows: [WindowID], _ heights: [CGFloat], x: CGFloat, width: CGFloat, top: CGFloat, gap: CGFloat,
        into frames: inout [WindowID: CGRect]
    ) {
        var y = top
        for (window, height) in zip(windows, heights) {
            frames[window] = CGRect(x: x, y: y, width: width, height: height)
            y += height + gap
        }
    }
}
