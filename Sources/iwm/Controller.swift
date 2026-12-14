import AppKit
import IWMCore

/// The single writer: owns the tiles, buffers the Registry's intents, and turns every change of
/// layout into AX writes through the `FrameWriter`. Only active tiles are written.
@MainActor final class Controller {
    private unowned let tracker: Tracker
    private let writer = FrameWriter()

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
    private var widthJudge = WidthJudge()
    private var isStarted = false
    private var isPaused = false
    private var wantsPause = false
    private var isAdopted = false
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
    /// The latest hotkey action that came while intents were buffered or a transition was open.
    private var pendingAction: Action?
    private var echoTask: Task<Void, Never>?
    /// Windows whose frame was written while the left mouse button was down: a drag in progress
    /// overrides AX writes, so they are written again on release.
    private var writtenDuringDrag: Set<WindowID> = []
    private var dragWatcher: Task<Void, Never>?

    private static let focusEchoWindow = 0.3
    /// How often the drag watcher looks at the mouse button.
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

    init(tracker: Tracker) {
        self.tracker = tracker
        writer.onResult = { [weak self] in self?.wrote($0) }
    }

    /// Reads the displays; call before the Tracker starts so its start-up intents find a viewport.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        defer { if wantsPause { pause() } }
        buffer = Self.adoptionBuffer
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

    /// Focuses the window if it is in an active tile; true when the tile changed.
    private func applyFocus(_ wid: WindowID) -> Bool {
        guard let key = workspaces.space(of: wid), workspaces.activeSpace(on: key.display) == key.space,
            workspaces.tile(key)?.focused != wid
        else { return false }
        if let own = ownFocus, Self.now < own.until, wid != own.wid {
            log("focus echo of \(wid.raw) ignored")
            recheckFocus(at: own.until)
            return false
        }
        workspaces.focus(wid)
        return true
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
        isDisplayChangeOpen = true
        if DisplayInfo.current() != displays { sawDisplaySetChange = true }
    }

    /// Displays settled after a change: new viewports, gone displays dropped, and every active
    /// tile written again. Windows that change tile go to the bottom of the target tile's stack.
    func displaysChanged() {
        isDisplayChangeOpen = false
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
        let isSetChanged = old != displays || sawDisplaySetChange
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
        pendingAction = action
        flush()
    }

    private func run(_ action: Action) {
        switch action {
        case .focus(let direction): moveFocus { workspaces.focus(direction, on: $0) }
        case .move(let direction): changeTile { workspaces.move(direction, on: $0) }
        case .toggleFullScreen: toggleFullScreen()
        case .toggleFloat: toggleFloat()
        case .toggleResizeMode, .exitResizeMode, .resize: log("action \(action.name) not yet wired (phase 18)")
        }
    }

    /// The menu's Pause/Resume, absolute. Before `start` it is remembered and applied then.
    func setPaused(_ paused: Bool) {
        wantsPause = paused
        guard isStarted else { return }
        if paused { pause() } else { resume() }
    }

    /// Stops flushing and writing.
    func pause() {
        guard isStarted, !isPaused else { return }
        flushTask?.cancel()
        dragWatcher?.cancel()
        dragWatcher = nil
        writtenDuringDrag.removeAll()
        pendingDisplayChange = nil
        isPaused = true
        log("controller paused")
    }

    /// Starts again from nothing: the Registry's placements are adopted as at launch.
    func resume() {
        guard isStarted, isPaused else { return }
        isPaused = false
        workspaces = Workspaces()
        written.removeAll()
        readDisplays()
        buffer = Self.adoptionBuffer
        isAdopted = false
        buffer.add(adoptionIntents(), at: Self.now)
        scheduleFlush()
        log("controller resumed")
    }

