import AppKit
import IWMCore

/// The single writer: owns the tiles, buffers the Registry's intents, and turns every change of
/// layout into AX writes through the `FrameWriter`. Only active tiles are written.
@MainActor final class Controller {
    private unowned let tracker: Tracker
    private let queues: AXQueues
    private let writer: FrameWriter
    private let borders: BorderCenter
    private let skyLight: SkyLight?
    /// The running config: the gap, the border theme.
    private var config: Config

    private var workspaces = Workspaces()
    private var displays: [DisplayInfo] = []
    private var buffer = IntentBuffer()
    private var flushTask: Task<Void, Never>?
    /// What was last written (or asked) per window.
    private var written: [WindowID: Target] = [:]
    /// A window's pid from when an intent naming it was buffered; the Registry forgets closed windows.
    private var pids: [WindowID: Int32] = [:]
    /// Windows whose first `setFrame` result has been judged by the first-resize rule.
    private var resizeJudged: Set<WindowID> = []
    /// Windows that have had a tile write succeed with a read-back; a later write error is not a first-write refusal.
    private var wroteFine: Set<WindowID> = []
    private var widthJudge = WidthJudge()
    private var writeErrorJudge = WriteErrorJudge()
    private var heightJudge = HeightJudge()
    private var resizeMode = ResizeMode()
    /// Called when resize mode turns on or off, so the hotkey table can follow.
    var onResizeModeChanged: ((Bool) -> Void)?
    /// Windows whose border is hidden until the button comes up: the user is dragging or edge-resizing them.
    private var dragHidden: Set<WindowID> = []
    /// Windows that moved while the button is down, since it went down: only a window's first move
    /// event of a press is checked for being a click. Cleared on release.
    private var movedThisPress: Set<WindowID> = []
    /// Dropped windows the tiles changed, still in `dragHidden`: their border waits for the first move
    /// the write causes, or for the drop check, so it is not placed at the dragged frame.
    private var awaitingWrite: Set<WindowID> = []
    private var isStarted = false
    private var isPaused = false
    private var wantsPause = false
    private var isAdopted = false
    /// Spaces whose deck depth order is still to be read from the screen: not on it at adoption, or
    /// when the stack limit made them master-deck.
    private var unorderedSpaces: Set<SpaceKey> = []
    /// A display signal came and `displaysChanged` has not: queued writes were cancelled and flushes wait.
    private var isDisplayChangeOpen = false
    /// A display change `displaysChanged` saw that no flush has applied yet.
    private var pendingDisplayChange: DisplayChange?
    /// A signal saw a display set that differs from `displays`, even if it is back to equal by Settle
    /// (a display that left and returned moved the windows).
    private var sawDisplaySetChange = false
    /// A flush after stale results cleared the cache, so the windows they left behind are written.
    private var staleFlushTask: Task<Void, Never>?
    /// Stale write results since the last summary line.
    private var staleCount = 0
    private var staleTask: Task<Void, Never>?
    /// iWM's own focus change; AX echoes of an earlier one are ignored briefly.
    private var ownFocus: (wid: WindowID, until: Double)?
    /// A focus change that came while intents were buffered; applied after the flush.
    private var pendingFocus: WindowID?
    /// A macOS focus change in a deck, kept from the tiles while the button is down or the window's
    /// drop is outstanding: applying it would re-lay the deck under the drag (see `applyFocus`).
    private var heldFocus: WindowID?
    /// Windows to centre once the flush that takes them out of their tile has written.
    private var pendingCentres: Set<WindowID> = []
    /// The latest hotkey action that came while intents were buffered or a transition was open.
    private var pendingAction: Action?
    /// An action that needs the front window is waiting for its AX read; later actions wait behind it.
    private var isReadingFront = false
    private var queuedActions: [Action] = []
    /// Actions that queued behind a front-window read, waiting for the flush to run them in order.
    private var heldActions: [Action] = []
    /// A height retry waiting to write the window again, per window.
    /// True while a send-to-desktop is reading the close button or running its gesture.
    var isSendInFlight: Bool { isSending }
    /// A send-to-desktop is reading the close button or running its gesture.
    private var isSending = false
    /// Identifies the close-button read in flight, as `frontReadToken` does for the front-window read.
    private var closeReadToken = 0
    private var heightRetries: [WindowID: Task<Void, Never>] = [:]
    private var writeRetries: [WindowID: Task<Void, Never>] = [:]
    /// Identifies the front-window read in flight; a result or a deadline that finds it changed is late.
    private var frontReadToken = 0
    /// The same for the front-window read after a Space switch, so it never cancels a hotkey's read.
    private var spaceFocusToken = 0
    /// The window macOS has focused, tracked or not; nil when none. It gets the active border.
    private var activeWindow: WindowID?
    private var borderRecheck: Task<Void, Never>?
    private var echoTask: Task<Void, Never>?
    /// Windows whose frame was written while the left mouse button was down: a drag in progress
    /// overrides AX writes, so they are written again on release.
    private var writtenDuringDrag: Set<WindowID> = []
    private var mouseWatcher: Task<Void, Never>?
    /// Where each window last read back after a write: the frame a user drag is judged against.
    private var landed: [WindowID: CGRect] = [:]
    /// Windows of active tiles the user moved or resized while the button was down (SkyLight 806/807),
    /// not counting windows iWM wrote itself during the drag; they are dropped on release.
    private var dragged: Set<WindowID> = []
    /// The real frames of dragged windows after the release, applied by the next flush.
    private var pendingDrops: [WindowID: CGRect] = [:]
    /// Dropped windows whose frame is being read from AX.
    private var dropReads: Set<WindowID> = []
    /// The window each pending drop swaps with: the one under the cursor at the release, recorded only
    /// when exactly one window was dropped. Cleared with the drop's `pendingDrops` entry.
    private var dropTargets: [WindowID: WindowID] = [:]
    /// The live edge drag in progress, when `live-resize` is on.
    private var live = LiveResize()
    /// The display link that ticks the live drag; nil while none runs.
    private var liveTicker: DisplayTicker?
    /// The animation run in progress, if any (the spike of issue #6).
    private var animations = Animations()
    private var animationTicker: DisplayTicker?
    /// Whether the log already says animation is skipped for Reduce Motion since it last changed.
    private var reduceMotionLogged = false
    /// The display link that watches for the modifiers' release after a focus action; nil while none runs.
    private var cycleTicker: DisplayTicker?
    /// Windows that got an op, or a write result, while their tile was not on an active Space: written
    /// again when it becomes active, so the first-resize and minimum rules see them as today.
    private var offSpaceWritten: Set<WindowID> = []
    /// Windows already floated for a minimum width over their display's widest slot.
    private var floatedTooWide: Set<WindowID> = []

    private static let focusEchoWindow = 0.3
    /// How long a height over the ask waits before the window is written again.
    private static let heightRetryDelay = 0.25
    private static let writeRetryDelay = 0.5
    /// A height this far under a learned minimum height shows the minimum was wrong (as the judge's slack).
    private static let heightSlack: CGFloat = 16
    /// How long a hotkey waits for the front window's AX read before it uses the Registry's focus.
    private static let frontReadDeadline = 0.3
    /// How often the mouse-up watcher looks at the mouse button.
    private static let dragPoll = 0.05
    /// How long after the button comes up before the windows are written again: macOS finishes a
    /// drop after the release and puts the window back under the mouse, so an earlier write loses.
    private static let dropSettle = 0.2
    /// How long after that rewrite the windows' real frames are checked, once.
    private static let dropCheck = 0.3
    /// The longest the check waits for a rewrite held by a Space transition before it looks anyway.
    private static let dropCheckCap = 2.0
    /// How long a flush held by an open display change waits before it looks again.
    private static let displayChangeRecheck = 0.1
    private static let quiet = IntentBuffer().quiet
    private static let cap = IntentBuffer().cap
    /// Start-up windows trickle in as each app's observer comes up, so adoption waits longer.
    private static let adoptionBuffer = IntentBuffer(quiet: 0.3, cap: 1.0)

    init(tracker: Tracker, queues: AXQueues, skyLight: SkyLight?, config: Config) {
        self.config = config
        self.tracker = tracker
        self.queues = queues
        self.skyLight = skyLight
        writer = FrameWriter(queues: queues)
        borders = BorderCenter(skyLight: skyLight, width: config.borders.width) { [unowned tracker] in tracker.registry.windows[$0]?.frame }
        writer.onResult = { [weak self] in self?.wrote($0) }
    }

