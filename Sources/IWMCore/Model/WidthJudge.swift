import CoreGraphics

/// What a `setFrame` read-back says about the width asked.
public enum WidthVerdict: Equatable, Sendable {
    case hit
    /// The window's minimum width.
    case minimum(CGFloat)
    /// A width-only miss seen for the first time: write again before believing it.
    case retry
    case miss
}

/// Judges each `setFrame` read-back. One read-back cannot tell a minimum width from a late or partly
/// applied resize, so the first width-only miss is only a candidate; a second identical answer to the
/// same ask confirms it.
///
/// Only the origin and the width decide; the height may be anything, so a height miss never
/// floats a window.
///
/// A width up to `slack` over the ask is a hit: an app that rounds its width up to a step would
/// otherwise be learned as a minimum over ½ and pinned to full width, and within one gap it still fits
/// without overlapping its neighbour.
public struct WidthJudge: Sendable {
    private var candidates: [WindowID: (asked: CGRect, width: CGFloat)] = [:]
    private let slack: CGFloat

    public init(slack: CGFloat = 16) {
        self.slack = slack
    }

    public mutating func judge(_ wid: WindowID, asked: CGRect, got: CGRect) -> WidthVerdict {
        let candidate = candidates.removeValue(forKey: wid)
        if isOriginHit(asked: asked, got: got), (asked.width - 32)...(asked.width + 1) ~= got.width { return .hit }
        if isWithinSlack(asked: asked, got: got) { return .hit }
        guard isWidthOver(asked: asked, got: got) else { return .miss }
        guard let candidate, isSameAsk(candidate.asked, asked) else {
            candidates[wid] = (asked, got.width)
            return .retry
        }
        return abs(candidate.width - got.width) <= 1 ? .minimum(got.width) : .miss
    }

    private func isSameAsk(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1 && abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
    }

    public mutating func forget(_ wid: WindowID) {
        candidates[wid] = nil
    }

    private func isWithinSlack(asked: CGRect, got: CGRect) -> Bool {
        isWidthOver(asked: asked, got: got) && got.width <= asked.width + slack
    }

    private func isWidthOver(asked: CGRect, got: CGRect) -> Bool {
        isOriginHit(asked: asked, got: got) && got.width > asked.width + 1
    }

    private func isOriginHit(asked: CGRect, got: CGRect) -> Bool {
        abs(got.minX - asked.minX) <= 1 && abs(got.minY - asked.minY) <= 1
    }
}
