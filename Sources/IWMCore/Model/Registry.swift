import CoreGraphics

/// One call on `Workspaces`; the Registry emits these as the diff of placements and topology.
public enum LayoutIntent: Equatable, Sendable {
    case insert(WindowID, into: SpaceKey)
    case remove(WindowID)
    case setActiveSpace(UInt64, on: String)
    case removeSpace(SpaceKey)
    /// `new` takes `old`'s place (a tab handover).
    case replace(WindowID, with: WindowID)
    /// Like `insert`, but at the bottom of the stack, leaving the focus alone.
    case append(WindowID, into: SpaceKey)
}

extension Workspaces {
    /// Applies the intents in order.
    public mutating func apply(_ intents: [LayoutIntent]) {
        for intent in intents {
            switch intent {
            case .insert(let window, let key): insert(window, into: key)
            case .remove(let window): remove(window)
            case .setActiveSpace(let space, let display): setActiveSpace(space, on: display)
            case .removeSpace(let key): removeSpace(key)
            case .replace(let old, let new): replace(old, with: new)
            case .append(let window, let key): append(window, into: key)
            }
        }
    }
}

public struct AppRecord: Equatable, Sendable {
    public var bundleID: String?
    public var name: String?
    public var isHidden: Bool
}

public struct WindowRecord: Equatable, Sendable {
    public let id: WindowID
    public var pid: Int32
    /// The last Space SkyLight reported; kept while carried.
    public var space: UInt64?
    /// After 1326, until the next 1325.
    public var isCarried: Bool
    /// Nil until described.
    public var facts: WindowFacts?
    public var decision: Admission.Decision?
    public var isMinimised: Bool
    /// After 816, until 815.
    public var isOrderedOut: Bool
    /// A background tab: 816, then 1326 for its own Space. Until the next 1325.
    public var isTabHidden: Bool
    /// The first layout write missed; the window floats for good.
    public var isResizeRefused: Bool
    /// The user floated it (Meh+T); it has no tile and keeps its frame. Only a second toggle clears it.
    public var isUserFloated: Bool = false
    public var title: String?
    public var frame: CGRect?
    /// The tile the emitted intents put it in.
    public var placement: SpaceKey?
}

/// Every known window, app and display, and the layout intents their changes imply.
public struct Registry: Equatable, Sendable {
    public private(set) var windows: [WindowID: WindowRecord] = [:]
    public private(set) var apps: [Int32: AppRecord] = [:]
    public private(set) var displays: [DisplaySpaces] = []
    public private(set) var focused: WindowID?
    public private(set) var frontApp: Int32?

    private var admission: Admission
    private var tombstones: Set<WindowID> = []

    public init(admission: Admission = Admission()) {
        self.admission = admission
    }

    /// Whether a window of the front app is known while the focus is nil or on another app's window: the
    /// app's own focused window may not have changed, so AX will not report it and it must be read.
    public func needsFocusRead(_ wid: WindowID) -> Bool {
        guard let pid = windows[wid]?.pid, pid == frontApp else { return false }
        guard let focused else { return true }
        return windows[focused]?.pid != pid
    }

    /// The display and Space for a Space ID, if the topology has it.
    public func spaceKey(for space: UInt64) -> SpaceKey? {
        displays.first { $0.spaces.contains(space) }.map { SpaceKey(display: $0.display, space: space) }
    }

    /// Updates the model and returns the intents that bring a `Workspaces` in line.
    public mutating func apply(_ event: WindowEvent) -> [LayoutIntent] {
        // `.appeared` comes only from a live AX element, so it lifts the tombstone: an app can close a
        // window and reopen it with the same id (issue 11). Late Space events stay ignored.
        if case .appeared(let window, _, _) = event { tombstones.remove(window) }
        if let window = event.window, tombstones.contains(window) { return [] }
        let before = Snapshot(placements: placements(), displays: displays)
        update(for: event)
        refreshPlacements()
        return intents(from: before)
    }

    // MARK: Events

