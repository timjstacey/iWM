/// What a failed tile write should do to its window.
public enum WriteErrorVerdict: Equatable, Sendable {
    /// A first failure: write again before believing it.
    case retry
    /// A second failure: the window cannot be positioned.
    case float
    case ignore
}

/// Judges each AX error from a tile write. One failure may be a blip, so the first is only retried;
/// a second on the same window floats it, or the window would stay tiled and fail every rewrite.
///
/// A window already judged is ignored. So is every error but the three that say this window refuses
/// the write: `failure`, `illegalArgument` and `attributeUnsupported`. The rest say the app is slow
/// (`cannotComplete`, which `FrameWriter` already retries), the window is gone (`invalidUIElement`) or
/// iWM lost access (`apiDisabled`); none says the window cannot be positioned, and none is counted.
public struct WriteErrorJudge: Sendable {
    private static let refusals: Set<Int32> = [
        -25200, // kAXErrorFailure
        -25201, // kAXErrorIllegalArgument
        -25205, // kAXErrorAttributeUnsupported
    ]

    private var failures: Set<WindowID> = []

    public init() {}

    public mutating func judge(_ wid: WindowID, error: Int32, isJudged: Bool) -> WriteErrorVerdict {
        guard !isJudged, Self.refusals.contains(error) else { return .ignore }
        guard failures.insert(wid).inserted else { return .float }
        return .retry
    }

    public mutating func forget(_ wid: WindowID) {
        failures.remove(wid)
    }
}
