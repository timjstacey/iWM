import AppKit
import ApplicationServices
import IWMCore

/// Turns raw signals into `WindowEvent`s, feeds them to the Registry and Settle, logs the intents and
/// hands them, and focus changes, to the Controller. Writes no window frames.
@MainActor final class Tracker {
    private struct TrackedWindow {
        let pid: Int32
        let element: AXUIElement
    }

    private let skyLight: SkyLight?
    private let queues: AXQueues
    private(set) var registry = Registry()
    weak var controller: Controller?
    private var settle = Settle()
    private var windows: [WindowID: TrackedWindow] = [:]
    private var titleTasks: [WindowID: Task<Void, Never>] = [:]
    /// The extra describe after a Space event that decides `isOnAllSpaces`, per window.
    private var allSpacesTasks: [WindowID: Task<Void, Never>] = [:]
    private static let allSpacesReadDelay = Duration.milliseconds(300)
    private var settleTask: Task<Void, Never>?
    private var displaysDisagree = false
    private var disagreeLogged = false
    private var missLogged: Set<WindowID> = []
    private var unreadLogged: Set<WindowID> = []
    private var subscribed: Set<WindowID> = []
    /// Windows that may be centred: they came from an AX created event, or from an app that was not
    /// running when the Tracker started.
    private var fresh: Set<WindowID> = []
    /// The managed apps running when `start()` began; their windows already open are left where they are.
    private var startupPids: Set<Int32> = []
    /// Counts activations, so a focused-window read that comes back after a later one is dropped.
    private var activationGeneration = 0
    /// Counts focused-window observations, so a read that started before a newer one is dropped.
    private var focusGeneration = 0
    /// The apps with a focused-window read loop running.
    private var focusLoops: Set<Int32> = []
    private(set) var isStarted = false

    private lazy var observer = AppObserver(skyLight: skyLight) { [weak self] in self?.handle($0) }

    private static let titleDebounce: Duration = .milliseconds(150)
    private static let unreadableRetryDelay: Duration = .milliseconds(200)
    private static let focusReadDelays: [Duration] = [0, 100, 200, 400, 800].map { .milliseconds($0) }
    private static let focusReadDeadline: Duration = .seconds(1)
    private static let lateElementDelay: Duration = .milliseconds(50)

    init(skyLight: SkyLight?, queues: AXQueues) {
        self.skyLight = skyLight
        self.queues = queues
    }