    private mutating func update(for event: WindowEvent) {
        switch event {
        case .appeared(let window, let pid, let space): appeared(window, pid: pid, space: space)
        case .joinedSpace(let window, let pid, let space): joinedSpace(window, pid: pid, space: space)
        case .leftSpace(let window, let space): leftSpace(window, space: space)
        case .gone(let window): remove(window)
        case .described(let window, let facts): described(window, facts)
        case .moved(let window, let frame), .resized(let window, let frame): moved(window, frame: frame)
        case .focused(let window): if windows[window] != nil { focused = window }
        case .titleChanged(let window, let title): windows[window]?.title = title
        case .minimised(let window): windows[window]?.isMinimised = true
        case .restored(let window): restored(window)
        case .orderedOut(let window): windows[window]?.isOrderedOut = true
        case .orderedIn(let window): orderedIn(window)
        case .resizeRefused(let window): resizeRefused(window)
        case .floatToggled(let window): floatToggled(window)
        case .appLaunched(let pid, let bundleID, let name): appLaunched(pid, bundleID: bundleID, name: name)
        case .appTerminated(let pid): appTerminated(pid)
        case .appActivated(let pid): frontApp = pid
        case .appHidden(let pid): apps[pid]?.isHidden = true
        case .appShown(let pid): apps[pid]?.isHidden = false
        case .floatingAppsChanged(let bundleIDs): floatingAppsChanged(bundleIDs)
        case .spacesRead(let topology): displays = topology
        case .activeSpaceChanged(let display, let space): activeSpaceChanged(display: display, space: space)
        case .transitionBegan, .transitionEnded, .displayReconfigurationBegan, .displayReconfigurationEnded: break
        }
    }

    private mutating func create(_ window: WindowID, pid: Int32, space: UInt64?) {
        windows[window] = WindowRecord(
            id: window, pid: pid, space: space, isCarried: false, isMinimised: false,
            isOrderedOut: false, isTabHidden: false, isResizeRefused: false)
    }

    private mutating func appeared(_ window: WindowID, pid: Int32, space: UInt64?) {
        guard windows[window] != nil else { return create(window, pid: pid, space: space) }
        if let space { windows[window]?.space = space }
    }

    private mutating func joinedSpace(_ window: WindowID, pid: Int32?, space: UInt64) {
        if windows[window] == nil {
            guard let pid else { return }
            create(window, pid: pid, space: space)
        }
        windows[window]?.space = space
        windows[window]?.isCarried = false
        windows[window]?.isTabHidden = false
        windows[window]?.isOrderedOut = false
    }

    private mutating func restored(_ window: WindowID) {
        windows[window]?.isMinimised = false
        windows[window]?.isOrderedOut = false
    }

    /// A window on All Desktops is never carried. A 1326 for the window's own Space marks a carry, or a hidden tab when the window was ordered
    /// out first; any other is the old-after-new order of Mission Control.
    private mutating func leftSpace(_ window: WindowID, space: UInt64) {
        guard let record = windows[window], record.space == space, record.decision != .float(.allSpaces) else { return }
        if record.isOrderedOut {
            windows[window]?.isTabHidden = true
            return
        }
        windows[window]?.isCarried = true
    }

    private mutating func orderedIn(_ window: WindowID) {
        windows[window]?.isOrderedOut = false
        windows[window]?.isTabHidden = false
        windows[window]?.isMinimised = false
    }

    private mutating func resizeRefused(_ window: WindowID) {
        guard windows[window] != nil else { return }
        windows[window]?.isResizeRefused = true
        windows[window]?.decision = .float(.resizeRefused)
    }

    /// Flips the flag of a window admission manages and that is in a tile or already user-floated;
    /// any other window (native full screen, minimised, not managed) is left alone.
    private mutating func floatToggled(_ window: WindowID) {
        guard let record = windows[window], record.decision == .manage,
            record.placement != nil || record.isUserFloated
        else { return }
        windows[window]?.isUserFloated.toggle()
    }

    private mutating func remove(_ window: WindowID) {
        windows[window] = nil
        tombstones.insert(window)
        if focused == window { focused = nil }
    }

    private mutating func described(_ window: WindowID, _ facts: WindowFacts) {
        guard var record = windows[window] else { return }
        record.facts = facts
        record.title = facts.title
        record.frame = facts.frame
        record.isMinimised = facts.isMinimised
        windows[window] = record
        redecide(window)
    }

    private mutating func moved(_ window: WindowID, frame: CGRect?) {
        guard let frame else { return }
        windows[window]?.frame = frame
    }

    private mutating func appLaunched(_ pid: Int32, bundleID: String?, name: String?) {
        let isHidden = apps[pid]?.isHidden ?? false
        apps[pid] = AppRecord(bundleID: bundleID, name: name, isHidden: isHidden)
        for window in windows.values where window.pid == pid { redecide(window.id) }
    }

    private mutating func appTerminated(_ pid: Int32) {
        for window in windows.values where window.pid == pid { remove(window.id) }
        apps[pid] = nil
        if frontApp == pid { frontApp = nil }
    }

