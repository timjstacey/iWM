import CoreGraphics

/// When a border hides during a mouse drag, and when a move event is a real move.
public enum DragBorders {
    /// True when the window's border hides while the button is down.
    public static func hides(mode: BorderDragMode, isDragged: Bool) -> Bool {
        switch mode {
        case .hide: return true
        case .neighbours: return isDragged
        case .follow: return false
        }
    }

    /// False when `bounds` is within half a point of `known` on every edge: a click can make a window
    /// send a move event without moving. True when nothing is known.
    public static func isChange(bounds: CGRect, known: CGRect?) -> Bool {
        guard let known else { return true }
        let tolerance: CGFloat = 0.5
        return abs(bounds.minX - known.minX) > tolerance || abs(bounds.minY - known.minY) > tolerance
            || abs(bounds.width - known.width) > tolerance || abs(bounds.height - known.height) > tolerance
    }
}
