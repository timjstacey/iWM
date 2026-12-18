import CoreGraphics

/// The frames between two tile frames, for animated writes.
public enum Tween {
    /// Ease-out cubic of a time fraction, clamped to 0...1.
    public static func easeOutCubic(_ t: Double) -> Double {
        let clamped = min(max(t, 0), 1)
        let inverse = 1 - clamped
        return 1 - inverse * inverse * inverse
    }

    /// The frame `progress` (a linear time fraction, 0...1) of the way from `from` to `to`, eased and
    /// rounded to whole points. At 1 it is `to` exactly.
    public static func frame(from: CGRect, to: CGRect, progress: Double) -> CGRect {
        if progress >= 1 { return to }
        let eased = CGFloat(easeOutCubic(progress))
        let rect = CGRect(
            x: lerp(from.minX, to.minX, eased), y: lerp(from.minY, to.minY, eased),
            width: lerp(from.width, to.width, eased), height: lerp(from.height, to.height, eased))
        return FramePlan.rounded(rect)
    }

    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        a + (b - a) * t
    }
}
