import CoreGraphics

/// Where the Controller wants a window.
public enum Target: Equatable, Sendable {
    /// Shown.
    case frame(CGRect)
    /// Parked: it keeps its strip size.
    case park(origin: CGPoint, size: CGSize)
}

/// One write to a window.
public enum WindowOp: Equatable, Sendable {
    /// Position, then size.
    case setFrame(WindowID, CGRect)
    /// `size` only when it must change.
    case park(WindowID, origin: CGPoint, size: CGSize?)
}

/// Turns targets into the writes that are still needed.
public enum FramePlan {
    /// Edges to whole points, so neighbouring gaps stay within 1 pt of the gap.
    public static func rounded(_ rect: CGRect) -> CGRect {
        let minX = rect.minX.rounded(.toNearestOrAwayFromZero), maxX = rect.maxX.rounded(.toNearestOrAwayFromZero)
        let minY = rect.minY.rounded(.toNearestOrAwayFromZero), maxY = rect.maxY.rounded(.toNearestOrAwayFromZero)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// The ops that bring `written` to `targets`: parks, then frames that shrink, then the rest.
    /// Each group is ordered by window. Windows without a target get no op.
    public static func plan(targets: [WindowID: Target], written: [WindowID: Target]) -> [WindowOp] {
        var parks: [WindowOp] = []
        var shrinking: [WindowOp] = []
        var rest: [WindowOp] = []
        for window in targets.keys.sorted() {
            guard let target = targets[window].map(normalised), written[window].map(normalised) != target else { continue }
            let old = written[window].map(normalised)
            switch target {
            case .park(let origin, let size):
                parks.append(.park(window, origin: origin, size: old.flatMap(self.size) == size ? nil : size))
            case .frame(let frame):
                let op = WindowOp.setFrame(window, frame)
                if let old = old.flatMap(self.size), area(frame.size) < area(old) {
                    shrinking.append(op)
                } else {
                    rest.append(op)
                }
            }
        }
        return parks + shrinking + rest
    }

    /// True when the app took the frame: origin within 1 pt, each side within [asked − 32, asked + 1],
    /// so a cell-grid snap counts and a larger minimum size does not.
    public static func isHit(asked: CGRect, got: CGRect) -> Bool {
        abs(got.minX - asked.minX) <= 1 && abs(got.minY - asked.minY) <= 1
            && (asked.width - 32)...(asked.width + 1) ~= got.width
            && (asked.height - 32)...(asked.height + 1) ~= got.height
    }

    private static func normalised(_ target: Target) -> Target {
        switch target {
        case .frame(let frame): return .frame(rounded(frame))
        case .park(let origin, let size):
            return .park(origin: CGPoint(x: origin.x.rounded(.toNearestOrAwayFromZero),
                                         y: origin.y.rounded(.toNearestOrAwayFromZero)), size: size)
        }
    }

    private static func size(_ target: Target) -> CGSize {
        switch target {
        case .frame(let frame): return frame.size
        case .park(_, let size): return size
        }
    }

    private static func area(_ size: CGSize) -> CGFloat { size.width * size.height }
}