    /// Newly listed apps' windows float; a removed app's windows go back to the admission checks.
    /// Resize-refused windows float for good, and the user-float flag is not touched.
    private mutating func floatingAppsChanged(_ bundleIDs: Set<String>) {
        admission.floatingApps = bundleIDs
        for record in windows.values where !record.isResizeRefused {
            guard let facts = record.facts else { continue }
            let app = apps[record.pid]
            if admission.isFloatingApp(app?.bundleID) {
                windows[record.id]?.decision = .float(.appException)
                continue
            }
            if record.decision == .float(.appException) {
                redecide(record.id)
            }
        }
    }

    /// True when the window floats as an app exception but its app is no longer listed, so it awaits a stable read.
    public func isUnlistedAppException(_ wid: WindowID) -> Bool {
        guard let record = windows[wid], record.decision == .float(.appException) else { return false }
        return !admission.isFloatingApp(apps[record.pid]?.bundleID)
    }

    private mutating func activeSpaceChanged(display: String, space: UInt64) {
        guard let index = displays.firstIndex(where: { $0.display == display }) else { return }
        displays[index].current = space
    }

    /// Decides when there is no decision yet, or when the read is not from a minimised or hidden window.
    private mutating func redecide(_ window: WindowID) {
        guard let record = windows[window], let facts = record.facts, !record.isResizeRefused else { return }
        let app = apps[record.pid]
        let isStable = !record.isMinimised && app?.isHidden != true
        guard record.decision == nil || isStable else { return }
        windows[window]?.decision = admission.decide(facts, bundleID: app?.bundleID)
    }

    // MARK: Placement

    private mutating func refreshPlacements() {
        let placed = windows.mapValues { placement(of: $0) }
        for (window, key) in placed { windows[window]?.placement = key }
    }

    private func placement(of record: WindowRecord) -> SpaceKey? {
        if record.isTabHidden || record.isUserFloated { return nil }
        if record.isCarried { return record.placement }
        guard record.decision == .manage, !record.isMinimised, record.facts?.isFullScreen == false,
            let space = record.space, let key = spaceKey(for: space),
            displays.first(where: { $0.display == key.display })?.fullScreen.contains(space) == false
        else { return nil }
        return key
    }

    // MARK: Floating borders

    /// The floating standard app windows that are visible on an active Space: they get a border.
    /// Dialogs, sheets, panels and other non-standard floats never do.
    public var floatingBordered: Set<WindowID> {
        Set(windows.values.filter(isFloatingBordered).map(\.id))
    }

    /// The window exists, is a standard window and floats as an app window, visible or not.
    public func floatsAsStandardApp(_ wid: WindowID) -> Bool {
        guard let record = windows[wid], let facts = record.facts else { return false }
        return isStandard(facts) && floatsAsApp(record)
    }

    private func isFloatingBordered(_ record: WindowRecord) -> Bool {
        guard let facts = record.facts, isStandard(facts), floatsAsApp(record), isVisible(record, facts: facts)
        else { return false }
        return true
    }

    private func isStandard(_ facts: WindowFacts) -> Bool {
        facts.role == "AXWindow" && facts.subrole == "AXStandardWindow" && facts.layer == 0
    }

    private func floatsAsApp(_ record: WindowRecord) -> Bool {
        switch record.decision {
        case .manage?: return record.isUserFloated
        case .float(.appException)?, .float(.noZoomButton)?, .float(.resizeRefused)?, .float(.allSpaces)?:
            return true
        default: return false
        }
    }

    private func isVisible(_ record: WindowRecord, facts: WindowFacts) -> Bool {
        guard !facts.isFullScreen, !record.isMinimised, !record.isOrderedOut, !record.isTabHidden,
            !record.isCarried, apps[record.pid]?.isHidden != true, let space = record.space
        else { return false }
        if record.decision == .float(.allSpaces) { return isDisplayShowingWindows(holding: space) }
        return displays.contains { $0.current == space && !$0.fullScreen.contains(space) && $0.spaces.contains(space) }
    }

    /// The display holding `space` has a current Space that is not full screen.
    private func isDisplayShowingWindows(holding space: UInt64) -> Bool {
        guard let display = displays.first(where: { $0.spaces.contains(space) }) else { return false }
        return !display.fullScreen.contains(display.current)
    }

    // MARK: Intents

    private struct Snapshot {
        let placements: [WindowID: SpaceKey]
        let displays: [DisplaySpaces]
    }

    private func placements() -> [WindowID: SpaceKey] {
        windows.compactMapValues(\.placement)
    }

