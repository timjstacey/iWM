import CoreGraphics

/// Which side of the viewport a parked column is on.
public enum Side: Equatable, Sendable {
    case left, right
}

/// A window outside the viewport: it keeps the size it has in the strip.
public struct ParkedWindow: Equatable, Sendable {
    public var size: CGSize
    public var side: Side

    public init(size: CGSize, side: Side) {
        self.size = size
        self.side = side
    }
}

/// Every window of a strip is in exactly one of `frames` (shown) and `parked`.
public struct Layout: Equatable, Sendable {
    public var frames: [WindowID: CGRect]
    public var parked: [WindowID: ParkedWindow]
}

public enum Solver {
    /// Columns fully inside the viewport get frames; every other column is parked.
    public static func solve(_ strip: Strip, in viewport: Viewport) -> Layout {
        var layout = Layout(frames: [:], parked: [:])
        let area = viewport.frame
        let tolerance: CGFloat = 0.001
        for (index, column) in strip.columns.enumerated() {
            let frame = CGRect(
                x: area.minX + strip.columnX(at: index, in: viewport) - strip.viewOffset,
                y: area.minY + viewport.gap,
                width: strip.columnWidth(at: index, in: viewport),
                height: area.height - 2 * viewport.gap)
            let shown = frame.minX >= area.minX - tolerance && frame.maxX <= area.maxX + tolerance
                && frame.minY >= area.minY - tolerance && frame.maxY <= area.maxY + tolerance
            let parked = ParkedWindow(size: frame.size, side: frame.midX < area.midX ? .left : .right)
            for window in column.windows {
                if shown { layout.frames[window] = frame } else { layout.parked[window] = parked }
            }
        }
        return layout
    }
}
