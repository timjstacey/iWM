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
        /// The window is assigned to All Desktops.
        case allSpaces
        /// Subrole is not AXStandardWindow (floating, dialogs, nil).
        case subrole(String?)
        case noZoomButton
        /// Layer is not 0.
        case layer(Int)
        /// The first layout write missed even after the retry.
        case resizeRefused
    }

    /// Apps whose windows always float, by bundle ID: apps that turned out to misbehave when tiled.
    /// System Settings keeps a fixed width and does not take a stack slot (user decision 2026-12-14).
    /// Calculator has a fixed size (issue 14).
    public static let knownFloatingApps: Set<String> = ["com.apple.systempreferences", "com.apple.calculator"]

    /// Matched ignoring case.
    public var floatingApps: Set<String> {
        didSet { lowercased = Set(floatingApps.map { $0.lowercased() }) }
    }
    private var lowercased: Set<String>

    public init(floatingApps: Set<String> = Admission.knownFloatingApps) {
        self.floatingApps = floatingApps
        lowercased = Set(floatingApps.map { $0.lowercased() })
    }

    public func isFloatingApp(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return lowercased.contains(bundleID.lowercased())
    }

    /// The first failing check gives the reason. Full screen and minimised are states, not classes.
    public func decide(_ facts: WindowFacts, bundleID: String?) -> Decision {
        if isFloatingApp(bundleID) { return .float(.appException) }
        if facts.role != "AXWindow" { return .float(.notAWindow(role: facts.role)) }
        if facts.isOnAllSpaces { return .float(.allSpaces) }
        if facts.subrole != "AXStandardWindow" { return .float(.subrole(facts.subrole)) }
        if !facts.hasZoomButton { return .float(.noZoomButton) }
        if facts.layer != 0 { return .float(.layer(facts.layer)) }
        return .manage
    }
}