    /// Reads the displays; call before the Tracker starts so its start-up intents find a viewport.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        defer { if wantsPause { pause() } }
        buffer = Self.adoptionBuffer
        workspaces.defaultLayout = config.layout
        workspaces.stackLimit = config.stackLimit
        readDisplays()
        let names = displays.map { "\($0.uuid) \($0.viewport.frame)" }.joined(separator: "; ")
        log("controller started: \(names)")
    }

    // MARK: From the Tracker

    func intents(_ new: [LayoutIntent]) {
        guard isStarted, !new.isEmpty else { return }
        recordPids(new)
        buffer.add(new, at: Self.now)
        scheduleFlush()
    }

    /// Windows that just became floating windows: each is centred on its display. A window leaving its
    /// tile in the buffered intents is centred after the flush that removes it, so no tile write for it
    /// follows; its write result then finds no tile and is ignored.
    func centre(_ wids: [WindowID]) {
        guard isStarted, !isPaused, config.centreFloating else { return }
        pendingCentres.formUnion(wids)
        guard buffer.isEmpty else { return scheduleFlush() }
        flushSoon()
    }

    /// Flushes on the next turn, for work that is pending with nothing buffered. Buffered intents keep
    /// their own flush time.
    private func flushSoon() {
        guard buffer.isEmpty else { return scheduleFlush() }
        // A pending flush runs the centres too, and may be a deferred forced one that must not be lost.
        if let task = flushTask, !task.isCancelled { return }
        flushTask = Task {
            guard !Task.isCancelled else { return }
            flushTask = nil
            flush()
        }
    }

    /// Writes the pending centres of floating windows that have left their tile; one still in a tile (a
    /// remove of it is still to be flushed) stays pending for a later flush, as does one not visible yet
    /// (`floatingChanged` flushes when it appears). A window that no longer floats as an app window is
    /// dropped.
    private func writeCentres() {
        guard !isPaused, config.centreFloating else { return pendingCentres.removeAll() }
        pendingCentres = pendingCentres.filter(tracker.registry.floatsAsStandardApp)
        let bordered = tracker.registry.floatingBordered
        let wids = pendingCentres.sorted().filter { bordered.contains($0) && workspaces.space(of: $0) == nil }
        pendingCentres.subtract(wids)
        for wid in wids { writeCentre(wid) }
    }

    /// Reads the frame on the app's queue, then centres the window on the display it is on.
    private func writeCentre(_ wid: WindowID) {
        guard let element = tracker.element(of: wid), let pid = pid(of: wid)
        else { return log("centre \(wid.raw) \(label(of: wid)): skipped, no element") }
        let window = WindowElement(element: element)
        queues.read(pid: pid, { AXWindow.frame(window.element) }) { [weak self] frame in
            self?.centreRead(wid, window: window, pid: pid, frame: frame)
        }
    }

    private func centreRead(_ wid: WindowID, window: WindowElement, pid: pid_t, frame: CGRect?) {
        guard !isPaused, config.centreFloating, tracker.element(of: wid) != nil, workspaces.space(of: wid) == nil,
            tracker.registry.floatsAsStandardApp(wid)
        else { return }
        // Not visible (yet): centred when `floatingChanged` flushes after it appears.
        guard tracker.registry.floatingBordered.contains(wid) else {
            pendingCentres.insert(wid)
            return
        }
        // A display change or Space transition opened during the read: centre once it is over.
        guard !isDisplayChangeOpen, tracker.nextQuietCheck(at: Self.now) == nil else {
            pendingCentres.insert(wid)
            return flushSoon()
        }
        guard let frame, let index = display(for: frame, among: displays.map(\.viewport.frame))
        else { return log("centre \(wid.raw) \(label(of: wid)): skipped, no frame or display") }
        let target = centred(frame, in: displays[index].viewport.frame)
        guard abs(target.minX - frame.minX) > 1 || abs(target.minY - frame.minY) > 1 else { return }
        writer.submit([WriteJob(window: WindowElement(element: window.element), op: .setFrame(wid, target), isOffSpace: false, isCentre: true)], pid: pid)
    }

    /// The window macOS has focused changed (any app, tracked window or not; nil when none). Before
    /// the echo filter of `focused`: a click on another window always ends resize mode.
    func macFocusChanged(_ wid: WindowID?) {
        activeWindow = wid
        guard isStarted, !isPaused else { return }
        if resizeMode.focusChanged(to: wid) { resizeModeChanged("focus changed") }
        updateBorders()
    }

    /// A Space transition began, ended or changed the active Space: during one the borders would
    /// follow the panels to the new Space, so they go now and come back once Settle says it is over.
    func spaceTransitionChanged() {
        refreshBorders()
        scheduleBorderRecheck()
    }

    /// Redraws the borders unless intents are buffered and Settle is quiet: the flush that applies
    /// them redraws, and until then the tiles still name the old Space's windows.
    private func refreshBorders() {
        guard buffer.isEmpty || tracker.nextQuietCheck(at: Self.now) != nil else { return }
        updateBorders()
    }

    private func scheduleBorderRecheck() {
        borderRecheck?.cancel()
        guard let next = tracker.nextQuietCheck(at: Self.now) else { return }
        borderRecheck = Task {
            try? await Task.sleep(for: .seconds(max(0.01, next - Self.now) + 0.01))
            guard !Task.isCancelled else { return }
            refreshBorders()
            scheduleBorderRecheck()
        }
    }

    /// The Registry's focused window changed. While intents are buffered the focus waits for the
    /// flush: flushing early would split a batch (a new tab's AX main comes between the old tab
    /// leaving and the new one being described, and the handover would not pair).
    func focused(_ wid: WindowID) {
        guard isStarted, !isPaused else { return }
        // Buffered intents: the scheduled flush applies the focus (flushing now would split the batch).
        guard buffer.isEmpty else { pendingFocus = wid; return }
        // Settle or a display change open: the held flush reschedules itself and applies it once quiet.
        guard !isDisplayChangeOpen, tracker.nextQuietCheck(at: Self.now) == nil else {
            pendingFocus = wid
            return flush()
        }
        if applyFocus(wid) { write() }
    }

    /// Focuses the window if it is in an active tile; true when the tile changed. In a deck it is
    /// held instead while `isDragPending`. Any focus change but an echo replaces the held one.
    private func applyFocus(_ wid: WindowID) -> Bool {
        guard let key = activeKey(of: wid), let tile = workspaces.tile(key), tile.focused != wid else {
            heldFocus = nil
            return false
        }
        if let own = ownFocus, Self.now < own.until, wid != own.wid {
            log("focus echo of \(wid.raw) ignored")
            recheckFocus(at: own.until)
            return false
        }
        heldFocus = nil
        if tile.layout != .masterStack, isDragPending(wid) {
            heldFocus = wid
            watchMouse()
            return false
        }
        workspaces.focus(wid)
        return true
    }

    /// The button is down, or the window was dragged and its drop is not applied yet.
    private func isDragPending(_ wid: WindowID) -> Bool {
        Self.isMouseDown || dragged.contains(wid) || dropReads.contains(wid) || pendingDrops[wid] != nil
    }

    /// Takes the held focus through `focused` again, which holds it on if its drag is not over. A
    /// newer focus still waiting for the flush wins.
    private func releaseHeldFocus() {
        guard let wid = heldFocus, pendingFocus == nil else { return }
        focused(wid)
    }

    /// A focus change ignored as an echo may have been a real click: look again once the echo window ends.
    private func recheckFocus(at time: Double) {
        echoTask?.cancel()
        echoTask = Task {
            try? await Task.sleep(for: .seconds(max(0, time - Self.now) + 0.01))
            guard !Task.isCancelled, let wid = tracker.registry.focused else { return }
            focused(wid)
        }
    }

    /// Any display signal, before Settle says the change is over: ops still queued ran against
    /// the old geometry, so they are cancelled, and flushes wait for `displaysChanged`.
    func displaysChanging() {
        guard isStarted else { return }
        writer.cancelAll()
        stopAnimations()
        isDisplayChangeOpen = true
        heldFocus = nil
        if !DisplayInfo.sameGeometry(DisplayInfo.current(gap: config.gap, deckOffset: config.deckOffset, masterDeckOffset: config.masterDeckOffset), displays) { sawDisplaySetChange = true }
        if resizeMode.exit() { resizeModeChanged("display change") }
        endCycleWatch()  // its display link may stop with its screen
        updateBorders()
    }

    /// Displays settled after a change: new viewports, gone displays dropped, and every active
    /// tile written again. Windows that change tile go to the bottom of the target tile's stack.
    func displaysChanged() {
        isDisplayChangeOpen = false
        updateBorders()
        guard isStarted, !isPaused else { return }
        let before = pendingDisplayChange?.before ?? workspaces
        let old = displays
        readDisplays()
        let topology = Set(tracker.registry.displays.map(\.display))
        let current = Set(displays.map(\.uuid))
        for uuid in Set(old.map(\.uuid)).union(workspaces.displays).subtracting(current).sorted() {
            guard !topology.contains(uuid) else {
                log("display \(uuid) missing from NSScreen but in SkyLight topology: kept")
                continue
            }
            dropDisplay(uuid)
        }
        let isSetChanged = !DisplayInfo.sameGeometry(old, displays) || sawDisplaySetChange
        let isChanged = isSetChanged || pendingDisplayChange?.isChanged == true
        sawDisplaySetChange = false
        if isSetChanged {
            written.removeAll()
        }
        pendingDisplayChange = DisplayChange(before: before, isChanged: isChanged)
        flush(force: true)
    }

    private func dropDisplay(_ uuid: String) {
        let windows = workspaces.removeDisplay(uuid)
        log("display \(uuid) gone: \(windows.count) windows leave its tiles")
    }

    // MARK: From the menu and hotkeys

    func perform(_ action: Action) {
        guard isStarted, !isPaused else { return }
        // Press order: behind a front-window read, or behind actions already held.
        guard !isReadingFront else { return queuedActions.append(action) }
        guard heldActions.isEmpty else { return heldActions.append(action) }
        pendingAction = action
        flush()
    }

    /// Actions run in press order: while one waits for the front window's read, later ones queue behind it.
    /// H/J/K/L follow the mode, not the table: the table swap lags a turn behind a toggle.
    private func run(_ action: Action) {
        guard !isReadingFront else { return queuedActions.append(action) }
        heldFocus = nil
        switch action {
        case .focus(let direction) where resizeMode.isOn: resize(direction)
        case .resize(let direction) where !resizeMode.isOn: moveFocus { workspaces.focus(direction, on: $0) }
        case .focus(let direction): moveFocus { workspaces.focus(direction, on: $0) }
        case .focusNext: moveFocus { workspaces.focusNext(on: $0) }
        case .focusPrevious: moveFocus { workspaces.focusPrevious(on: $0) }
        case .move(let direction): moveWindow(direction)
        case .moveNext: changeTile { workspaces.moveNext(on: $0) }
        case .movePrevious: changeTile { workspaces.movePrevious(on: $0) }
        case .cycleLayout: changeTile { workspaces.cycleLayout(on: $0, frontToBack: managedFrontToBack()) }
        case .resize(let direction): resize(direction)
        case .exitResizeMode: if resizeMode.exit() { resizeModeChanged("escape") }
        case .toggleFullScreen, .toggleFloat, .toggleResizeMode, .sendToDesktop: runWithFrontWindow(action)
        }
    }

    /// Reads the front window on its app's queue, runs the action with it, then the actions that queued.
    private func runWithFrontWindow(_ action: Action) {
        isReadingFront = true
        readFrontWindow { [self] front in
            isReadingFront = false
            if !isPaused { runWithFront(action, front) }
            holdQueuedActions()
        }
    }

    /// The actions that queued behind the read go to the flush, which runs them in order once no
    /// hold is in force (`run` maps H/J/K/L to the mode at that moment).
    private func holdQueuedActions() {
        let queued = queuedActions
        queuedActions.removeAll()
        guard !queued.isEmpty, !isPaused else { return }
        heldActions += queued
        flush()
    }

    private func runWithFront(_ action: Action, _ front: WindowID?) {
        switch action {
        case .toggleFullScreen: toggleFullScreen(front)
        case .toggleFloat: toggleFloat(front)
        case .toggleResizeMode: toggleResizeMode(front)
        case .sendToDesktop(let number): sendToDesktop(number, front)
        case .focus, .focusNext, .focusPrevious, .move, .moveNext, .movePrevious, .resize, .cycleLayout, .exitResizeMode: break
        }
    }

    /// The menu's Pause/Resume, absolute. Before `start` it is remembered and applied then.
    func setPaused(_ paused: Bool) {
        wantsPause = paused
        guard isStarted else { return }
        if paused { pause() } else { resume() }
    }

    /// Turns resize mode off, as a config reload does before it swaps the bindings.
    func exitResizeMode(reason: String) {
        if resizeMode.exit() { resizeModeChanged(reason) }
    }

    /// Takes a new config: the borders are recoloured (and rebuilt if the width changed), the layout
    /// of new Spaces is the new default, and a new gap, deck offset or stack limit lays every active
    /// tile out again. While paused or during a display change they wait: resume and
    /// `displaysChanged` read the displays with them.
    func apply(_ new: Config) {
        let old = config
        config = new
        workspaces.defaultLayout = new.layout
        workspaces.stackLimit = new.stackLimit
        if !new.animation.enabled { finishAnimations() }
        updateBorders()
        let isLaidOutAnew = new.gap != old.gap || new.deckOffset != old.deckOffset
            || new.masterDeckOffset != old.masterDeckOffset || new.stackLimit != old.stackLimit
        guard isStarted, !isPaused, !isDisplayChangeOpen, isLaidOutAnew else { return }
        readDisplays()
        // Buffered intents (adoption, or just after Resume) keep their quiet window; that flush writes
        // the new layout. With nothing buffered and adopted, write now.
        guard isAdopted, buffer.isEmpty else { return scheduleFlush() }
        flush(force: true)
    }

    /// Stops flushing and writing.
    func pause() {
        guard isStarted, !isPaused else { return }
        // Windows part-way through a glide get their final frames before the pause drops the animation state.
        submitFinals(animations.finishAll(at: Self.now))
        flushTask?.cancel()
        mouseWatcher?.cancel()
        mouseWatcher = nil
        writtenDuringDrag.removeAll()
        dragHidden.removeAll()
        awaitingWrite.removeAll()
        dragged.removeAll()
        movedThisPress.removeAll()
        endLive()
        stopAnimations()
        endCycleWatch()
        pendingDrops.removeAll()
        dropReads.removeAll()
        dropTargets.removeAll()
        heldFocus = nil
        landed.removeAll()
        queuedActions.removeAll()
        heldActions.removeAll()
        for task in heightRetries.values { task.cancel() }
        heightRetries.removeAll()
        for task in writeRetries.values { task.cancel() }
        writeRetries.removeAll()
        writeErrorJudge = WriteErrorJudge()
        pendingDisplayChange = nil
        pendingCentres.removeAll()
        isPaused = true
        if resizeMode.exit() { resizeModeChanged("paused") }
        updateBorders()
        log("controller paused")
    }

    /// An empty model whose new tiles take the configured layout, under the configured stack limit.
    private func newWorkspaces() {
        workspaces = Workspaces()
        unorderedSpaces.removeAll()
        workspaces.defaultLayout = config.layout
        workspaces.stackLimit = config.stackLimit
    }

    /// Starts again from nothing: the Registry's placements are adopted as at launch.
    func resume() {
        guard isStarted, isPaused else { return }
        isPaused = false
        dragged.removeAll()
        movedThisPress.removeAll()
        endLive()
        pendingDrops.removeAll()
        dropTargets.removeAll()
        awaitingWrite.removeAll()
        landed.removeAll()
        dragHidden.removeAll()
        newWorkspaces()
        written.removeAll()
        readDisplays()
        buffer = Self.adoptionBuffer
        isAdopted = false
        buffer.add(adoptionIntents(), at: Self.now)
        scheduleFlush()
        updateBorders()
        log("controller resumed")
    }

    /// Quit: waits for the writes.
    func shutdown() {
        guard isStarted else { return }
        flushTask?.cancel()
        finishAnimations()
        endAnimations()
        borders.removeAll()
        writer.drain(timeout: 1)
    }

    /// The active tile of each display, for the state dump.
    func dumpTiles(displayNames: [String: String]) -> String {
        var lines = ["Tiles", "  workspaces displays: \(workspaces.displays.map { displayNames[$0] ?? $0 }.joined(separator: ", "))"]
        for display in displays {
            guard let space = workspaces.activeSpace(on: display.uuid) else { continue }
            let key = SpaceKey(display: display.uuid, space: space)
            lines.append("  \(displayNames[display.uuid] ?? display.uuid) Space \(space)")
            lines += tileLines(key: key)
        }
        for (key, windows) in workspaces.pendingWindows.sorted(by: { ($0.key.display, $0.key.space) < ($1.key.display, $1.key.space) }) {
            lines.append("  pending \(displayNames[key.display] ?? key.display) Space \(key.space): \(windows.map { String($0.raw) }.joined(separator: " "))")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Flush

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    private func scheduleFlush() {
        flushTask?.cancel()
        guard !isPaused, let at = buffer.flushTime() else { return }
        flushTask = Task {
            try? await Task.sleep(for: .seconds(max(0, at - Self.now)))
            guard !Task.isCancelled else { return }
            flushTask = nil
            flush()
        }
    }

    /// The tiles before a display change was applied, for ordering the windows that change tile.
    private struct DisplayChange {
        let before: Workspaces
        let isChanged: Bool
    }

    /// Nets and applies the buffer, then writes. Held (and re-checked later) while a display change
    /// is open or Settle says a Space transition is. `force` writes even when nothing is buffered.
    /// The flush that applies a pending display change appends the windows that moved.
    private func flush(force: Bool = false) {
        guard isStarted, !isPaused,
            !buffer.isEmpty || pendingFocus != nil || pendingAction != nil || !heldActions.isEmpty || pendingDisplayChange != nil || !pendingDrops.isEmpty || !pendingCentres.isEmpty || force
        else { return }
        let next = isDisplayChangeOpen ? Self.now + Self.displayChangeRecheck : tracker.nextQuietCheck(at: Self.now)
        if let next {
            flushTask?.cancel()
            flushTask = Task {
                try? await Task.sleep(for: .seconds(max(0.01, next - Self.now)))
                guard !Task.isCancelled else { return }
                flushTask = nil
                flush(force: force)
            }
            return
        }
        let batch = buffer.take()
        let displayChange = pendingDisplayChange
        pendingDisplayChange = nil
        // After a display change the windows of a gone display are placed by the tiles from before it.
        // Windows `setViewport` took from the queue while the displays were read are in live tiles only.
        dequeueRemoved(in: batch)
        let before = displayChange?.before
        let current = workspaces
        var intents = IntentBuffer.coalesce(
            batch, placement: { wid in before.map { $0.space(of: wid) ?? current.space(of: wid) } ?? current.space(of: wid) },
            pid: { pids[$0] })
        if let displayChange { intents = appendingMoves(intents, before: displayChange.before) }
        let spaceChanges = isAdopted && displayChange == nil ? Self.activeSpaceChanges(in: intents) : []
        let isAdopting = !isAdopted && intents.contains { if case .insert = $0 { return true } else { return false } }
        if isAdopting { intents = adoptionOrdered(intents) }
        var closeFocus = applyClosing(intents, isPlain: isAdopting || displayChange != nil)
        // A window that opened in the same batch has taken the tile's focus and keeps it. Else the
        // close stands over macOS's own choice of another window of that tile.
        if let wid = closeFocus, !isTileFocus(wid) { closeFocus = nil }
        if let wid = closeFocus, let other = pendingFocus, other != wid, workspaces.space(of: other) == workspaces.space(of: wid) {
            pendingFocus = nil
        }
        if isAdopting { adopt() }
        orderUnreadSpaces()
        if let wid = pendingFocus {
            pendingFocus = nil
            _ = applyFocus(wid)
        }
        let drops = applyDrops()
        if let wid = heldFocus { _ = applyFocus(wid) }
        floatTooWideWindows()
        forgetWindowsOutsideTiles()
        exitResizeModeIfWindowLeft()
        let ops = write()
        finishDrops(drops)
        focusAfterDrops(drops)
        // A drop that changed the tile's focus wins.
        if let closeFocus, isTileFocus(closeFocus) { focusWindow(closeFocus) }
        writeCentres()
        if let displayChange { log("display change: \(displayChange.isChanged ? "changed" : "unchanged") \(displays.map(\.uuid)), \(ops) ops") }
        if !batch.isEmpty { log("flush: \(batch.count) buffered -> \(intents.count) intents, \(ops) ops \(intents)") }
        // Held actions were pressed before any pending one (perform holds while any are held).
        let held = heldActions + (pendingAction.map { [$0] } ?? [])
        heldActions.removeAll()
        pendingAction = nil
        for action in held { run(action) }
        updateBorders()
        focusAfterSpaceSwitch(spaceChanges)
    }

    /// True when the window is in a tile, as its focused window.
    private func isTileFocus(_ wid: WindowID) -> Bool {
        workspaces.space(of: wid).flatMap { workspaces.tile($0) }?.focused == wid
    }

    /// Applies the intents. A removal of a window that is closed or minimised (gone from the registry,
    /// or minimised) returns the window to focus once written, if it was the focused one of a deck or
    /// master-deck tile.
    /// `isPlain` applies them all as they are (adoption and display changes are not closes).
    private func applyClosing(_ intents: [LayoutIntent], isPlain: Bool) -> WindowID? {
        guard !isPlain else { workspaces.apply(intents); return nil }
        var focus: WindowID?
        for intent in intents {
            guard case .remove(let wid) = intent, isClosed(wid) else { workspaces.apply([intent]); continue }
            focus = workspaces.removeClosed(wid) ?? focus
        }
        return focus
    }

    private func isClosed(_ wid: WindowID) -> Bool {
        tracker.registry.windows[wid]?.isMinimised ?? true
    }

    /// A queued window has no tile, so a buffered remove of it would net to nothing: dequeue it here.
    private func dequeueRemoved(in batch: [LayoutIntent]) {
        let pending = Set(workspaces.pendingWindows.values.joined())
        for intent in batch {
            switch intent {
            case .remove(let wid), .replace(let wid, _): if pending.contains(wid) { workspaces.remove(wid) }
            default: break
            }
        }
    }

    private func appendingMoves(_ intents: [LayoutIntent], before: Workspaces) -> [LayoutIntent] {
        IntentBuffer.appendingMoves(
            intents, placement: { before.space(of: $0) },
            index: { wid in before.space(of: wid).flatMap { before.tile($0)?.windows.firstIndex(of: wid) } },
            isConnected: { uuid in displays.contains { $0.uuid == uuid } })
    }

    private func recordPids(_ intents: [LayoutIntent]) {
        for intent in intents {
            switch intent {
            case .insert(let wid, _), .append(let wid, _), .remove(let wid): recordPid(wid)
            case .replace(let old, let new): recordPid(old); recordPid(new)
            case .setActiveSpace, .removeSpace: break
            }
        }
    }

    private func recordPid(_ wid: WindowID) {
        if let pid = tracker.registry.windows[wid]?.pid { pids[wid] = pid }
    }

    private func forgetWindowsOutsideTiles() {
        for wid in pids.keys where workspaces.space(of: wid) == nil {
            widthJudge.forget(wid)
            heightJudge.forget(wid)
            heightRetries.removeValue(forKey: wid)?.cancel()
            writeErrorJudge.forget(wid)
            writeRetries.removeValue(forKey: wid)?.cancel()
        }
        pids = pids.filter { workspaces.space(of: $0.key) != nil }
        written = written.filter { workspaces.space(of: $0.key) != nil }
        landed = landed.filter { workspaces.space(of: $0.key) != nil }
        resizeJudged.formIntersection(pids.keys)
        wroteFine.formIntersection(pids.keys)
        writtenDuringDrag.formIntersection(pids.keys)
    }

    // MARK: Adoption

    /// Every placed window as an insert, after each display's active Space.
    private func adoptionIntents() -> [LayoutIntent] {
        let registry = tracker.registry
        let active = registry.displays.map { LayoutIntent.setActiveSpace($0.current, on: $0.display) }
        let placed = registry.windows.values.compactMap { record in
            record.placement.map { (record.id, $0) }
        }.sorted { $0.0 < $1.0 }
        for (wid, _) in placed { recordPid(wid) }
        return active + placed.map { .insert($0.0, into: $0.1) }
    }

    /// The first flush inserts each Space's windows in their current order on screen, by the
    /// display's orientation (the first becomes the master).
    private func adoptionOrdered(_ intents: [LayoutIntent]) -> [LayoutIntent] {
        var inserts: [SpaceKey: [WindowID]] = [:]
        var others: [LayoutIntent] = []
        for intent in intents {
            guard case .insert(let wid, let key) = intent else { others.append(intent); continue }
            inserts[key, default: []].append(wid)
        }
        let frames = tracker.registry.windows.mapValues(\.frame)
        let ordered = inserts.keys.sorted { ($0.display, $0.space) < ($1.display, $1.space) }.flatMap { key in
            adoptionOrder(Dictionary(uniqueKeysWithValues: inserts[key, default: []].map { ($0, frames[$0] ?? nil) }),
                orientation: workspaces.viewport(for: key.display)?.orientation ?? .landscape)
                .map { LayoutIntent.insert($0, into: key) }
        }
        return others + ordered
    }

    /// Done once the first inserts are in: focus the frontmost managed window.
    private func adopt() {
        isAdopted = true
        buffer.quiet = Self.quiet
        buffer.cap = Self.cap
        let ordered = managedFrontToBack()
        workspaces.orderRecency(frontToBack: ordered)
        unorderedSpaces = Set(workspaces.allTiles.map(\.key).filter { workspaces.activeSpace(on: $0.display) != $0.space })
        let front = ordered.first
        log("adopted \(pids.count) windows, focus \(front.map { String($0.raw) } ?? "-")")
    }

    /// Orders each active Space still unread from what is on screen. One with none of its windows
    /// listed yet waits for a later flush.
    private func orderUnreadSpaces() {
        unorderedSpaces = unorderedSpaces.filter { workspaces.tile($0) != nil }
        let due = unorderedSpaces.filter { workspaces.activeSpace(on: $0.display) == $0.space }
        guard !due.isEmpty else { return }
        let ordered = managedFrontToBack()
        for key in due {
            guard let tile = workspaces.tile(key), ordered.contains(where: tile.contains) else { continue }
            workspaces.orderRecency(of: key, frontToBack: ordered)
            unorderedSpaces.remove(key)
            let focus = workspaces.tile(key)?.focused.map { String($0.raw) } ?? "-"
            log("ordered display \(key.display) space \(key.space) from the screen, focus \(focus)")
        }
    }

    /// The on-screen windows that are in a tile, front to back (WindowServer's order).
    private func managedFrontToBack() -> [WindowID] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { ($0[kCGWindowNumber as String] as? UInt32).map { WindowID($0) } }
            .filter { workspaces.space(of: $0) != nil }
    }

    // MARK: Hotkeys

    /// Moves the focus on the display under the focused window, writes, then focuses the window.
    private func moveFocus(_ move: (String) -> Void) {
        guard let display = focusedDisplay() else { return }
        move(display)
        write()
        guard let space = workspaces.activeSpace(on: display),
            let wid = workspaces.tile(SpaceKey(display: display, space: space))?.focused
        else { return }
        focusWindow(wid)
        startCycleWatch(for: wid)
    }

    /// A deck walk ends when the modifiers come up, as Cmd-Tab does: one display link reads them
    /// each frame until none of command, control, option or shift is held.
    private func startCycleWatch(for wid: WindowID) {
        guard cycleTicker == nil else { return }
        let screen = skyLight?.bounds(of: wid.raw).flatMap(screen(containing:)) ?? NSScreen.main
        guard let screen else { return }
        cycleTicker = DisplayTicker(screen: screen) { [weak self] in self?.cycleTick() }
    }

    private func cycleTick() {
        let held = CGEventSource.flagsState(.combinedSessionState).intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
        guard held.isEmpty else { return }
        endCycleWatch()
    }

    /// The watch stops and every deck walk ends.
    private func endCycleWatch() {
        cycleTicker?.stop()
        cycleTicker = nil
        workspaces.endCycles()
    }

    /// Changes the active tile of the display under the focused window and writes. The focused
    /// window stays, so there is no AX focus call.
    private func changeTile(_ change: (String) -> Void) {
        guard let display = focusedDisplay() else { return }
        change(display)
        write()
    }

    /// Moves the focused window of the display under it and writes; a swap that sent the master into
    /// the deck also raises it there. A floating window that had the focus gets it back.
    private func moveWindow(_ direction: Direction) {
        guard let display = focusedDisplay() else { return }
        let floating = tracker.registry.focused.flatMap { workspaces.space(of: $0) == nil ? $0 : nil }
        let old = workspaces.move(direction, on: display)
        write()
        guard let old, let space = workspaces.activeSpace(on: display),
            let front = workspaces.tile(SpaceKey(display: display, space: space))?.focused
        else { return }
        raise(old, behind: front, refocusing: floating ?? front)
    }

    /// A drop that swapped a deck window into the master leaves the old master to be raised; one
    /// that sent the master into a deck, or a window to another display's deck, may leave the dropped
    /// window to be focused.
    private func focusAfterDrops(_ drops: [(wid: WindowID, result: DropResult)]) {
        for (wid, result) in drops {
            switch result {
            case .swapped: focusAfterSwap(wid)
            case .moved: focusDroppedIntoDeck(wid)
            case .unchanged, .snapBack, .resized: break
            }
        }
    }

    private func focusAfterSwap(_ wid: WindowID) {
        guard let display = workspaces.space(of: wid)?.display else { return }
        guard let old = workspaces.raiseAfterSwap(on: display) else { return focusDroppedIntoDeck(wid) }
        raise(old, behind: wid, refocusing: wid)
    }

    /// Focuses a window dropped into a deck as its front if macOS has not: a Cmd-drag moves a window
    /// without focusing or raising it, and it has to be in front as the tile has it.
    private func focusDroppedIntoDeck(_ wid: WindowID) {
        guard tracker.registry.focused != wid, let key = activeKey(of: wid), let tile = workspaces.tile(key),
            tile.focused == wid, tile.layout == .deck || (tile.layout == .masterDeck && tile.deckFront == wid)
        else { return }
        focusWindow(wid)
    }

    /// Raises `old`, then focuses `window`: `front`, which puts `old` directly behind it, or the
    /// floating window that had the focus. Nothing unless `front` is the focused window of a tile on
    /// an active Space.
    private func raise(_ old: WindowID, behind front: WindowID, refocusing window: WindowID) {
        guard let key = activeKey(of: front), workspaces.tile(key)?.focused == front,
            let element = tracker.element(of: old), let pid = pid(of: old)
        else { return }
        // Before the raise: a window of the focused app takes the focus, which must count as an echo.
        ownFocus = (window, Self.now + Self.focusEchoWindow)
        writer.raise(WindowElement(element: element), pid: pid)
        focusWindow(window)
    }

    /// Fills the display with the front window, or puts it back; a window that now fills the
    /// display is raised after its frame write. The window is the one macOS has focused, even if
    /// its tile missed the click (an own-focus echo), and only on its display's active Space.
    private func toggleFullScreen(_ front: WindowID?) {
        guard let wid = front else { return log("toggle-fullscreen ignored: no focused window") }
        guard let key = activeKey(of: wid) else {
            return log("toggle-fullscreen ignored: \(wid.raw) \(label(of: wid)) is not tiled on an active Space")
        }
        let display = key.display
        workspaces.focus(wid)
        workspaces.toggleFullScreen(on: display)
        write()
        guard let space = workspaces.activeSpace(on: display),
            let wid = workspaces.tile(SpaceKey(display: display, space: space))?.fullScreen
        else { return }
        focusWindow(wid)
    }

    /// Floats the front window or puts it back; the Registry's intents move it out of or into its tile.
    private func toggleFloat(_ front: WindowID?) {
        guard let wid = front else { return log("toggle-float ignored: no focused window") }
        guard tracker.registry.windows[wid]?.decision == .manage else {
            return log("toggle-float ignored: \(wid.raw) \(label(of: wid)) is not managed")
        }
        tracker.apply(.floatToggled(wid))
    }

    /// Carries the front window to Desktop `number` with the title-bar trick; see `SpaceSend`.
    private func sendToDesktop(_ number: Int, _ front: WindowID?) {
        guard !isSending else { return log("send-to-desktop \(number) ignored: a send is running") }
        guard let wid = front else { return log("send-to-desktop \(number) ignored: no focused window") }
        guard let element = tracker.element(of: wid), let pid = pid(of: wid) else {
            return log("send-to-desktop \(number) ignored: \(wid.raw) \(label(of: wid)) has no AX element")
        }
        let registry = tracker.registry
        guard let target = Desktops.space(number: number, in: registry.displays) else {
            return log("send-to-desktop \(number) ignored: no such Desktop")
        }
        guard registry.windows[wid]?.space != target.space else { return }
        isSending = true
        readCloseButton(of: element, pid: pid) { [self] result in
            switch result {
            case .timedOut: finishIgnored(number, "close button read timed out")
            case .read(nil): finishIgnored(number, "no close button")
            case .read(let button?): startSend(number, wid, grabPoint: Desktops.grabPoint(closeButton: button))
            }
        }
    }

    private enum CloseButtonRead {
        case read(CGRect?)
        case timedOut
    }

    /// Reads the close button on the app's AX queue; a hung app times out as the front-window read does.
    private func readCloseButton(of element: AXUIElement, pid: Int32, then use: @escaping @MainActor (CloseButtonRead) -> Void) {
        closeReadToken += 1
        let token = closeReadToken
        let window = WindowElement(element: element)
        queues.read(pid: pid, { AXWindow.closeButtonFrame(window.element) }) { [weak self] button in
            guard let self, token == closeReadToken else { return }
            closeReadToken += 1
            use(.read(button))
        }
        Task {
            try? await Task.sleep(for: .seconds(Self.frontReadDeadline))
            guard token == closeReadToken else { return }
            closeReadToken += 1
            use(.timedOut)
        }
    }

    private func finishIgnored(_ number: Int, _ reason: String) {
        isSending = false
        log("send-to-desktop \(number) ignored: \(reason)")
    }

    /// Runs the gesture unless another window covers the grab point; `isSending` stays on until it ends.
    private func startSend(_ number: Int, _ wid: WindowID, grabPoint: CGPoint) {
        guard let top = SpaceSend.topWindow(at: grabPoint) else { return finishIgnored(number, "nothing at the grab point") }
        guard top.wid == wid.raw else {
            return finishIgnored(number, "\(wid.raw) is covered at the grab point by \(top.wid) \(top.owner)")
        }
        let description = "\(wid.raw) \(label(of: wid))"
        Task {
            let isCarried = await SpaceSend.send(number, modifiers: config.mod1, grabPoint: grabPoint) { [weak self] in
                self?.tracker.registry.windows[wid]?.isCarried == true
            }
            isSending = false
            log("send-to-desktop \(number): \(description) \(isCarried ? "carried" : "missed")")
        }
    }

    private static func activeSpaceChanges(in intents: [LayoutIntent]) -> [SpaceKey] {
        intents.compactMap { intent in
            guard case .setActiveSpace(let space, let display) = intent else { return nil }
            return SpaceKey(display: display, space: space)
        }
    }

    /// The display under the cursor, by the mouse location in global top-left coordinates.
    private func cursorDisplay() -> String? {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return nil }
        let mouse = NSEvent.mouseLocation
        let point = CGPoint(x: mouse.x, y: primaryHeight - mouse.y)
        return displays.first { $0.geom.frame.contains(point) }?.uuid
    }

    /// After a real Space switch macOS often leaves the previous app active, with no window on the new
    /// Space: the tile's focused window is focused unless macOS focused one there. One window at most,
    /// on the display under the cursor. Not during a send or a drag (a carry: macOS focuses the window).
    private func focusAfterSpaceSwitch(_ changes: [SpaceKey]) {
        guard !isSending, !Self.isMouseDown else { return }
        guard let key = changes.first(where: { $0.display == cursorDisplay() }) ?? changes.first else { return }
        readFrontWindow(token: \.spaceFocusToken) { [self] front in
            guard !isPaused, workspaces.activeSpace(on: key.display) == key.space, !isSending else { return }
            let registry = tracker.registry
            let record = front.flatMap { registry.windows[$0] }
            let target = SpaceFocus.target(
                tileFocused: workspaces.tile(key)?.focused, macFocused: front, macFocusedSpace: record?.space,
                macFocusedOnAllSpaces: record?.decision == .float(.allSpaces), activeSpace: key.space)
            guard let target else { return }
            log("space focus: \(target.raw) \(label(of: target))")
            focusWindow(target)
        }
    }

    /// The window's tile key when it is tiled on its display's active Space.
    private func activeKey(of wid: WindowID) -> SpaceKey? {
        guard let key = workspaces.space(of: wid), workspaces.activeSpace(on: key.display) == key.space else { return nil }
        return key
    }

    /// The window the frontmost app has focused now, read from AX on the app's queue and delivered
    /// on the main actor; the Registry's focus when that read fails. Read live because the Registry
    /// drops focus events for windows it holds no element for (an open panel drawn by a separate
    /// service), and a focus event can arrive late.
    private func readFrontWindow(token tokenKey: ReferenceWritableKeyPath<Controller, Int> = \.frontReadToken, then use: @escaping @MainActor (WindowID?) -> Void) {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return use(tracker.registry.focused) }
        self[keyPath: tokenKey] += 1
        let token = self[keyPath: tokenKey]
        queues.readFocusedWindow(pid: pid) { [weak self] wid in
            guard let self, token == self[keyPath: tokenKey] else { return }
            self[keyPath: tokenKey] += 1
            use(wid ?? tracker.registry.focused)
        }
        // A hung app holds its queue, and every hotkey with it: after the deadline the late result is dropped.
        Task {
            try? await Task.sleep(for: .seconds(Self.frontReadDeadline))
            guard token == self[keyPath: tokenKey] else { return }
            self[keyPath: tokenKey] += 1
            log("front window read timed out (pid \(pid))")
            use(tracker.registry.focused)
        }
    }

    // MARK: Resize mode

    /// On for the front window when it is tiled on an active Space; off when on. Anything else is ignored.
    private func toggleResizeMode(_ front: WindowID?) {
        let tiled = front.flatMap { activeKey(of: $0) == nil ? nil : $0 }
        guard resizeMode.toggle(focused: tiled) else {
            return log("toggle-resize-mode ignored: \(front.map { "\($0.raw) \(label(of: $0))" } ?? "no focused window") is not tiled on an active Space")
        }
        resizeModeChanged("toggled")
    }

    /// Moves an edge of the mode window by one step; ignored while off.
    private func resize(_ direction: Direction) {
        guard let wid = resizeMode.window else { return }
        guard let key = activeKey(of: wid) else {
            if resizeMode.windowLeft(wid) { resizeModeChanged("window left") }
            return
        }
        workspaces.focus(wid)
        let before = workspaces.layout(on: key.display)?.frames[wid]
        workspaces.resize(direction, on: key.display)
        let after = workspaces.layout(on: key.display)?.frames[wid]
        let ops = write()
        log("resize \(direction.rawValue) \(wid.raw) \(label(of: wid)): \(before.map { "\($0)" } ?? "-") -> \(after.map { "\($0)" } ?? "-"), \(ops) ops")
    }

    /// The mode's window left its display's active tile (closed, floated, carried, Space switched).
    private func exitResizeModeIfWindowLeft() {
        guard let wid = resizeMode.window, !workspaces.activeWindows.contains(wid) else { return }
        if resizeMode.windowLeft(wid) { resizeModeChanged("window left") }
    }

    /// Logs the change, redraws the borders and tells the hotkey table. `reason` is for turning off.
    private func resizeModeChanged(_ reason: String) {
        log(resizeMode.window.map { "resize mode on \($0.raw)" } ?? "resize mode off (\(reason))")
        updateBorders()
        onResizeModeChanged?(resizeMode.isOn)
    }

    private func focusedDisplay() -> String? {
        let registry = tracker.registry
        if let wid = registry.focused {
            if let key = workspaces.space(of: wid) { return key.display }
            if let center = registry.windows[wid]?.frame.map({ CGPoint(x: $0.midX, y: $0.midY) }),
                let display = displays.first(where: { $0.geom.frame.contains(center) }) {
                return display.uuid
            }
        }
        return displays.first?.uuid
    }

    private func focusWindow(_ wid: WindowID) {
        heldFocus = nil
        guard let element = tracker.element(of: wid), let pid = pids[wid] ?? tracker.registry.windows[wid]?.pid else { return }
        ownFocus = (wid, Self.now + Self.focusEchoWindow)
        writer.focus(WindowElement(element: element), pid: pid)
    }

    // MARK: Writing

    private func readDisplays() {
        displays = DisplayInfo.current(gap: config.gap, deckOffset: config.deckOffset, masterDeckOffset: config.masterDeckOffset)
        for display in displays { workspaces.setViewport(display.viewport, for: display.uuid) }
    }

    /// Writes every tile's difference from the cache, inactive Spaces included; returns the number of ops.
    @discardableResult
    private func write() -> Int {
        applyStackLimit()
        offSpaceWritten = offSpaceWritten.filter { workspaces.space(of: $0) != nil }
        var targets: [WindowID: Target] = [:]
        var offSpace: Set<WindowID> = []
        for (key, layout) in workspaces.allLayouts {
            let isActive = workspaces.activeSpace(on: key.display) == key.space
            for (wid, target) in self.targets(of: layout) {
                if isActive, offSpaceWritten.remove(wid) != nil { written[wid] = nil }
                // Windows of inactive Spaces without an element are written when their Space becomes current.
                if !isActive, tracker.element(of: wid) == nil { continue }
                if !isActive { offSpace.insert(wid) }
                targets[wid] = target
            }
        }
        animations.cancel(except: Set(targets.keys))
        for wid in offSpace where animations.isAnimating(wid) || animations.awaitsFinal(wid) {
            animations.cancel(wid)
            written[wid] = nil
        }
        let ops = FramePlan.plan(targets: targets, written: written)
        for (wid, target) in targets where ops.contains(where: { $0.window == wid }) { written[wid] = target }
        offSpaceWritten.formUnion(offSpace.intersection(ops.map(\.window)))
        let (moves, rest) = animatable(ops)
        submit(rest)
        beginAnimations(moves)
        updateBorders()
        return ops.count
    }

    /// Switches the Spaces whose stack crossed the limit since the last write, and logs them.
    private func applyStackLimit() {
        let changed = workspaces.applyStackLimit()
        for key in changed {
            guard let tile = workspaces.tile(key) else { continue }
            log("stack limit \(config.stackLimit): display \(key.display) space \(key.space) now \(name(of: tile.layout))")
        }
        orderNewDecks(changed.filter { workspaces.tile($0)?.layout == .masterDeck })
    }

    /// Takes the depth of tiles that just became master-deck from the screen, keeping their focus. A
    /// Space that is not active is left for `orderUnreadSpaces`.
    private func orderNewDecks(_ keys: [SpaceKey]) {
        let active = keys.filter { workspaces.activeSpace(on: $0.display) == $0.space }
        unorderedSpaces.formUnion(Set(keys).subtracting(active))
        guard !active.isEmpty else { return }
        let ordered = managedFrontToBack()
        for key in active {
            let focused = workspaces.tile(key)?.focused
            workspaces.orderRecency(of: key, frontToBack: ordered)
            guard let focused, workspaces.tile(key)?.focused != focused else { continue }
            workspaces.focus(focused)
        }
    }

    // MARK: Borders

    /// Redraws the borders from the plan: every window of the active tiles, by focus and mode. None
    /// while paused, while a display change or a Space transition is open.
    private func updateBorders() {
        let isHidden = isPaused || isDisplayChangeOpen || tracker.nextQuietCheck(at: Self.now) != nil
        let bordered: Set<WindowID> = isHidden ? [] : workspaces.activeWindows.union(tracker.registry.floatingBordered)
        borders.focused = activeWindow
        borders.apply(BorderPlan.colours(
            bordered: bordered, active: resizeMode.window ?? activeWindow, resizeMode: resizeMode.isOn, hidden: dragHidden,
            theme: config.borders), width: config.borders.width, allSpaces: allSpacesWindows)
    }

    /// The windows assigned to All Desktops: their border panels join every Space.
    private var allSpacesWindows: Set<WindowID> {
        Set(tracker.registry.windows.values.filter { $0.decision == .float(.allSpaces) }.map(\.id))
    }

    /// The floating windows that get a border changed (one appeared, hid or was floated). Through
    /// `refreshBorders`: when the same event buffered intents (a Space switch, Meh+T back into a tile),
    /// the tiles are stale until the flush, which redraws.
    func floatingChanged() {
        guard isStarted else { return }
        refreshBorders()
        if !pendingCentres.isEmpty { flushSoon() }
    }

    /// A window moved or was resized (SkyLight 806/807). While the button is down the user is
    /// dragging it if it is in an active tile: its border waits for the drop, and the release
    /// judges it. Otherwise the border follows.
    func windowMovedOrResized(_ wid: WindowID) {
        guard !isPaused else { return }
        let isTiled = workspaces.activeWindows.contains(wid)
        guard borders.shows(wid) || dragHidden.contains(wid) || isTiled else { return }
        guard Self.isMouseDown else {
            guard awaitingWrite.remove(wid) != nil else { return borders.place(wid) }
            return showBorders(of: [wid])
        }
        // A window iWM is gliding is written by iWM, not dragged: it is rewritten after the release like one written
        // during a drag. One whose final write is out is like any window with a write in flight.
        if animations.isAnimating(wid) {
            settleWrittenDrags([wid])
            watchDrag([wid])
        }
        let bounds = skyLight?.bounds(of: wid.raw)
        // Only a window's first move event of a press can be a click: windows iWM wrote, or that already
        // moved in this press, take the normal path, so a slow drag's half-point steps are never dropped.
        if let bounds, !writtenDuringDrag.contains(wid), !movedThisPress.contains(wid), !dragHidden.contains(wid),
            !DragBorders.isChange(bounds: bounds, known: borders.realFrame(of: wid) ?? landed[wid]) {
            return log("move event with no change while the button is down: \(wid.raw) \(label(of: wid)), not a drag")
        }
        movedThisPress.insert(wid)
        awaitingWrite.remove(wid)
        if isTiled, !writtenDuringDrag.contains(wid) { dragged.insert(wid) }
        if dragged.contains(wid) { startLive(wid) }
        // iWM never writes a floating window, so one that moves is the user's own drag.
        let isDragged = dragged.contains(wid) || !isTiled
        if dragHidden.contains(wid) || DragBorders.hides(mode: config.borders.duringDrag, isDragged: isDragged) {
            if dragHidden.insert(wid).inserted { updateBorders() }
        } else if !writtenDuringDrag.contains(wid) {
            // A written window's border follows its write target and newest result: the event may carry a half-applied frame.
            borders.place(wid)
        }
        watchMouse()
    }

    /// A window's order changed (SkyLight 808): the borders go back above their windows.
    func windowsReordered(_ wid: WindowID) {
        borders.windowReordered(wid)
    }

    /// The button came up: the hidden borders of windows with no drop to judge come back, placed
    /// from the real bounds. Those of dragged windows wait for their drop to be written.
    private func showDraggedBorders() {
        let windows = dragHidden.subtracting(dragged).subtracting(awaitingWrite)
        guard !windows.isEmpty else { return }
        showBorders(of: windows)
        log("mouse up: \(windows.count) borders shown")
    }

    private func showBorders(of windows: Set<WindowID>) {
        dragHidden.subtract(windows)
        updateBorders()
        for wid in windows.sorted() { borders.place(wid) }
    }

    private func targets(of layout: Layout) -> [WindowID: Target] {
        layout.frames.mapValues { Target.frame($0) }
    }

    /// Groups the ops by app and queues them; a window without an element is skipped and left out of the cache.
    /// Returns the windows that were queued. `isLive` marks the preview writes of an edge drag.
    @discardableResult
    private func submit(_ ops: [WindowOp], isLive: Bool = false) -> [WindowID] {
        var byPid: [Int32: [WriteJob]] = [:]
        var submitted: [WindowID] = []
        for op in ops {
            guard let (element, pid) = writeTarget(of: op.window) else { continue }
            byPid[pid, default: []].append(WriteJob(window: element, op: op, isOffSpace: activeKey(of: op.window) == nil, isLive: isLive))
            submitted.append(op.window)
        }
        for (pid, jobs) in byPid { writer.submit(jobs, pid: pid) }
        let onSpace = submitted.filter { activeKey(of: $0) != nil }
        if Self.isMouseDown { placeBorders(at: ops, of: onSpace) }
        settleWrittenDrags(onSpace)
        if Self.isMouseDown { watchDrag(onSpace) }
        return submitted
    }

    /// The window's element and app to write through; nil, logged and cleared from the write cache, when it has none.
    private func writeTarget(of wid: WindowID) -> (element: WindowElement, pid: Int32)? {
        guard let element = tracker.element(of: wid), let pid = pids[wid] ?? tracker.registry.windows[wid]?.pid else {
            log("no AX element or pid for window \(wid.raw), not written")
            written[wid] = nil
            return nil
        }
        return (WindowElement(element: element), pid)
    }

    /// While the button is down and borders stay visible during a drag, moves the border of each
    /// written window to its write target, so it moves with the write and not with the window's 806/807.
    private func placeBorders(at ops: [WindowOp], of windows: [WindowID]) {
        guard config.borders.duringDrag != .hide else { return }
        for case .setFrame(let wid, let frame) in ops where windows.contains(wid) && !dragHidden.contains(wid) {
            borders.place(wid, around: frame)
        }
    }

    /// iWM's own write supersedes a drag: a dragged window written before its drop is read is
    /// rewritten and checked like one written during the drag, and a drop read but not yet applied
    /// is discarded. Their hidden borders come back through the rewrite path or at once. A written
    /// window loses its swap target, whether its frame is still being read or already read.
    private func settleWrittenDrags(_ windows: [WindowID]) {
        let written = Set(windows)
        let draggedWritten = dragged.intersection(written)
        if !draggedWritten.isEmpty {
            dragged.subtract(draggedWritten)
            writtenDuringDrag.formUnion(draggedWritten)
            watchMouse()
        }
        for wid in written { dropTargets[wid] = nil }
        let dropsWritten = Set(pendingDrops.keys).intersection(written)
        guard !dropsWritten.isEmpty else { return }
        for wid in dropsWritten { pendingDrops[wid] = nil }
        // The drop that would have released the held focus is gone: the watcher releases it.
        if heldFocus.map(dropsWritten.contains) == true { watchMouse() }
        let hidden = dropsWritten.intersection(dragHidden).subtracting(awaitingWrite)
        if !hidden.isEmpty { showBorders(of: hidden) }
    }

    /// Remembers the windows written during a drag; the watcher writes them again once the button is up.
    private func watchDrag(_ windows: [WindowID]) {
        guard !windows.isEmpty else { return }
        writtenDuringDrag.formUnion(windows)
        dragged.subtract(windows)
        watchMouse()
    }

    /// Starts the mouse-up watcher if none runs. Polled: no event monitor, no extra permission.
    private func watchMouse() {
        guard mouseWatcher == nil else { return }
        let watcher = Task { await watchUntilReleased() }
        mouseWatcher = watcher
        Task {
            await watcher.value
            // A watcher cancelled by pause must not clear the slot of the one started after resume.
            if mouseWatcher == watcher { mouseWatcher = nil }
        }
    }

    private static var isMouseDown: Bool { NSEvent.pressedMouseButtons & 1 != 0 }

    /// How many left-button presses the session has seen; a change means a click happened between two reads.
    private static var leftMouseDowns: UInt32 {
        CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown)
    }

    /// What the cursor was over at a release: the windows under it, frontmost first, the windows
    /// being dragged then, and the press count, which shows whether another click came before the drop settled.
    private struct Release {
        let candidates: [WindowID]
        let dragged: Set<WindowID>
        let mouseDowns: UInt32
    }

    /// Waits for the button to come up, then serves its clients: the borders hidden during the
    /// drag that have no drop come back at once, a held focus with no drag behind it is applied,
    /// and the dragged and rewritten windows are served after the settle. A new drag at any point goes back to waiting. Runs again while there is more.
    private func watchUntilReleased() async {
        while !Task.isCancelled {
            while !Task.isCancelled, Self.isMouseDown { try? await Task.sleep(for: .seconds(Self.dragPoll)) }
            guard !Task.isCancelled else { return }
            movedThisPress.removeAll()
            endLive()
            let release = Release(
                candidates: WindowUnderCursor.candidates(), dragged: dragged, mouseDowns: Self.leftMouseDowns)
            showDraggedBorders()
            releaseHeldFocus()
            if !writtenDuringDrag.isEmpty || !dragged.isEmpty, await !serveRelease(release) { continue }
            guard !Task.isCancelled else { return }
            // Again for a drag that ended with no drop: nothing read, or the window written instead.
            releaseHeldFocus()
            if writtenDuringDrag.isEmpty, dragged.isEmpty { return }
        }
    }

    /// Waits for the drop to settle, then hands the dragged windows' real frames to the flush as
    /// drops and writes the windows written during the drag again, and checks once where they
    /// really are. Both are read only after the settle, so what came meanwhile (a carry after the
    /// click that started the watcher) is included; any left after the check go round again.
    /// The swap target of the dropped window is the frontmost window under the cursor at the
    /// release that was not being dragged, and only when exactly one window was dropped and no
    /// other click came during the settle.
    /// False when the button went down again (everything is kept); true when done or cancelled.
    private func serveRelease(_ release: Release) async -> Bool {
        try? await Task.sleep(for: .seconds(Self.dropSettle))
        guard !Task.isCancelled else { return true }
        if Self.isMouseDown { return false }
        guard !isPaused else { return true }
        let dropped = dragged.subtracting(writtenDuringDrag)
        dragged.removeAll()
        let windows = writtenDuringDrag.filter { workspaces.space(of: $0) != nil }
        showHiddenBorders(of: writtenDuringDrag.subtracting(windows))
        writtenDuringDrag.removeAll()
        if !windows.isEmpty { log("mouse up: rewriting \(windows.count) windows written during a drag") }
        for wid in windows { written[wid] = nil }
        for wid in dropped { dropTargets[wid] = nil }
        if dropped.count == 1, let wid = dropped.first, Self.leftMouseDowns == release.mouseDowns {
            let excluded = dropped.union(release.dragged)
            dropTargets[wid] = release.candidates.first { !excluded.contains($0) }
        }
        readDroppedFrames(dropped)
        flushUnlessBuffered()
        guard !windows.isEmpty else { return true }
        return await checkRewritten(windows)
    }

    /// Waits, then checks once where the rewritten windows really are. False when the button went
    /// down again (the windows are kept); true when done or cancelled.
    private func checkRewritten(_ windows: Set<WindowID>) async -> Bool {
        try? await Task.sleep(for: .seconds(Self.dropCheck))
        guard !Task.isCancelled else { return true }
        if Self.isMouseDown {
            writtenDuringDrag.formUnion(windows)
            return false
        }
        // A flush held by a Space transition has not rewritten them yet: wait for it (capped).
        var waited = 0.0
        while !Task.isCancelled, waited < Self.dropCheckCap, windows.contains(where: { written[$0] == nil && workspaces.space(of: $0) != nil }) {
            try? await Task.sleep(for: .seconds(Self.dragPoll))
            waited += Self.dragPoll
        }
        guard !Task.isCancelled else { return true }
        if waited > 0 { try? await Task.sleep(for: .seconds(Self.dropCheck)) }
        showHiddenBorders(of: windows)
        checkDrop(windows)
        return true
    }

    /// Shows the borders of those windows still hidden by a drag that no drop or write is waiting on.
    private func showHiddenBorders(of windows: Set<WindowID>) {
        let hidden = windows.intersection(dragHidden).subtracting(dragged).subtracting(awaitingWrite)
        guard !hidden.isEmpty else { return }
        showBorders(of: hidden)
    }

    /// Reads each dropped window's real frame into `pendingDrops`: from SkyLight, else from AX on
    /// the app's queue. A window that left the active tiles or cannot be read shows its border again.
    private func readDroppedFrames(_ windows: Set<WindowID>) {
        var unreadable: Set<WindowID> = []
        for wid in windows.sorted() {
            guard activeKey(of: wid) != nil else { unreadable.insert(wid); continue }
            if let frame = skyLight?.bounds(of: wid.raw) {
                pendingDrops[wid] = frame
                continue
            }
            if !readDroppedFrameFromAX(wid) { unreadable.insert(wid) }
        }
        for wid in unreadable { dropTargets[wid] = nil }
        showBorders(of: unreadable)
    }

    /// False if the window has no element or pid to read.
    private func readDroppedFrameFromAX(_ wid: WindowID) -> Bool {
        guard let element = tracker.element(of: wid), let pid = pid(of: wid) else { return false }
        let window = WindowElement(element: element)
        dropReads.insert(wid)
        queues.read(pid: pid, { AXWindow.frame(window.element) }) { [weak self] got in
            self?.droppedFrameRead(wid, got: got)
        }
        return true
    }

    private func droppedFrameRead(_ wid: WindowID, got: CGRect?) {
        dropReads.remove(wid)
        guard !isPaused else { return }
        guard let got, activeKey(of: wid) != nil else {
            dropTargets[wid] = nil
            showBorders(of: [wid])
            return releaseHeldFocus()
        }
        pendingDrops[wid] = got
        flushUnlessBuffered()
    }

    // MARK: Live resize

    /// `wid`, a tiled window the user is dragging, is due a preview; the display link runs until the
    /// button comes up or nothing is due for a few frames.
    private func startLive(_ wid: WindowID) {
        guard config.liveResize else { return }
        live.mark(wid)
        guard liveTicker == nil else { return }
        let screen = skyLight?.bounds(of: wid.raw).flatMap(screen(containing:)) ?? NSScreen.main
        guard let screen else { return }
        liveTicker = DisplayTicker(screen: screen) { [weak self] in self?.liveTick() }
    }

    /// The screen holding the most of `frame`, a frame in global top-left coordinates.
    private func screen(containing frame: CGRect) -> NSScreen? {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return nil }
        let area = { (screen: NSScreen) -> CGFloat in
            let top = CGRect(x: screen.frame.minX, y: primaryHeight - screen.frame.maxY, width: screen.frame.width, height: screen.frame.height)
            let overlap = top.intersection(frame)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        return NSScreen.screens.filter { area($0) > 0 }.max { area($0) < area($1) }
    }

    /// One display frame of a live drag: the preview, if one is due, written to the neighbours.
    private func liveTick() {
        guard Self.isMouseDown, !isPaused else { return endLive() }
        // As the flush: held while a display change or a Space transition is open; the preview stays due.
        guard !isDisplayChangeOpen, tracker.nextQuietCheck(at: Self.now) == nil else { return }
        switch live.tick() {
        case .wait: return
        case .idle: return stopLiveTicker()
        case .preview: previewLive()
        }
    }

    /// Previews the drag from the dragged window's frame now against the frame it landed at, and
    /// writes the neighbours that must move. The dragged window is never written. When the preview
    /// has gone (the edge is back at the start, at a minimum, or the drag became a move) after
    /// neighbours were written, they are written back to the committed layout.
    private func previewLive() {
        guard let wid = live.window, let old = landed[wid], let new = skyLight?.bounds(of: wid.raw),
            let layout = workspaces.previewDrop(wid, from: old, to: new) ?? committedLayout(of: wid)
        else { return }
        let ops = live.ops(for: layout, excluding: dragged) { [self] in writtenFrame(of: $0) }
        let submitted = Set(submit(ops, isLive: true))
        live.submitted(ops.filter { submitted.contains($0.window) }, at: Self.now)
        live.skip(ops.map(\.window).filter { !submitted.contains($0) })
    }

    /// The solved layout of the dragged window's display, once this drag has written neighbours.
    private func committedLayout(of wid: WindowID) -> Layout? {
        guard live.hasWritten, let display = workspaces.space(of: wid)?.display else { return nil }
        return workspaces.layout(on: display)
    }

    /// The newest write for a window came back: a border placed at its target is re-placed from the real bounds, as the write may not have landed.
    private func replaceBorder(of wid: WindowID) {
        guard borders.shows(wid), !dragHidden.contains(wid), !awaitingWrite.contains(wid) else { return }
        borders.place(wid)
    }

    /// A live write came back, stale or not: it is not judged, and the window may have a newer frame waiting.
    private func liveWrote(_ wid: WindowID) {
        live.finished(wid, at: Self.now)
        guard let window = live.window else { return }
        startLive(window)
    }

    private func stopLiveTicker() {
        liveTicker?.stop()
        liveTicker = nil
    }

    /// The drag is over (or paused): the link stops, the drag's line is logged and the state cleared.
    private func endLive() {
        stopLiveTicker()
        if let summary = live.summary { log(summary) }
        live = LiveResize()
    }

    // MARK: Animation

    /// Splits `ops` into the moves to animate and the ops to write at once. A window that is not
    /// animated loses any animation it had.
    private func animatable(_ ops: [WindowOp]) -> (moves: [(wid: WindowID, from: CGRect, to: CGRect)], rest: [WindowOp]) {
        guard canAnimate else {
            for op in ops { animations.cancel(op.window) }
            return ([], ops)
        }
        var moves: [(wid: WindowID, from: CGRect, to: CGRect)] = []
        var rest: [WindowOp] = []
        for op in ops {
            guard case .setFrame(let wid, let target) = op, activeKey(of: wid) != nil,
                let from = animations.current(wid) ?? landed[wid] ?? tracker.registry.windows[wid]?.frame,
                Self.isFar(from, from: target)
            else {
                animations.cancel(op.window)
                rest.append(op)
                continue
            }
            moves.append((wid, from, target))
        }
        return (moves, rest)
    }

    /// Animation is on, Reduce Motion is off and the button is up. Logs once per change of Reduce Motion.
    private var canAnimate: Bool {
        guard config.animation.enabled else { return false }
        let isReduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if isReduced, !reduceMotionLogged { log("animation skipped: Reduce Motion is on") }
        reduceMotionLogged = isReduced
        return !isReduced && !Self.isMouseDown
    }

    /// A frame over a point from another on any side.
    private static func isFar(_ a: CGRect, from b: CGRect) -> Bool {
        [a.minX - b.minX, a.minY - b.minY, a.width - b.width, a.height - b.height].contains { abs($0) > 1 }
    }

    /// Starts the moves, starts the display link if it is not running and takes the first step now.
    private func beginAnimations(_ moves: [(wid: WindowID, from: CGRect, to: CGRect)]) {
        guard !moves.isEmpty else { return }
        if !animations.isActive { animations.config = config.animation }
        for move in moves { animations.start(move.wid, from: move.from, to: move.to, at: Self.now) }
        if animationTicker == nil, let screen = animationScreen(for: moves.map(\.to)) {
            animationTicker = DisplayTicker(screen: screen) { [weak self] in self?.animationTick() }
        }
        guard animationTicker != nil else { return finishAnimations() }
        animationTick()
    }

    /// The screen of the targets with the highest refresh rate; the main screen when none holds one.
    private func animationScreen(for frames: [CGRect]) -> NSScreen? {
        frames.compactMap(screen(containing:)).max { $0.maximumFramesPerSecond < $1.maximumFramesPerSecond } ?? NSScreen.main
    }

    /// One display frame of an animation: in-between writes, and the final write of each window that is due.
    private func animationTick() {
        guard !isPaused else { return stopAnimations() }
        guard !Self.isMouseDown else {
            submitFinals(animations.finishAll(at: Self.now))
            return endAnimationsIfDone()
        }
        // As the flush: held while a display change or a Space transition is open; time keeps passing.
        guard !isDisplayChangeOpen, tracker.nextQuietCheck(at: Self.now) == nil else { return }
        cancelOffSpaceAnimations()
        let now = Self.now
        let due = animations.tick(at: now)
        let queued = Set(submitAnimation(due.steps))
        animations.submitted(due.steps.filter { queued.contains($0.window) }, at: now)
        submitFinals(due.finals)
        endAnimationsIfDone()
    }

    /// A window whose Space went inactive since its last step stops: it is written again, off Space or
    /// on return, by the flush.
    private func cancelOffSpaceAnimations() {
        let gone = animations.animating.filter { activeKey(of: $0) == nil }
        guard !gone.isEmpty else { return }
        for wid in gone {
            animations.cancel(wid)
            written[wid] = nil
        }
        flushUnlessBuffered()
    }

    /// Queues the in-between writes of an animation, without read-back; returns the windows queued.
    /// A window with no element loses its animation.
    private func submitAnimation(_ steps: [WindowOp]) -> [WindowID] {
        var byPid: [Int32: [WriteJob]] = [:]
        var queued: [WindowID] = []
        for step in steps {
            guard let (element, pid) = writeTarget(of: step.window) else { animations.cancel(step.window); continue }
            var job = WriteJob(window: element, op: step, isLive: true)
            job.isAnimation = true
            job.readsBack = false
            byPid[pid, default: []].append(job)
            queued.append(step.window)
        }
        for (pid, jobs) in byPid { writer.submit(jobs, pid: pid) }
        return queued
    }

    /// Writes the final frames as normal, judged writes; one that cannot be queued is not awaited.
    private func submitFinals(_ finals: [WindowOp]) {
        let queued = Set(submit(finals))
        for op in finals where !queued.contains(op.window) { animations.finalFinished(op.window, at: Self.now) }
    }

    /// An in-between write came back: the border goes round the frame the app has just taken.
    private func animationWrote(_ result: WriteResult) {
        animations.finished(result.wid, at: Self.now)
        guard result.isNewest, borders.shows(result.wid), case .setFrame(_, let frame) = result.op else { return }
        borders.place(result.wid, around: frame)
    }

    /// The run is over once nothing moves and every final result is back: the link stops and the run is logged.
    private func endAnimationsIfDone() {
        guard !animations.isActive else { return }
        endAnimations()
    }

    /// Drops every animation; the windows that had not finished are written again by the next flush.
    private func stopAnimations() {
        for wid in animations.cancelAll() { written[wid] = nil }
        endAnimations()
    }

    /// Ends every animation at its final frame, written as normal judged writes; the run ends with the last result.
    private func finishAnimations() {
        submitFinals(animations.finishAll(at: Self.now))
        endAnimationsIfDone()
    }

    private func endAnimations() {
        animationTicker?.stop()
        animationTicker = nil
        if let summary = animations.summary { log(summary) }
        animations = Animations(config: config.animation)
    }

    // MARK: Drops

    /// Applies the pending drops in window order; the windows the tiles change are written to their
    /// slots. Returns every dropped window with its result.
    private func applyDrops() -> [(wid: WindowID, result: DropResult)] {
        let drops = pendingDrops
        pendingDrops.removeAll()
        return drops.keys.sorted().map { wid in (wid, applyDrop(wid, to: drops[wid] ?? .null)) }
    }

    /// Applies one drop, taking and removing the window's swap target from `dropTargets`. A swap
    /// clears both windows' written targets so the write moves both to their new slots.
    private func applyDrop(_ wid: WindowID, to new: CGRect) -> DropResult {
        let onto = dropTargets.removeValue(forKey: wid)
        guard let old = landed[wid] ?? writtenFrame(of: wid) else {
            log("drop \(wid.raw) \(label(of: wid)): no earlier frame, ignored")
            return .unchanged
        }
        let result = workspaces.drop(wid, from: old, to: new, onto: onto)
        if result != .unchanged { written[wid] = nil }
        if case .swapped(let other) = result { written[other] = nil }
        log("drop \(wid.raw) \(label(of: wid)): \(EdgeDrag.classify(old: old, new: new).logText) -> \(describe(result, of: wid))")
        return result
    }

    private func writtenFrame(of wid: WindowID) -> CGRect? {
        guard case .frame(let frame)? = written[wid] else { return nil }
        return frame
    }

    private func describe(_ result: DropResult, of wid: WindowID) -> String {
        switch result {
        case .unchanged: return "unchanged"
        case .snapBack: return "snap back"
        case .moved(let key): return "moved to \(key.display)"
        case .swapped(let other): return "swapped with \(other.raw) \(label(of: other))"
        case .resized:
            guard let tile = workspaces.space(of: wid).flatMap({ workspaces.tile($0) }) else { return "resized" }
            let weights = tile.weights.map { $0.formatted(.number.precision(.fractionLength(2))) }.joined(separator: " ")
            return "resized ratio \(tile.ratio.formatted(.number.precision(.fractionLength(2)))) weights [\(weights)]"
        }
    }

    /// After the drops were written: the dropped windows' borders come back, and the ones the
    /// tiles changed, with the windows they were swapped with, are checked once, as the rewritten
    /// windows are.
    private func finishDrops(_ drops: [(wid: WindowID, result: DropResult)]) {
        var changed = Set(drops.filter { $0.result != .unchanged }.map(\.wid))
        for case (_, .swapped(let other)) in drops { changed.insert(other) }
        showBorders(of: Set(drops.map(\.wid)).subtracting(changed))
        guard !changed.isEmpty else { return }
        awaitingWrite.formUnion(changed)
        Task {
            try? await Task.sleep(for: .seconds(Self.dropCheck))
            // A new drag began: wait for its release, so nothing is written under the user's hand.
            // Windows that drag took up are judged by its own drop; the rest are finished here.
            while !Task.isCancelled, Self.isMouseDown { try? await Task.sleep(for: .seconds(Self.dragPoll)) }
            guard !Task.isCancelled, !isPaused else { return }
            let rest = changed.subtracting(dragged).subtracting(writtenDuringDrag)
            let unshown = rest.intersection(awaitingWrite)
            awaitingWrite.subtract(unshown)
            showBorders(of: unshown)
            checkDrop(rest)
        }
    }

    /// Floats each window whose learned minimum width is over the widest slot of its display: a drop
    /// on a narrower display, a carry, a gone display or a rotation can leave one.
    private func floatTooWideWindows() {
        floatedTooWide = floatedTooWide.filter { workspaces.space(of: $0) != nil }
        for wid in workspaces.tooWide where floatedTooWide.insert(wid).inserted {
            let display = workspaces.space(of: wid)?.display ?? "?"
            log("float \(wid.raw) \(label(of: wid)): too wide on \(display) (minimum width \(workspaces.minimumWidths[wid] ?? 0))")
            tracker.apply(.resizeRefused(wid))
        }
    }

    /// Reads where the windows really are, each on its app's queue, and writes again those whose
    /// origin is not where `written` says (see `dropChecked`).
    private func checkDrop(_ windows: Set<WindowID>) {
        for wid in windows.sorted() where workspaces.space(of: wid) != nil {
            // A window still gliding reads a mid-tween frame; its final write is judged like any other.
            guard !animations.isAnimating(wid), !animations.awaitsFinal(wid) else { continue }
            guard let element = tracker.element(of: wid), let pid = pid(of: wid) else { continue }
            let window = WindowElement(element: element)
            queues.read(pid: pid, { AXWindow.frame(window.element) }) { [weak self] got in
                self?.dropChecked(wid, got: got)
            }
        }
    }

    /// Only the origin: a drop moves a window, and size misses are the judge's (kitty's cell grid,
    /// height misses). Results for windows that left their tile, or after a pause, say nothing.
    private func dropChecked(_ wid: WindowID, got: CGRect?) {
        guard !isPaused, workspaces.space(of: wid) != nil, case .frame(let want)? = written[wid], let got,
            !Self.isSameOrigin(got, FramePlan.rounded(want))
        else { return }
        log("drop check \(wid.raw) \(label(of: wid)): at \(got), want \(want)")
        written[wid] = nil
        flushUnlessBuffered()
    }

    private static func isSameOrigin(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1
    }

    // MARK: Results

    private func wrote(_ result: WriteResult) {
        let wid = result.wid
        if !result.isLive, !result.isAnimation, animations.awaitsFinal(wid) {
            animations.finalFinished(wid, at: Self.now)
            endAnimationsIfDone()
        }
        guard !result.isCentre else { return centreWrote(result) }
        guard !result.isAnimation else { return animationWrote(result) }
        if result.isNewest { replaceBorder(of: wid) }
        guard !result.isLive else { return liveWrote(wid) }
        guard !result.isStale else { return dropStale(wid, isNewest: result.isNewest) }
        guard workspaces.space(of: wid) != nil else { return log("write result \(wid.raw) \(label(of: wid)): not in a tile, ignored") }
        if let error = result.error {
            guard let read = result.landed else { return writeFailed(result, error) }
            log("write error \(wid.raw) \(label(of: wid)): AXError \(error.rawValue), read back \(read)")
        }
        if result.error == nil { writeErrorJudge.forget(wid) }
        if let read = result.landed { self.landed[wid] = read }
        guard let landed = result.landed else {
            written[wid] = nil
            return log("write \(wid.raw) \(label(of: wid)): no read-back")
        }
        // Off-Space windows may take frames an on-Space window would clamp: a job submitted while its Space
        // was inactive is not judged; the window is written again on arrival.
        guard !result.isOffSpace else { return }
        if result.error == nil { wroteFine.insert(wid) }
        switch result.op {
        case .setFrame(_, let asked): judge(wid, asked: asked, landed: landed)
        }
    }

    /// A write error with no read-back clears the cache. An error counts only if it is the newest result, the window is
    /// unjudged and never written fine, no retry is pending and the result is on-Space. Such a window is
    /// written once more, then floated, so it does not stay tiled with every rewrite failing.
    private func writeFailed(_ result: WriteResult, _ error: AXError) {
        let wid = result.wid
        let text = "write error \(wid.raw) \(label(of: wid)): AXError \(error.rawValue)"
        written[wid] = nil
        guard !result.isOffSpace else { return log(text) }
        guard writeRetries[wid] == nil else { return log("\(text), retry pending") }
        guard result.isNewest else { return log(text) }
        let isJudged = resizeJudged.contains(wid) || wroteFine.contains(wid)
        switch writeErrorJudge.judge(wid, error: error.rawValue, isJudged: isJudged) {
        case .ignore:
            log(text)
        case .retry:
            log("\(text), writing again")
            retryWrite(wid)
        case .float:
            resizeJudged.insert(wid)
            log("float \(wid.raw) \(label(of: wid)): write refused (AXError \(error.rawValue))")
            tracker.apply(.resizeRefused(wid))
        }
    }

    /// Writes the window again after a pause; skipped if it left its tile meanwhile.
    private func retryWrite(_ wid: WindowID) {
        writeRetries[wid]?.cancel()
        writeRetries[wid] = Task {
            try? await Task.sleep(for: .seconds(Self.writeRetryDelay))
            guard !Task.isCancelled else { return }
            writeRetries[wid] = nil
            guard !isPaused, workspaces.space(of: wid) != nil else { return }
            written[wid] = nil
            flushUnlessBuffered()
        }
    }

    /// A centre result is not judged. One cancelled by a display change or pause is centred again.
    private func centreWrote(_ result: WriteResult) {
        let wid = result.wid
        guard result.isStale, !isPaused, config.centreFloating, tracker.registry.floatsAsStandardApp(wid)
        else { return log("centre result \(wid.raw) \(label(of: wid)): not judged") }
        pendingCentres.insert(wid)
        flushSoon()
    }

    /// A result from before a display change says nothing about where the window is now. Only the
    /// newest job's clears the cache: an older one must not clear what a newer write recorded.
    private func dropStale(_ wid: WindowID, isNewest: Bool) {
        if isNewest {
            written[wid] = nil
            scheduleStaleFlush()
        }
        staleCount += 1
        guard staleTask == nil else { return }
        staleTask = Task {
            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }
            log("stale write results dropped: \(staleCount)")
            staleCount = 0
            staleTask = nil
        }
    }

    /// One forced flush for any number of stale results; it holds while a display change is open.
    private func scheduleStaleFlush() {
        guard staleFlushTask == nil else { return }
        staleFlushTask = Task {
            try? await Task.sleep(for: .seconds(0.02))
            staleFlushTask = nil
            guard !Task.isCancelled else { return }
            flush(force: true)
        }
    }

    /// A hit marks the window judged. A minimum width (see `WidthJudge`) lays the tile out again
    /// around it and does not spend the first-resize rule; a width-only miss seen once is asked again.
    /// Any other first miss floats the window; later ones are logged and accepted.
    private func judge(_ wid: WindowID, asked: CGRect, landed: CGRect) {
        switch widthJudge.judge(wid, asked: asked, got: landed) {
        case .hit:
            resizeJudged.insert(wid)
            judgeHeight(wid, asked: asked, landed: landed)
        case .minimum(let minimum): learnMinimum(wid, minimum)
        case .retry:
            log("width miss \(wid.raw) \(label(of: wid)): got \(landed.width), asking again")
            written[wid] = nil
            flushUnlessBuffered()
        case .miss:
            guard resizeJudged.insert(wid).inserted else { return log("miss \(wid.raw) \(label(of: wid)): asked \(asked), got \(landed)") }
            log("float \(wid.raw) \(label(of: wid)): resize refused (asked \(asked), got \(landed))")
            tracker.apply(.resizeRefused(wid))
        }
    }

    /// After a width hit: a height over the ask, seen twice, is a minimum height that lays the tile out
    /// again (it never floats the window). Seen once, it is asked again.
    private func judgeHeight(_ wid: WindowID, asked: CGRect, landed: CGRect) {
        // The known minimum again (the tile's minimums did not all fit, so it was asked for less): nothing to learn.
        if let known = workspaces.minimumHeights[wid], known > 0, abs(landed.height - known) <= 1 {
            heightJudge.forget(wid)
            return
        }
        switch heightJudge.judge(wid, asked: asked, got: landed) {
        case .retry:
            log("height over \(wid.raw) \(label(of: wid)): got \(landed.height), asking again")
            retryHeight(wid)
        case .minimum(let minimum):
            log("minimum height \(wid.raw) \(label(of: wid)): \(minimum)")
            workspaces.setMinimumHeight(minimum, for: wid)
            flushUnlessBuffered()
        case .fits:
            guard let minimum = workspaces.minimumHeights[wid], minimum > 0, Self.isSameOrigin(landed, asked),
                landed.height < minimum - Self.heightSlack
            else { return logHeightMiss(wid, asked: asked, landed: landed) }
            log("minimum height cleared \(wid.raw) \(label(of: wid)): got \(landed.height) under \(minimum)")
            workspaces.setMinimumHeight(0, for: wid)
            flushUnlessBuffered()
        }
    }

    /// Writes the window again after a pause, so a resize that had not finished is not judged twice
    /// in a row; skipped if the window left its tile or a newer write happened meanwhile.
    private func retryHeight(_ wid: WindowID) {
        heightRetries[wid]?.cancel()
        let stamp = written[wid]
        heightRetries[wid] = Task {
            try? await Task.sleep(for: .seconds(Self.heightRetryDelay))
            guard !Task.isCancelled else { return }
            heightRetries[wid] = nil
            guard !isPaused, workspaces.space(of: wid) != nil, stamp != nil, written[wid] == stamp else { return }
            written[wid] = nil
            flushUnlessBuffered()
        }
    }

    /// A height miss is only logged: the window keeps its tile.
    private func logHeightMiss(_ wid: WindowID, asked: CGRect, landed: CGRect) {
        guard !((asked.height - 32)...(asked.height + 1) ~= landed.height) else { return }
        log("height miss \(wid.raw) \(label(of: wid)): asked \(asked.height), got \(landed.height)")
    }

    /// A minimum beyond the widest slot the layout can give on the window's display floats the
    /// window. Otherwise the tile takes it as a minimum width and is written again.
    private func learnMinimum(_ wid: WindowID, _ minimum: CGFloat) {
        if let display = workspaces.space(of: wid)?.display, let widest = workspaces.widestSlot(on: display),
            minimum > widest {
            log("float \(wid.raw) \(label(of: wid)): too wide (minimum width \(minimum))")
            return tracker.apply(.resizeRefused(wid))
        }
        log("minimum width \(wid.raw) \(label(of: wid)): \(minimum)")
        workspaces.setMinimumWidth(minimum, for: wid)
        flushUnlessBuffered()
    }

    /// Buffered intents flush as one batch (a tab handover's remove + insert must pair), so a write result
    /// only forces a flush when none are waiting; otherwise the scheduled flush writes the changed layout.
    private func flushUnlessBuffered() {
        guard buffer.isEmpty else { return }
        flush(force: true)
    }

    /// The window's pid, from the Registry or from when an intent naming it was buffered.
    private func pid(of wid: WindowID) -> Int32? {
        pids[wid] ?? tracker.registry.windows[wid]?.pid
    }

    private func label(of wid: WindowID) -> String {
        let registry = tracker.registry
        guard let pid = registry.windows[wid]?.pid ?? pids[wid] else { return "?" }
        return registry.apps[pid]?.name ?? "pid \(pid)"
    }

    // MARK: Dump

    /// The layout as the config names it.
    private func name(of layout: LayoutKind) -> String {
        switch layout {
        case .masterStack: return "master-stack"
        case .masterDeck: return "master-deck"
        case .deck: return "deck"
        }
    }

    /// The layout's name; for a deck, with its windows front to back, and whether the stack limit
    /// made it one.
    private func layoutLine(of tile: Tile) -> String {
        func ids(_ windows: [WindowID]) -> String { windows.map { String($0.raw) }.joined(separator: " ") }
        let name = name(of: tile.layout)
        switch tile.layout {
        case .masterStack: return name
        case .masterDeck:
            let deck = ids(tile.recency.filter { $0 != tile.master })
            return "\(name), deck front to back: \(deck)" + (tile.isAutoDeck ? " (stack limit)" : "")
        case .deck: return "\(name), front to back: " + ids(tile.recency)
        }
    }

    private func tileLines(key: SpaceKey) -> [String] {
        guard let tile = workspaces.tile(key) else { return [] }
        func describe(_ wid: WindowID) -> String {
            var text = "\(wid.raw) \(label(of: wid))"
            if wid == tile.focused { text += " focused" }
            if wid == tile.fullScreen { text += " full screen" }
            let minimums = [workspaces.minimumWidths[wid].map { ("", $0) }, workspaces.minimumHeights[wid].map { ("h", $0) }]
                .compactMap { $0 }.filter { $0.1 > 0 }.map { "\($0.0)\(Int($0.1.rounded()))" }
            if !minimums.isEmpty { text += " minimum \(minimums.joined(separator: " "))" }
            return text
        }
        let ratio = tile.ratio.formatted(.number.precision(.fractionLength(0...2)))
        return ["    layout: " + layoutLine(of: tile), "    master: " + (tile.master.map(describe) ?? "-"), "    ratio \(ratio)"]
            + tile.stack.map { "    stack: " + describe($0) }
    }
}
