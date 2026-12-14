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
        _ tile: Tile, in viewport: Viewport, orientation: Orientation, minimumWidths: [WindowID: CGFloat] = [:]
    ) -> Layout {
        var layout = Layout(frames: [:], fullScreen: tile.fullScreen)
        guard let master = tile.master else { return layout }
        let whole = viewport.frame.insetBy(dx: viewport.gap, dy: viewport.gap)
        layout.frames[master] = whole
        if !tile.stack.isEmpty {
            switch orientation {
            case .landscape: layout.frames = landscape(tile, master, viewport, minimumWidths)
            case .portrait: layout.frames = portrait(tile, master, viewport)
            }
        }
        if let fullScreen = tile.fullScreen { layout.frames[fullScreen] = whole }
        return layout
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
    /// own minimum wins. Neither side gets less than a tenth of the usable width.
    private static func landscape(
        _ tile: Tile, _ master: WindowID, _ viewport: Viewport, _ minimumWidths: [WindowID: CGFloat]
    ) -> [WindowID: CGRect] {
        let area = viewport.frame, g = viewport.gap
        let usable = area.width - 3 * g
        let stackMinimum = tile.stack.map { minimumWidths[$0] ?? 0 }.max() ?? 0
        let wanted = max(min(CGFloat(tile.ratio) * usable, usable - stackMinimum), minimumWidths[master] ?? 0)
        let masterWidth = min(max(wanted, 0.1 * usable), widestMasterShare * usable)
        let stackX = area.minX + g + masterWidth + g
        var frames = [master: CGRect(x: area.minX + g, y: area.minY + g, width: masterWidth, height: area.height - 2 * g)]
        let heights = tile.weights.map { CGFloat($0) * (area.height - CGFloat(tile.stack.count + 1) * g) }
        stackRows(tile.stack, heights, x: stackX, width: area.maxX - g - stackX, top: area.minY + g, gap: g, into: &frames)
        return frames
    }

    /// Master row above the stack rows, all full width.
    private static func portrait(_ tile: Tile, _ master: WindowID, _ viewport: Viewport) -> [WindowID: CGRect] {
        let area = viewport.frame, g = viewport.gap
        let usable = area.height - CGFloat(tile.stack.count + 2) * g
        let masterHeight = CGFloat(tile.ratio) * usable
        let width = area.width - 2 * g
        var frames = [master: CGRect(x: area.minX + g, y: area.minY + g, width: width, height: masterHeight)]
        let heights = tile.weights.map { CGFloat($0 * (1 - tile.ratio)) * usable }
        stackRows(tile.stack, heights, x: area.minX + g, width: width, top: area.minY + 2 * g + masterHeight, gap: g, into: &frames)
        return frames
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