    /// Registers the sources, then reads the Spaces, the running apps and their windows.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        startupPids = Set(NSWorkspace.shared.runningApplications.map(\.processIdentifier))
        observer.start()
        refreshTopology()
        for app in NSWorkspace.shared.runningApplications where AppObserver.isManaged(app) { enumerate(app) }
        seedFromWindowServer()
        attachWindowsOnCurrentSpaces()
        if let front = NSWorkspace.shared.frontmostApplication, AppObserver.isManaged(front) {
            activated(front.processIdentifier)
        }
        log("tracker started: \(registry.apps.count) apps, \(registry.windows.count) windows")
    }

    func dump() -> String {
        let names = displayNames()
        return [registry.dump(displayNames: names), controller?.dumpTiles(displayNames: names)]
            .compactMap { $0 }.joined(separator: "\n")
    }

    /// The AX element of a tracked window.
    func element(of wid: WindowID) -> AXUIElement? {
        windows[wid]?.element
    }

    /// When Settle will next be quiet (no Space transition or display change open); nil if it is now.
    func nextQuietCheck(at time: Double) -> Double? {
        settle.nextCheck(at: time)
    }

    /// The app came to the front: its activation, then its focused window. AX sends no focused-window
    /// change when the app's own focused window stays the same, so without the read the Registry's
    /// focus would stay on the previous app's window (or nil after launch). The read runs on the
    /// app's queue; its result is dropped when a later activation came meanwhile.
    private func activated(_ pid: Int32) {
        feed(.appActivated(pid: pid))
        activationGeneration += 1
        let generation = activationGeneration
        let focusAtStart = focusGeneration
        queues.readFocusedWindow(pid: pid) { [weak self] wid in
            guard let self else { return }
            if generation == activationGeneration, focusAtStart == focusGeneration {
                focusObserved(wid)
                if let wid { feed(.focused(wid)) }
            }
            ensureFocus(pid)
        }
    }

    /// Whether the app is frontmost and a window of it is known while macOS focus is not on the app.
    private func needsFocusRead(_ pid: Int32) -> Bool {
        isFrontmost(pid) && registry.windows.keys.contains { registry.windows[$0]?.pid == pid && registry.needsFocusRead($0) }
    }

    /// Reads the front app's focused window at growing delays until a known window of it answers, or
    /// the state no longer calls for it: the app may be slow to name its new window.
    private func ensureFocus(_ pid: Int32) {
        guard needsFocusRead(pid), !focusLoops.contains(pid) else { return }
        focusLoops.insert(pid)
        log("app \(pid) is frontmost with focus elsewhere, reading its focused window")
        Task {
            defer { focusLoops.remove(pid) }
            var previous = Duration.zero
            for delay in Self.focusReadDelays {
                try? await Task.sleep(for: delay - previous)
                previous = delay
                guard needsFocusRead(pid) else { return }
                let focusAtStart = focusGeneration
                let clock = ContinuousClock()
                let started = clock.now
                let wid = await readFocusedWindow(pid)
                let elapsed = clock.now - started
                if elapsed > Self.focusReadDeadline {
                    log("focused-window read of app \(pid) took \(elapsed), giving up")
                    return
                }
                guard needsFocusRead(pid) else { return }
                guard focusAtStart == focusGeneration else { continue }
                guard let wid, registry.windows[wid]?.pid == pid else { continue }
                focusObserved(wid)
                feed(.focused(wid))
                return
            }
            log("gave up reading the focused window of app \(pid)")
        }
    }

    private func readFocusedWindow(_ pid: Int32) async -> WindowID? {
        await withCheckedContinuation { continuation in
            queues.readFocusedWindow(pid: pid) { continuation.resume(returning: $0) }
        }
    }

    private func isFrontmost(_ pid: Int32) -> Bool {
        pid == NSWorkspace.shared.frontmostApplication?.processIdentifier
    }

    /// Reports the window macOS has focused (nil when none) to the Controller.
    private func focusObserved(_ wid: WindowID?) {
        focusGeneration += 1
        controller?.macFocusChanged(wid)
    }

    /// An event from the Controller (the first-resize rule).
    func apply(_ event: WindowEvent) {
        feed(event)
    }

    // MARK: Startup

    private func enumerate(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        launch(app)
        if app.isHidden { feed(.appHidden(pid: pid)) }
        observer.observe(app)
    }

    /// Watches the windows tracked before the observer existed, then enumerates the app's windows.
    private func observerReady(_ pid: Int32) {
        for tracked in windows.values where tracked.pid == pid { observer.watch(tracked.element, pid: pid) }
        enumerateWindows(of: pid)
    }

    /// Tracks the app's current `kAXWindows`; runs once its observer is installed.
    private func enumerateWindows(of pid: Int32) {
        for element in AXWindow.windows(of: pid) {
            guard let wid = AXWindow.windowID(element) else { continue }
            appear(wid, pid: pid, element: element)
        }
    }

    private func launch(_ app: NSRunningApplication) {
        feed(.appLaunched(pid: app.processIdentifier, bundleID: app.bundleIdentifier, name: app.localizedName))
    }

    // MARK: Signals

    private func handle(_ signal: RawSignal) {
        switch signal {
        case .skyLight(let signal): handle(signal)
        case .ax(let kind, let pid, let element): handle(kind, pid: pid, element: element)
        case .appLaunched(let app): launchAndObserve(app)
        case .appTerminated(let pid): terminate(pid)
        case .appActivated(let pid): if isKnownOrLaunched(pid) { activated(pid) } else { unobservedActivated() }
        case .appHidden(let pid): feed(.appHidden(pid: pid))
        case .appShown(let pid): if isKnownOrLaunched(pid) { appShown(pid) }
        case .observerReady(let pid): observerReady(pid)
        case .activeSpaceDidChange:
            refreshTopology()
            controller?.spaceTransitionChanged()
        case .displayBegan: displaySignal(.displayReconfigurationBegan)
        case .displayEnded: displaySignal(.displayReconfigurationEnded)
        }
    }

    private func handle(_ signal: SkyLightSignal) {
        switch signal {
        case .windowClosed(let raw): close(WindowID(raw))
        case .windowMoved(let raw): movedOrResized(WindowID(raw)) { .moved($0, frame: nil) }
        case .windowResized(let raw): movedOrResized(WindowID(raw)) { .resized($0, frame: nil) }
        case .windowReordered(let raw): controller?.windowsReordered(WindowID(raw))
        case .windowOrderedIn(let raw): feedIfKnown(WindowID(raw)) { .orderedIn($0) }
        case .windowOrderedOut(let raw): feedIfKnown(WindowID(raw)) { .orderedOut($0) }
        case .joinedSpace(let raw, let space): joined(WindowID(raw), space: space)
        case .leftSpace(let raw, let space): left(WindowID(raw), space: space)
        case .transitionBegan(let id):
            feed(.transitionBegan(id))
            controller?.spaceTransitionChanged()
        case .transitionEnded(let id):
            feed(.transitionEnded(id))
            controller?.spaceTransitionChanged()
        case .spaceBecameActive(let space):
            activeSpaceChanged(space)
            controller?.spaceTransitionChanged()
        case .displayReconfigurationBegan: displaySignal(.displayReconfigurationBegan)
        case .windowCrossedDisplay: break
        }
    }

    /// An app iWM does not observe came to the front: no window of it is focused, as far as iWM sees.
    private func unobservedActivated() {
        activationGeneration += 1
        focusObserved(nil)
    }

    private func handle(_ kind: AXKind, pid: Int32, element: AXUIElement) {
        // A background app changes its own focused or main window too; only the front app's is macOS focus.
        if kind == .focused || kind == .main, isFrontmost(pid) {
            focusObserved(AXWindow.windowID(element))
        }
        guard registry.apps[pid] != nil else { return }
        if kind == .destroyed { return destroyed(pid: pid, element: element) }
        guard let wid = AXWindow.windowID(element) else { return }
        switch kind {
        case .created: appear(wid, pid: pid, element: element, isCreated: true)
        case .focused, .main: feed(.focused(wid))
        case .moved: feed(.moved(wid, frame: AXWindow.frame(element)))
        case .resized: feed(.resized(wid, frame: AXWindow.frame(element)))
        case .title: debounceTitle(wid)
        case .minimised: feed(.minimised(wid))
        case .restored:
            feed(.restored(wid))
            redescribeIfUnlisted(wid)
        case .destroyed: break
        }
    }

    // MARK: Apps

    private func appShown(_ pid: Int32) {
        feed(.appShown(pid: pid))
        for (wid, tracked) in windows where tracked.pid == pid { redescribeIfUnlisted(wid) }
    }

    /// A de-listed app's window keeps floating while unstable; a fresh stable read re-decides it.
    private func redescribeIfUnlisted(_ wid: WindowID) {
        if registry.isUnlistedAppException(wid) { describe(wid) }
    }

    private func launchAndObserve(_ app: NSRunningApplication) {
        launch(app)
        observer.observe(app)
    }

    /// True when the pid is a known app (re-trying its observer if it has none); an unknown pid that is now a regular app counts as a launch.
    private func isKnownOrLaunched(_ pid: Int32) -> Bool {
        if registry.apps[pid] != nil {
            if !observer.isObserving(pid: pid) { NSRunningApplication(processIdentifier: pid).map { observer.observe($0) } }
            return true
        }
        guard let app = NSRunningApplication(processIdentifier: pid), AppObserver.isManaged(app) else { return false }
        launchAndObserve(app)
        return true
    }

    private func terminate(_ pid: Int32) {
        if registry.apps[pid] != nil { feed(.appTerminated(pid: pid)) }
        for (wid, tracked) in windows where tracked.pid == pid { forget(wid) }
        observer.stopObserving(pid: pid)
    }

    // MARK: Windows

    /// First sight of a window with its element: store it, read its Space, then describe it.
    private func appear(_ wid: WindowID, pid: Int32, element: AXUIElement, isCreated: Bool = false) {
        guard windows[wid] == nil else { return }
        if isCreated || !startupPids.contains(pid) { fresh.insert(wid) }
        track(wid, pid: pid, element: element)
        feed(.appeared(wid, pid: pid, space: skyLight?.spaces(of: wid.raw).first))
        guard registry.windows[wid] != nil else { return forget(wid) }
        describe(wid)
        ensureFocus(pid)
    }

    private func track(_ wid: WindowID, pid: Int32, element: AXUIElement) {
        windows[wid] = TrackedWindow(pid: pid, element: element)
        observer.watch(element, pid: pid)
    }

    /// SkyLight puts the window on every non-full-screen Space of the display holding its first Space,
    /// and that display has at least two. A transient two-Space read during a move does not qualify.
    private func isOnAllSpaces(_ wid: WindowID) -> Bool {
        guard let skyLight, let first = skyLight.spaces(of: wid.raw).first else { return false }
        let spaces = skyLight.spaces(of: wid.raw)
        // The live topology: the Registry's may still list a Desktop that was just removed.
        guard let display = (skyLight.topology() ?? registry.displays).first(where: { $0.spaces.contains(first) })
        else { return false }
        let ordinary = display.spaces.filter { !display.fullScreen.contains($0) }
        return ordinary.count >= 2 && Set(spaces).isSuperset(of: ordinary)
    }

    /// An unreadable window is retried once; after that it stays undescribed until a later describe.
    /// `allSpaces` is the value for `isOnAllSpaces`; nil reads it now. A read during a Space move is transient.
    private func describe(_ wid: WindowID, isRetry: Bool = false, allSpaces: Bool? = nil) {
        guard let tracked = windows[wid] else { return }
        let layer = Self.windowServerInfo(wid)?.layer ?? 0
        if var facts = AXWindow.facts(of: tracked.element, layer: layer) {
            facts.isOnAllSpaces = allSpaces ?? isOnAllSpaces(wid)
            return feed(.described(wid, facts))
        }
        guard isRetry else {
            Task {
                try? await Task.sleep(for: Self.unreadableRetryDelay)
                describe(wid, isRetry: true, allSpaces: allSpaces)
            }
            return
        }
        if unreadLogged.insert(wid).inserted { log("window \(wid.raw) unreadable, left undescribed") }
    }

    private func destroyed(pid: Int32, element: AXUIElement) {
        guard let wid = windows.first(where: { $0.value.pid == pid && CFEqual($0.value.element, element) })?.key
        else { return }
        close(wid)
    }

    private func close(_ wid: WindowID) {
        feed(.gone(wid))
        forget(wid)
    }

    /// Describes after a Space event without trusting its Space read, then decides `isOnAllSpaces` once the
    /// move is over (see `settleAllSpaces`).
    private func describeAfterSpaceEvent(_ wid: WindowID) {
        describe(wid, allSpaces: currentAllSpaces(wid))
        allSpacesTasks[wid]?.cancel()
        allSpacesTasks[wid] = Task {
            await settleAllSpaces(wid)
            if !Task.isCancelled { allSpacesTasks[wid] = nil }
        }
    }

    private func currentAllSpaces(_ wid: WindowID) -> Bool {
        registry.windows[wid]?.facts?.isOnAllSpaces ?? false
    }

    /// After 300 ms: a window now on one Space that is not its record's Space joins that Space, then it is
    /// described. A false read applies at once; a true one only when a second read 300 ms later agrees, and
    /// never while the window is carried or a send is in flight (then the value is kept).
    private func settleAllSpaces(_ wid: WindowID) async {
        try? await Task.sleep(for: Self.allSpacesReadDelay)
        guard !Task.isCancelled, windows[wid] != nil else { return }
        rejoinIfOnOneSpace(wid)
        guard isOnAllSpaces(wid) else { return describe(wid, allSpaces: false) }
        guard canSetAllSpaces(wid) else { return describe(wid, allSpaces: currentAllSpaces(wid)) }
        try? await Task.sleep(for: Self.allSpacesReadDelay)
        guard !Task.isCancelled, windows[wid] != nil else { return }
        let agrees = isOnAllSpaces(wid) && canSetAllSpaces(wid)
        describe(wid, allSpaces: agrees ? true : (isOnAllSpaces(wid) ? currentAllSpaces(wid) : false))
    }

    private func canSetAllSpaces(_ wid: WindowID) -> Bool {
        registry.windows[wid]?.isCarried != true && controller?.isSendInFlight != true
    }

    /// A window that is on exactly one Space, other than its record's, moves to it.
    private func rejoinIfOnOneSpace(_ wid: WindowID) {
        guard let spaces = skyLight?.spaces(of: wid.raw), spaces.count == 1, let space = spaces.first,
            registry.windows[wid]?.space != space
        else { return }
        feed(.joinedSpace(wid, pid: nil, space: space))
    }

    private func forget(_ wid: WindowID) {
        allSpacesTasks.removeValue(forKey: wid)?.cancel()
        windows[wid] = nil
        fresh.remove(wid)
        missLogged.remove(wid)
        unreadLogged.remove(wid)
        titleTasks.removeValue(forKey: wid)?.cancel()
    }

    /// Feeds the event for a tracked window, then lets the Controller move its border.
    private func movedOrResized(_ wid: WindowID, _ event: (WindowID) -> WindowEvent) {
        guard feedIfKnown(wid, event) else { return }
        controller?.windowMovedOrResized(wid)
    }

    @discardableResult
    private func feedIfKnown(_ wid: WindowID, _ event: (WindowID) -> WindowEvent) -> Bool {
        guard registry.windows[wid] != nil else { return false }
        feed(event(wid))
        return true
    }

    private func debounceTitle(_ wid: WindowID) {
        titleTasks[wid]?.cancel()
        titleTasks[wid] = Task {
            try? await Task.sleep(for: Self.titleDebounce)
            guard !Task.isCancelled, let tracked = windows[wid] else { return }
            titleTasks[wid] = nil
            feed(.titleChanged(wid, AXWindow.title(tracked.element) ?? ""))
        }
    }

    // MARK: Spaces

    /// A window taken off All Desktops leaves Spaces first: it is described again so it can be admitted.
    private func left(_ wid: WindowID, space: UInt64) {
        feed(.leftSpace(wid, space: space))
        guard registry.windows[wid]?.decision == .float(.allSpaces) else { return }
        describeAfterSpaceEvent(wid)
    }

    private func joined(_ wid: WindowID, space: UInt64) {
        if registry.windows[wid] != nil {
            feed(.joinedSpace(wid, pid: nil, space: space))
            // It may have entered or left full screen; a window without an element needs one.
            guard windows[wid] != nil else { return attach([wid], attempt: 0) }
            return describeAfterSpaceEvent(wid)
        }
        guard let info = Self.windowServerInfo(wid), info.layer == 0, registry.apps[info.pid] != nil else { return }
        feed(.joinedSpace(wid, pid: info.pid, space: space))
        guard registry.windows[wid] != nil else { return }
        attach([wid], attempt: 0)
    }

    /// Finds the windows' AX elements by id, reading each app's `kAXWindows` once. A window may not be
    /// readable yet, so the ones not found are tried once more. A window never found keeps its undescribed
    /// record and is tried again on the next Space activation or when its app's observer is ready.
    private func attach(_ wids: [WindowID], attempt: Int) {
        var byPid: [Int32: [WindowID]] = [:]
        for wid in wids {
            guard let record = registry.windows[wid], windows[wid] == nil else { continue }
            byPid[record.pid, default: []].append(wid)
        }
        var missing: [WindowID] = []
        for pid in byPid.keys.sorted() {
            let elements = Dictionary(
                AXWindow.windows(of: pid).compactMap { element in AXWindow.windowID(element).map { ($0, element) } },
                uniquingKeysWith: { first, _ in first })
            for wid in byPid[pid, default: []].sorted() {
                guard let element = elements[wid] else { missing.append(wid); continue }
                track(wid, pid: pid, element: element)
                describe(wid)
            }
        }
        guard !missing.isEmpty else { return }
        guard attempt == 0 else { return logMisses(missing) }
        Task {
            try? await Task.sleep(for: Self.lateElementDelay)
            attach(missing, attempt: 1)
        }
    }

    private func logMisses(_ wids: [WindowID]) {
        for wid in wids where missLogged.insert(wid).inserted { log("no AX element for window \(wid.raw)") }
    }

    private func activeSpaceChanged(_ space: UInt64) {
        guard let topology = skyLight?.topology() else { return }
        feed(.spacesRead(topology))
        if let display = topology.first(where: { $0.spaces.contains(space) }) {
            feed(.activeSpaceChanged(display: display.display, space: space))   // the 1329 wins over a stale read
        }
        attachWindowsOnCurrentSpaces()
    }

    private func refreshTopology() {
        guard let topology = skyLight?.topology() else { return }
        feed(.spacesRead(topology))
        attachWindowsOnCurrentSpaces()
    }

    /// kAXWindows lists only the current Space's windows, so windows of other Spaces enter the Registry
    /// from WindowServer without an element. Once a Space is current, find their elements.
    private func attachWindowsOnCurrentSpaces() {
        let current = Set(registry.displays.map(\.current))
        let pending = registry.windows.values.filter { windows[$0.id] == nil && $0.space.map(current.contains) == true }
        attach(pending.map(\.id), attempt: 0)
    }

    /// Startup: windows on inactive Spaces, from the full WindowServer list.
    private func seedFromWindowServer() {
        guard let skyLight else { return }
        let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        for info in list {
            guard let raw = info[kCGWindowNumber as String] as? UInt32, info[kCGWindowLayer as String] as? Int == 0,
                let pid = info[kCGWindowOwnerPID as String] as? Int32, registry.apps[pid] != nil,
                Self.hasRealSize(info), registry.windows[WindowID(raw)] == nil,
                let space = skyLight.spaces(of: raw).first
            else { continue }
            feed(.joinedSpace(WindowID(raw), pid: pid, space: space))
        }
    }

    private static func hasRealSize(_ info: [String: Any]) -> Bool {
        guard let bounds = info[kCGWindowBounds as String] as? NSDictionary,
            let rect = CGRect(dictionaryRepresentation: bounds)
        else { return false }
        return rect.width > 1 && rect.height > 1
    }

    // MARK: Displays

    private func displaySignal(_ event: WindowEvent) {
        controller?.displaysChanging()
        feed(event)
        checkSettled()
    }

    /// Tells Settle whether SkyLight's display list matches AppKit's; always true without SkyLight.
    private func recordDisplaysAgreement() {
        let skyLightUUIDs = skyLight?.topology().map { Set($0.map(\.display)) }
        let screenUUIDs = Set(NSScreen.screens.compactMap(\.displayUUID))
        displaysDisagree = skyLightUUIDs.map { $0 != screenUUIDs } ?? false
        settle.recordDisplaysAgree(!displaysDisagree)
        guard displaysDisagree, !disagreeLogged else { return }
        disagreeLogged = true
        log("displays disagree: skylight \(skyLightUUIDs.map { $0.sorted() } ?? []) nsscreen \(screenUUIDs.sorted())")
    }

    /// Re-reads everything after a display change once Settle says it is over; otherwise waits for it.
    private func checkSettled() {
        settleTask?.cancel()
        settleTask = nil
        let now = ProcessInfo.processInfo.systemUptime
        recordDisplaysAgreement()
        if settle.takeSettledDisplayChange(at: now) { return resyncAfterDisplayChange() }
        guard let next = settle.nextCheck(at: now) else { return }
        settleTask = Task {
            try? await Task.sleep(for: .seconds(max(0, next - now)))
            guard !Task.isCancelled else { return }
            checkSettled()
        }
    }

    private func resyncAfterDisplayChange() {
        if displaysDisagree { log("displays still disagree after \(Int(settle.hardCap)) s: settling anyway") }
        displaysDisagree = false
        disagreeLogged = false
        log("displays settled")
        defer { controller?.displaysChanged() }
        refreshTopology()
        guard let skyLight else { return }
        for record in registry.windows.values.sorted(by: { $0.id < $1.id }) {
            guard let space = skyLight.spaces(of: record.id.raw).first, space != record.space else { continue }
            feed(.joinedSpace(record.id, pid: nil, space: space))
            describe(record.id)
        }
        attachWindowsOnCurrentSpaces()
    }

    // MARK: Events

    /// Applies the config's floating-apps list to the windows already known and to those that follow.
    func setFloatingApps(_ bundleIDs: Set<String>) {
        feed(.floatingAppsChanged(bundleIDs))
    }

    private func feed(_ event: WindowEvent) {
        settle.record(event, at: ProcessInfo.processInfo.systemUptime)
        let focusedBefore = registry.focused
        let decisionsBefore = registry.windows.mapValues(\.decision)
        let floatingBefore = registry.floatingBordered
        let windowsBefore = registry.windows
        let intents = registry.apply(event)
        if let text = Self.summary(of: event) { log("event \(text)") }
        for intent in intents { log("intent \(intent)") }
        logFloats(since: decisionsBefore)
        syncSubscriptions()
        controller?.intents(intents)
        if let focused = registry.focused, focused != focusedBefore { controller?.focused(focused) }
        logFloatingBordered(since: floatingBefore)
        centre(since: windowsBefore)
    }

    /// Has the Controller centre the windows that just became floating windows.
    private func centre(since before: [WindowID: WindowRecord]) {
        let wids = Centring.windows(before: before, after: registry, fresh: fresh)
        guard !wids.isEmpty else { return }
        for wid in wids { log("centre \(wid.raw) \(registry.apps[registry.windows[wid]?.pid ?? 0]?.name ?? "?")") }
        controller?.centre(wids)
    }

    /// Tells the Controller when the set of floating windows that get a border changed.
    private func logFloatingBordered(since before: Set<WindowID>) {
        let after = registry.floatingBordered
        guard after != before else { return }
        log("border: floating \(after.count)")
        controller?.floatingChanged()
    }

    /// Logs each window that now floats and did not before. A refused resize is logged by the Controller.
    private func logFloats(since before: [WindowID: Admission.Decision?]) {
        for record in registry.windows.values.sorted(by: { $0.id < $1.id }) {
            guard case .float(let reason)? = record.decision, before[record.id] != .some(record.decision),
                reason != .resizeRefused
            else { continue }
            let app = registry.apps[record.pid]?.name ?? "pid \(record.pid)"
            log("float \(record.id.raw) \(app): \(reason)")
        }
    }

    /// Keeps the SkyLight per-window subscription equal to the tracked windows.
    private func syncSubscriptions() {
        let tracked = Set(registry.windows.keys)
        guard tracked != subscribed, let skyLight else { return }
        subscribed = tracked
        skyLight.subscribe(to: tracked.map(\.raw))
    }

    /// Moves and resizes are floods and are not logged.
    private static func summary(of event: WindowEvent) -> String? {
        switch event {
        case .moved, .resized: return nil
        case .spacesRead(let displays): return "spacesRead \(displays.count) displays"
        case .described(let wid, let facts):
            return "described \(wid.raw) \(facts.role ?? "-")/\(facts.subrole ?? "-") layer \(facts.layer)"
        default: return "\(event)"
        }
    }

    // MARK: System lookups

    private static func windowServerInfo(_ wid: WindowID) -> (pid: Int32, layer: Int)? {
        let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(wid.raw)) as? [[String: Any]]
        guard let info = list?.first, let pid = info[kCGWindowOwnerPID as String] as? Int32 else { return nil }
        return (pid, info[kCGWindowLayer as String] as? Int ?? 0)
    }

    /// Display UUID to name: the built-in display is "laptop".
    private func displayNames() -> [String: String] {
        var names: [String: String] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.displayID, let uuid = screen.displayUUID else { continue }
            names[uuid] = CGDisplayIsBuiltin(id) != 0 ? "laptop" : screen.localizedName
        }
        return names
    }
}
