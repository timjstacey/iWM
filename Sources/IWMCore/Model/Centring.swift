import CoreGraphics

/// Which windows to centre after one event: those that have just become floating windows.
public enum Centring {
    /// The windows whose record changed between `before` and `after` so that they float and are
    /// standard windows, sorted by ID. A `fresh` window centres when its first decision is an app float.
    public static func windows(before: [WindowID: WindowRecord], after: Registry, fresh: Set<WindowID>) -> [WindowID] {
        after.windows.values
            .filter { shouldCentre($0, before: before[$0.id], isFresh: fresh.contains($0.id)) }
            .map(\.id)
            .sorted()
    }

    private static func shouldCentre(_ record: WindowRecord, before: WindowRecord?, isFresh: Bool) -> Bool {
        guard let facts = record.facts, isStandard(facts) else { return false }
        if record.isUserFloated && before?.isUserFloated != true { return true }
        if record.decision == .float(.resizeRefused) && before?.decision != record.decision { return true }
        if before?.decision == .manage, before?.isUserFloated == false, record.decision == .float(.appException) { return true }
        guard isFresh, before?.decision == nil, let decision = record.decision else { return false }
        switch decision {
        case .float(.appException), .float(.noZoomButton), .float(.allSpaces): return true
        default: return false
        }
    }

    private static func isStandard(_ facts: WindowFacts) -> Bool {
        facts.role == "AXWindow" && facts.subrole == "AXStandardWindow" && facts.layer == 0
    }
}
