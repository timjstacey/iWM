/// Decides whether a described window is tiled or floats.
public struct Admission: Equatable, Sendable {
    public enum Decision: Equatable, Sendable {
        case manage
        case float(FloatReason)
    }

    public enum FloatReason: Equatable, Sendable {
        /// Bundle ID in `floatingApps`.
        case appException
        /// Role is not AXWindow (sheets, unknown).
        case notAWindow(role: String?)
        /// Subrole is not AXStandardWindow (floating, dialogs, nil).
        case subrole(String?)
        case noZoomButton
        /// Layer is not 0.
        case layer(Int)
    }

    /// Studio 3T goes here once its bundle ID is read.
    public static let knownFloatingApps: Set<String> = []

    public var floatingApps: Set<String>

    public init(floatingApps: Set<String> = Admission.knownFloatingApps) {
        self.floatingApps = floatingApps
    }

    /// The first failing check gives the reason. Full screen and minimised are states, not classes.
    public func decide(_ facts: WindowFacts, bundleID: String?) -> Decision {
        if let bundleID, floatingApps.contains(bundleID) { return .float(.appException) }
        if facts.role != "AXWindow" { return .float(.notAWindow(role: facts.role)) }
        if facts.subrole != "AXStandardWindow" { return .float(.subrole(facts.subrole)) }
        if !facts.hasZoomButton { return .float(.noZoomButton) }
        if facts.layer != 0 { return .float(.layer(facts.layer)) }
        return .manage
    }
}