    /// Quit: waits for the writes.
    func shutdown() {
        guard isStarted else { return }
        flushTask?.cancel()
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
            !buffer.isEmpty || pendingFocus != nil || pendingAction != nil || pendingDisplayChange != nil || force
        else { return }
        let next = isDisplayChangeOpen ? Self.now + Self.displayChangeRecheck : tracker.nextQuietCheck(at: Self.now)
        if let next {
            flushTask?.cancel()
            flushTask = Task {
                try? await Task.sleep(for: .seconds(max(0.01, next - Self.now)))
                guard !Task.isCancelled else { return }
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
        let isAdopting = !isAdopted && intents.contains { if case .insert = $0 { return true } else { return false } }
        if isAdopting { intents = adoptionOrdered(intents) }
        workspaces.apply(intents)
        if isAdopting { adopt() }
        if let wid = pendingFocus {
            pendingFocus = nil
            _ = applyFocus(wid)
        }
        forgetWindowsOutsideTiles()
        let ops = write()
        if let displayChange { log("display change: \(displayChange.isChanged ? "changed" : "unchanged") \(displays.map(\.uuid)), \(ops) ops") }
        if !batch.isEmpty { log("flush: \(batch.count) buffered -> \(intents.count) intents, \(ops) ops \(intents)") }
        if let action = pendingAction {
            pendingAction = nil
            run(action)
        }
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
        for wid in pids.keys where workspaces.space(of: wid) == nil { widthJudge.forget(wid) }
        pids = pids.filter { workspaces.space(of: $0.key) != nil }
        written = written.filter { workspaces.space(of: $0.key) != nil }
        resizeJudged.formIntersection(pids.keys)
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
        let front = frontmostManaged()
        if let front { workspaces.focus(front) }
        log("adopted \(pids.count) windows, focus \(front.map { String($0.raw) } ?? "-")")
    }

    /// The front-most window (WindowServer lists on-screen windows front to back) that is in a tile.
    private func frontmostManaged() -> WindowID? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { ($0[kCGWindowNumber as String] as? UInt32).map { WindowID($0) } }
            .first { workspaces.space(of: $0) != nil }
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
    }

    /// Changes the active tile of the display under the focused window and writes. The focused
    /// window stays, so there is no AX focus call.
    private func changeTile(_ change: (String) -> Void) {
        guard let display = focusedDisplay() else { return }
        change(display)
        write()
    }

    /// Fills the display with the focused window, or puts it back; a window that now fills the
    /// display is raised after its frame write. The window is the one macOS has focused, even if
    /// its tile missed the click (an own-focus echo), and only on its display's active Space.
    private func toggleFullScreen() {
        guard let wid = frontWindow() else { return log("toggle-fullscreen ignored: no focused window") }
        guard let key = workspaces.space(of: wid), workspaces.activeSpace(on: key.display) == key.space else {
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

    /// Floats the focused window or puts it back; the Registry's intents move it out of or into its tile.
    private func toggleFloat() {
        guard let wid = frontWindow() else { return log("toggle-float ignored: no focused window") }
        guard tracker.registry.windows[wid]?.decision == .manage else {
            return log("toggle-float ignored: \(wid.raw) \(label(of: wid)) is not managed")
        }
        tracker.apply(.floatToggled(wid))
    }

    /// The window the frontmost app has focused now, read from AX; the Registry's focus when that
    /// read fails. Read live because the Registry drops focus events for windows it holds no element
    /// for (an open panel drawn by a separate service), and a focus event can arrive late.
    private func frontWindow() -> WindowID? {
        if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
            let element = AXWindow.focusedWindow(of: pid), let wid = AXWindow.windowID(element) {
            return wid
        }
        return tracker.registry.focused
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
        guard let element = tracker.element(of: wid), let pid = pids[wid] ?? tracker.registry.windows[wid]?.pid else { return }
        ownFocus = (wid, Self.now + Self.focusEchoWindow)
        writer.focus(WindowElement(element: element), pid: pid)
    }

    // MARK: Writing

    private func readDisplays() {
        displays = DisplayInfo.current()
        for display in displays { workspaces.setViewport(display.viewport, for: display.uuid) }
    }

    /// Writes every active tile's difference from the cache; returns the number of ops.
    @discardableResult
    private func write() -> Int {
        var targets: [WindowID: Target] = [:]
        for display in displays {
            guard let layout = workspaces.layout(on: display.uuid) else { continue }
            targets.merge(self.targets(of: layout)) { first, _ in first }
        }
        let ops = FramePlan.plan(targets: targets, written: written)
        for (wid, target) in targets where ops.contains(where: { $0.window == wid }) { written[wid] = target }
        submit(ops)
        return ops.count
    }

    private func targets(of layout: Layout) -> [WindowID: Target] {
        layout.frames.mapValues { Target.frame($0) }
    }

    /// Groups the ops by app and queues them; a window without an element is skipped and left out of the cache.
    private func submit(_ ops: [WindowOp]) {
        var byPid: [Int32: [WriteJob]] = [:]
        for op in ops {
            guard let element = tracker.element(of: op.window), let pid = pids[op.window] ?? tracker.registry.windows[op.window]?.pid
            else {
                log("no AX element or pid for window \(op.window.raw), not written")
                written[op.window] = nil
                continue
            }
            byPid[pid, default: []].append(WriteJob(window: WindowElement(element: element), op: op))
        }
        for (pid, jobs) in byPid { writer.submit(jobs, pid: pid) }
        if NSEvent.pressedMouseButtons & 1 != 0 { watchDrag(ops.map(\.window)) }
    }

    /// Remembers the windows written during a drag and starts the watcher that writes them again
    /// once the button is up. Polled: no event monitor, no extra permission.
    private func watchDrag(_ windows: [WindowID]) {
        guard !windows.isEmpty else { return }
        writtenDuringDrag.formUnion(windows)
        guard dragWatcher == nil else { return }
        let watcher = Task { await watchUntilDropped() }
        dragWatcher = watcher
        Task {
            await watcher.value
            // A watcher cancelled by pause must not clear the slot of the one started after resume.
            if dragWatcher == watcher { dragWatcher = nil }
        }
    }

    private static var isMouseDown: Bool { NSEvent.pressedMouseButtons & 1 != 0 }

    /// Waits for the drag to end and the drop to settle, writes the windows again, then checks once
    /// where they really are. A new drag at any point goes back to watching, keeping the windows.
    /// `writtenDuringDrag` is read only once the button is up, so writes made while the watcher
    /// waits (a carry after the click that started it) are included; any left after the check go
    /// round again.
    private func watchUntilDropped() async {
        while !Task.isCancelled {
            while !Task.isCancelled, Self.isMouseDown { try? await Task.sleep(for: .seconds(Self.dragPoll)) }
            try? await Task.sleep(for: .seconds(Self.dropSettle))
            guard !Task.isCancelled else { return }
            if Self.isMouseDown { continue }
            let windows = writtenDuringDrag.filter { workspaces.space(of: $0) != nil }
            writtenDuringDrag.removeAll()
            log("mouse up: rewriting \(windows.count) windows written during a drag")
            for wid in windows { written[wid] = nil }
            flushUnlessBuffered()
            try? await Task.sleep(for: .seconds(Self.dropCheck))
            guard !Task.isCancelled else { return }
            if Self.isMouseDown { writtenDuringDrag.formUnion(windows); continue }
            // A flush held by a Space transition has not rewritten them yet: wait for it (capped).
            var waited = 0.0
            while !Task.isCancelled, waited < Self.dropCheckCap, windows.contains(where: { written[$0] == nil && workspaces.space(of: $0) != nil }) {
                try? await Task.sleep(for: .seconds(Self.dragPoll))
                waited += Self.dragPoll
            }
            guard !Task.isCancelled else { return }
            if waited > 0 { try? await Task.sleep(for: .seconds(Self.dropCheck)) }
            checkDrop(windows)
            if writtenDuringDrag.isEmpty { return }
        }
    }

    /// Reads where the windows really are and writes again those whose origin is not where `written`
    /// says. Only the origin: a drop moves a window, and size misses are the judge's (kitty's cell grid,
    /// height misses).
    private func checkDrop(_ windows: Set<WindowID>) {
        var isOff = false
        for wid in windows.sorted() where workspaces.space(of: wid) != nil {
            guard case .frame(let want)? = written[wid], let element = tracker.element(of: wid),
                let got = AXWindow.frame(element), !Self.isSameOrigin(got, FramePlan.rounded(want))
            else { continue }
            log("drop check \(wid.raw) \(label(of: wid)): at \(got), want \(want)")
            written[wid] = nil
            isOff = true
        }
        if isOff { flushUnlessBuffered() }
    }

    private static func isSameOrigin(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1
    }

    // MARK: Results

    private func wrote(_ result: WriteResult) {
        let wid = result.wid
        guard !result.isStale else { return dropStale(wid, isNewest: result.isNewest) }
        guard workspaces.space(of: wid) != nil else { return log("write result \(wid.raw) \(label(of: wid)): not in a tile, ignored") }
        if let error = result.error {
            written[wid] = nil
            return log("write error \(wid.raw) \(label(of: wid)): AXError \(error.rawValue)")
        }
        guard let landed = result.landed else {
            written[wid] = nil
            return log("write \(wid.raw) \(label(of: wid)): no read-back")
        }
        switch result.op {
        case .setFrame(_, let asked): judge(wid, asked: asked, landed: landed)
        }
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
            logHeightMiss(wid, asked: asked, landed: landed)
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

    private func label(of wid: WindowID) -> String {
        let registry = tracker.registry
        guard let pid = registry.windows[wid]?.pid ?? pids[wid] else { return "?" }
        return registry.apps[pid]?.name ?? "pid \(pid)"
    }

    // MARK: Dump

    private func tileLines(key: SpaceKey) -> [String] {
        guard let tile = workspaces.tile(key) else { return [] }
        func describe(_ wid: WindowID) -> String {
            var text = "\(wid.raw) \(label(of: wid))"
            if wid == tile.focused { text += " focused" }
            if wid == tile.fullScreen { text += " full screen" }
            if let minimum = workspaces.minimumWidths[wid], minimum > 0 { text += " minimum \(Int(minimum.rounded()))" }
            return text
        }
        let ratio = tile.ratio.formatted(.number.precision(.fractionLength(0...2)))
        return ["    master: " + (tile.master.map(describe) ?? "-"), "    ratio \(ratio)"]
            + tile.stack.map { "    stack: " + describe($0) }
    }
}
