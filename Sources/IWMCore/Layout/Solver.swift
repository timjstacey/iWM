import CoreGraphics

/// A frame for every window of a tile.
public struct Layout: Equatable, Sendable {
    public var frames: [WindowID: CGRect]
    /// Its frame is already the whole visible frame; the Controller raises it.
    public var fullScreen: WindowID?
}

public enum Solver {
    /// Frames for the tile's windows inside `viewport`, with the gap between windows and at the
    /// frame's edges. `minimumWidths` only matter in landscape; the full deck ignores both minimums.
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
            switch (tile.layout, orientation) {
            case (.masterDeck, _):
                layout.frames = masterDeck(tile, master, viewport, orientation, minimumWidths, minimumHeights)
            case (_, .landscape): layout.frames = landscape(tile, master, viewport, minimumWidths, minimumHeights)
            case (_, .portrait): layout.frames = portrait(tile, master, viewport, minimumHeights)
            }
        }
        if let fullScreen = tile.fullScreen { layout.frames[fullScreen] = whole }
        return layout
    }

    /// The full deck: every window, cascaded over the whole area.
    private static func deck(_ tile: Tile, _ whole: CGRect, _ offset: CGSize) -> [WindowID: CGRect] {
        cascade(tile.recency, in: whole, steps: cascadeSteps(tile.recency.count, whole.size, offset), offset: offset)
    }

    /// The master on one side of the split, the other windows cascaded in the deck area on the other.
    private static func masterDeck(
        _ tile: Tile, _ master: WindowID, _ viewport: Viewport, _ orientation: Orientation,
        _ minimumWidths: [WindowID: CGFloat], _ minimumHeights: [WindowID: CGFloat]
    ) -> [WindowID: CGRect] {
        let area = viewport.frame, g = viewport.gap
        let split = MasterDeckSplit(tile, viewport, orientation, minimumWidths: minimumWidths, minimumHeights: minimumHeights)
        let extent = yieldingExtent(CGFloat(tile.ratio) * split.usable, of: split.usable, split.minimums)
        var masterFrame = area.insetBy(dx: g, dy: g)
        var deckArea = masterFrame
        switch orientation {
        case .landscape:
            masterFrame.size.width = heldExtent(extent, of: split.usable)
            deckArea.origin.x = masterFrame.maxX + g
            deckArea.size.width = split.usable - masterFrame.width
        case .portrait:
            masterFrame.size.height = extent
            deckArea.origin.y = masterFrame.maxY + g
            deckArea.size.height = split.usable - masterFrame.height
        }
        let windows = tile.recency.filter(tile.stack.contains)
        // The master's minimum may have left the deck narrower than at the ratio: cap the steps again.
        let capped = min(split.steps, cascadeSteps(windows.count, deckArea.size, viewport.masterDeckOffset))
        let steps = split.steps(capped, fitting: orientation == .landscape ? deckArea.width : deckArea.height)
        var frames = cascade(windows, in: deckArea, steps: steps, offset: viewport.masterDeckOffset)
        frames[master] = masterFrame
        return frames
    }

    /// `windows`, front first, all one size in `area`, the front one at the bottom right of a cascade;
    /// each window behind it sits one offset further up and left, and those deeper than `steps` share
    /// the backmost slot.
    private static func cascade(_ windows: [WindowID], in area: CGRect, steps: Int, offset: CGSize) -> [WindowID: CGRect] {
        let size = CGSize(width: area.width - CGFloat(steps) * offset.width, height: area.height - CGFloat(steps) * offset.height)
        var frames: [WindowID: CGRect] = [:]
        for (depth, window) in windows.enumerated() {
            let back = CGFloat(steps - min(depth, steps))
            let origin = CGPoint(x: area.minX + back * offset.width, y: area.minY + back * offset.height)
            frames[window] = CGRect(origin: origin, size: size)
        }
        return frames
    }

    /// The offset steps of a cascade of `count` windows in an area of `size`; the cap keeps the total
    /// offset within a quarter of the area on each axis.
    fileprivate static func cascadeSteps(_ count: Int, _ size: CGSize, _ offset: CGSize) -> Int {
        min(count - 1, deckCap(size.width, offset.width), deckCap(size.height, offset.height))
    }

    /// The master's share of `usable` when it wants `wanted`: it gives way to the other side's
    /// minimum, but its own minimum wins.
    static func yieldingExtent(_ wanted: CGFloat, of usable: CGFloat, _ minimums: (master: CGFloat, other: CGFloat)) -> CGFloat {
        max(min(wanted, usable - minimums.other), minimums.master)
    }

    /// Neither side of the split gets less than a tenth of `usable`.
    static func heldExtent(_ extent: CGFloat, of usable: CGFloat) -> CGFloat {
        min(max(extent, 0.1 * usable), widestMasterShare * usable)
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
        let wanted = yieldingExtent(CGFloat(tile.ratio) * usable, of: usable, (minimumWidths[master] ?? 0, stackMinimum))
        let masterWidth = heldExtent(wanted, of: usable)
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
        let masterHeight = yieldingExtent(CGFloat(tile.ratio) * usable, of: usable, (masterMinimum, rowMinimums.reduce(0, +)))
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

/// How a master-deck tile with a deck divides `viewport` along the split, for the Solver and the edge drag.
struct MasterDeckSplit {
    /// The width (landscape) or height (portrait) the master and the deck area share.
    let usable: CGFloat
    /// The deck's largest learned minimum along the split, 0 with none.
    private let largest: CGFloat
    /// The master-deck offset along the split.
    private let step: CGFloat
    /// The offset steps the deck's minimum allows for, fixed at the ratio's split, before any minimum
    /// applies. The cascade takes no more than these, and fewer if the final deck area holds fewer.
    let steps: Int
    /// The master's own minimum and what the deck needs, along the split. Portrait minimums that do
    /// not all fit are zero.
    let minimums: (master: CGFloat, other: CGFloat)

    init(
        _ tile: Tile, _ viewport: Viewport, _ orientation: Orientation, minimumWidths: [WindowID: CGFloat],
        minimumHeights: [WindowID: CGFloat]
    ) {
        let area = viewport.frame, g = viewport.gap, offset = viewport.masterDeckOffset
        let isLandscape = orientation == .landscape
        let usable = (isLandscape ? area.width : area.height) - 3 * g
        let across = (isLandscape ? area.height : area.width) - 2 * g
        let deckAtRatio = usable - Solver.heldExtent(CGFloat(tile.ratio) * usable, of: usable)
        let size = isLandscape ? CGSize(width: deckAtRatio, height: across) : CGSize(width: across, height: deckAtRatio)
        let steps = Solver.cascadeSteps(tile.stack.count, size, offset)
        let learned = isLandscape ? minimumWidths : minimumHeights
        let largest = tile.stack.map { learned[$0] ?? 0 }.max() ?? 0
        let step = isLandscape ? offset.width : offset.height
        let deck = largest > 0 ? largest + CGFloat(steps) * step : 0
        let master = tile.master.flatMap { learned[$0] } ?? 0
        self.usable = usable
        self.largest = largest
        self.step = step
        self.steps = steps
        self.minimums = !isLandscape && master + deck > usable ? (0, 0) : (master, deck)
    }

    /// `count` steps, less those that would push a deck window under the largest minimum in a deck
    /// area `length` long on the split's axis. A minimum longer than the area changes nothing.
    func steps(_ count: Int, fitting length: CGFloat) -> Int {
        guard step > 0, largest > 0, largest <= length else { return count }
        return Int(min(CGFloat(count), ((length - largest) / step + 1e-6).rounded(.down)))
    }
}