    /// Removes, removed Spaces, active Spaces, inserts, in that order.
    private func intents(from before: Snapshot) -> [LayoutIntent] {
        let after = placements()
        let moved = Set(before.placements.keys).union(after.keys).filter { before.placements[$0] != after[$0] }.sorted()
        var result: [LayoutIntent] = moved.filter { before.placements[$0] != nil }.map { .remove($0) }
        result += removedSpaces(from: before.displays).map { .removeSpace($0) }
        result += activeSpaces(from: before.displays).map { .setActiveSpace($0.current, on: $0.display) }
        result += moved.compactMap { wid in after[wid].map { .insert(wid, into: $0) } }
        return result
    }

    private func removedSpaces(from old: [DisplaySpaces]) -> [SpaceKey] {
        let current = Set(displays.flatMap { display in display.spaces.map { SpaceKey(display: display.display, space: $0) } })
        return old.flatMap { display in display.spaces.map { SpaceKey(display: display.display, space: $0) } }
            .filter { !current.contains($0) }
    }

    private func activeSpaces(from old: [DisplaySpaces]) -> [DisplaySpaces] {
        let previous = Dictionary(old.map { ($0.display, $0.current) }, uniquingKeysWith: { first, _ in first })
        return displays.filter { previous[$0.display] != $0.current }
    }

    // MARK: Dump

    /// The topology with its windows, for the menu and the log.
    public func dump(displayNames: [String: String] = [:]) -> String {
        var lines: [String] = []
        for display in displays {
            lines.append(displayNames[display.display] ?? display.display)
            for (index, space) in display.spaces.enumerated() {
                lines.append(spaceLine(display, index: index, space: space))
                lines += windowLines(on: space)
            }
        }
        let unknown = windows.values.filter { record in
            guard let space = record.space else { return true }
            return spaceKey(for: space) == nil
        }
        if !unknown.isEmpty {
            lines.append("Unknown Space")
            lines += unknown.sorted { $0.id < $1.id }.map(windowLine)
        }
        return lines.joined(separator: "\n")
    }

    private func spaceLine(_ display: DisplaySpaces, index: Int, space: UInt64) -> String {
        var line = "  Space \(index + 1) (\(space))"
        if display.current == space { line += " active" }
        if display.fullScreen.contains(space) { line += " full screen" }
        return line
    }

    private func windowLines(on space: UInt64) -> [String] {
        windows.values.filter { $0.space == space }.sorted { $0.id < $1.id }.map(windowLine)
    }

    private func windowLine(_ record: WindowRecord) -> String {
        let app = apps[record.pid]
        var line = "    \(record.id.raw) \(appLabel(app, pid: record.pid)) \(decisionText(record.decision, isUserFloated: record.isUserFloated))"
        if record.isMinimised { line += " minimised" }
        if record.isTabHidden { line += " hidden tab" }
        if record.isCarried { line += " carried" }
        return line + " \"\(record.title ?? "")\""
    }

    /// `Name (bundle.id)`, the name alone, the ID alone, or `pid N`.
    private func appLabel(_ app: AppRecord?, pid: Int32) -> String {
        switch (app?.name, app?.bundleID) {
        case (let name?, let bundleID?): return "\(name) (\(bundleID))"
        case (let name?, nil): return name
        case (nil, let bundleID?): return bundleID
        case (nil, nil): return "pid \(pid)"
        }
    }

    private func decisionText(_ decision: Admission.Decision?, isUserFloated: Bool) -> String {
        switch decision {
        case nil: return "undescribed"
        case .manage?: return isUserFloated ? "floating (user)" : "managed"
        case .float(let reason)?: return "floating (\(reasonText(reason)))"
        }
    }

    private func reasonText(_ reason: Admission.FloatReason) -> String {
        switch reason {
        case .appException: return "app exception"
        case .notAWindow(let role): return "role \(role ?? "-")"
        case .subrole(let subrole): return "subrole \(subrole ?? "-")"
        case .noZoomButton: return "no zoom button"
        case .layer(let layer): return "layer \(layer)"
        case .allSpaces: return "all Spaces"
        case .resizeRefused: return "resize refused"
        }
    }
}

private extension WindowEvent {
    /// The window an event names, for the tombstone check.
    var window: WindowID? {
        switch self {
        case .appeared(let window, _, _), .joinedSpace(let window, _, _), .leftSpace(let window, _),
            .gone(let window), .described(let window, _), .moved(let window, _), .resized(let window, _),
            .focused(let window), .titleChanged(let window, _), .minimised(let window), .restored(let window),
            .orderedOut(let window), .orderedIn(let window), .resizeRefused(let window), .floatToggled(let window):
            return window
        default:
            return nil
        }
    }
}
