import CoreGraphics

/// What a `setFrame` read-back says about the height asked.
public enum HeightVerdict: Equatable, Sendable {
    /// The height is under the ask, within slack of it, or the origin missed.
    case fits
    /// The window's minimum height.
    case minimum(CGFloat)
    /// A height-over miss seen for the first time: write again before believing it.
    case retry
}

/// Judges each `setFrame` read-back for its height, after the width judge has called it a hit. One
/// read-back cannot tell a minimum height from a late or partly applied resize, so the first
/// answer over the ask is only a candidate; a second identical height to the same ask confirms it.
/// A changed answer to the same ask is noise and is dropped.
///
/// A height under the ask is fine (a terminal's cell grid). A minimum height never floats a window,
/// however tall; the Solver ignores minimums that do not fit.
///
/// A height up to `slack` over the ask is a fit, as for widths.
public struct HeightJudge: Sendable {
    private var candidates: [WindowID: (asked: CGRect, height: CGFloat)] = [:]
    private let slack: CGFloat

    public init(slack: CGFloat = 16) {
        self.slack = slack
    }

    public mutating func judge(_ wid: WindowID, asked: CGRect, got: CGRect) -> HeightVerdict {
        let candidate = candidates.removeValue(forKey: wid)
        guard isOriginHit(asked: asked, got: got), got.height > asked.height + slack else { return .fits }
        guard let candidate, isSameAsk(candidate.asked, asked) else {
            candidates[wid] = (asked, got.height)
            return .retry
        }
        return abs(candidate.height - got.height) <= 1 ? .minimum(got.height) : .fits
    }

    private func isSameAsk(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1 && abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
    }

    public mutating func forget(_ wid: WindowID) {
        candidates[wid] = nil
    }

    private func isOriginHit(asked: CGRect, got: CGRect) -> Bool {
        abs(got.minX - asked.minX) <= 1 && abs(got.minY - asked.minY) <= 1
    }
}
