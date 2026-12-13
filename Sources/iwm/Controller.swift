import AppKit
import IWMCore

/// The single writer: owns the strips, buffers the Registry's intents, and turns every change of
/// layout into AX writes through the `FrameWriter`. Only active strips are written.
@MainActor final class Controller {
    private unowned let tracker: Tracker
    private let writer = FrameWriter()

    private var workspaces = Workspaces()
    private var displays: [DisplayInfo] = []
    private var buffer = IntentBuffer()
    private var flushTask: Task<Void, Never>?
    /// What was last written (or asked) per window.
    private var written: [WindowID: Target] = [:]
    /// Title band per window; unknown until its first park.
    private var bands: [WindowID: CGFloat] = [:]
    /// The newest probe park per window: the spot asked for and the display it belongs to.
    /// The display and side of each window's latest park target, for putting it back when it leaves.
    private var parkedAt: [WindowID: (display: String, side: Side)] = [:]
    private var probes: [WindowID: (home: DisplayGeom, asked: CGPoint)] = [:]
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
    /// (a display that left and returned moved the parked windows).
    private var sawDisplaySetChange = false
    /// The `.park` entries of `written` from before a display change cleared it, for `unparkLeavers`
    /// in the flush that applies the change.
    private var parkedBeforeChange: [WindowID: Target] = [:]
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

    private static let focusEchoWindow = 0.3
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

    /// Focuses the window's column if it is in an active strip; true when the strip changed.
    private func applyFocus(_ wid: WindowID) -> Bool {
        guard let key = workspaces.space(of: wid), workspaces.activeSpace(on: key.display) == key.space,
            workspaces.strip(key)?.focusedWindow != wid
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
        // Paused: the restore writes and their retries must still run.
        if !isPaused { writer.cancelAll() }
        isDisplayChangeOpen = true
        if DisplayInfo.current() != displays { sawDisplaySetChange = true }
    }

    /// Displays settled after a change: new viewports, gone displays dropped, and every active
    /// strip written again. Windows that change strip go to the right end of the target strip.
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
            parkedBeforeChange.merge(written.filter { if case .park = $0.value { return true } else { return false } }) { _, new in new }
            written.removeAll()
        }
        pendingDisplayChange = DisplayChange(before: before, isChanged: isChanged)
        flush(force: true)
    }

    private func dropDisplay(_ uuid: String) {
        let windows = workspaces.removeDisplay(uuid)
        parkedAt = parkedAt.filter { $0.value.display != uuid }
        log("display \(uuid) gone: \(windows.count) windows leave its strips")
    }

    // MARK: From the menu and hotkeys

    func perform(_ action: Action) {
        guard isStarted, !isPaused else { return }
        pendingAction = action
        flush()
    }

    private func run(_ action: Action) {
        switch action {
        case .focusColumnLeft: moveFocus { workspaces.focusLeft(on: $0) }
        case .focusColumnRight: moveFocus { workspaces.focusRight(on: $0) }
        case .moveColumnLeft: changeStrip { workspaces.moveLeft(on: $0) }
        case .moveColumnRight: changeStrip { workspaces.moveRight(on: $0) }
        case .toggleMaximizeColumn: changeStrip { workspaces.toggleMaximize(on: $0) }
        }
    }

    /// The menu's Pause/Resume, absolute. Before `start` it is remembered and applied then.
    func setPaused(_ paused: Bool) {
        wantsPause = paused
        guard isStarted else { return }
        if paused { pause() } else { resume() }
    }

    /// Stops flushing and writing and puts the parked windows of the active strips back on screen.
    func pause() {
        guard isStarted, !isPaused else { return }
        flushTask?.cancel()
        pendingDisplayChange = nil
        isPaused = true
        restoreParked()
        log("controller paused")
    }

    /// Starts again from nothing: the Registry's placements are adopted as at launch.
    func resume() {
        guard isStarted, isPaused else { return }
        isPaused = false
        workspaces = Workspaces()
        written.removeAll()
        parkedBeforeChange = [:]
        readDisplays()
        buffer = Self.adoptionBuffer
        isAdopted = false
        buffer.add(adoptionIntents(), at: Self.now)
        scheduleFlush()
        log("controller resumed")
    }

    /// Quit: parked windows back on screen, then waits for the writes.
    func shutdown() {
        guard isStarted else { return }
        flushTask?.cancel()
        if !isPaused { restoreParked() }
        writer.drain(timeout: 1)
    }

    /// The active strip of each display, columns in order, for the state dump.
    func dumpStrips(displayNames: [String: String]) -> String {
        var lines = ["Strips", "  workspaces displays: \(workspaces.displays.map { displayNames[$0] ?? $0 }.joined(separator: ", "))"]
        for display in displays {
            guard let space = workspaces.activeSpace(on: display.uuid) else { continue }
            let key = SpaceKey(display: display.uuid, space: space)
            lines.append("  \(displayNames[display.uuid] ?? display.uuid) Space \(space)")
            lines += columnLines(key: key, layout: workspaces.layout(on: display.uuid))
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

    /// The strips before a display change was applied, for ordering the windows that change strip.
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
        // After a display change the windows of a gone display are placed by the strips from before it.
        // Windows `setViewport` took from the queue while the displays were read are in live strips only.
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
        forgetWindowsOutsideStrips()
        let ops = write()
        if let displayChange { log("display change: \(displayChange.isChanged ? "changed" : "unchanged") \(displays.map(\.uuid)), \(ops) ops") }
        if !batch.isEmpty { log("flush: \(batch.count) buffered -> \(intents.count) intents, \(ops) ops \(intents)") }
        if let action = pendingAction {
            pendingAction = nil
            run(action)
        }
    }

    /// A queued window has no strip, so a buffered remove of it would net to nothing: dequeue it here.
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
            index: { wid in before.space(of: wid).flatMap { before.strip($0)?.windows.firstIndex(of: wid) } },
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

    /// A parked window that left every strip is put back on screen before it is forgotten. A closed
    /// window has no element and is skipped.
    private func unparkLeavers() {
        let candidates = parkedBeforeChange.merging(written) { _, new in new }
        parkedBeforeChange = [:]
        for (wid, target) in candidates.sorted(by: { $0.key < $1.key }) where workspaces.space(of: wid) == nil {
            guard case .park(_, let size) = target, let at = parkedAt[wid], tracker.element(of: wid) != nil,
                let display = displays.first(where: { $0.uuid == at.display })
            else { continue }
            let origins = restoreOrigins([wid: ParkedWindow(size: size, side: at.side)], viewport: display.viewport)
            guard let origin = origins[wid] else { continue }
            log("unpark \(wid.raw) \(label(of: wid)): left the strip")
            submit([.park(wid, origin: origin, size: nil)], isRestore: true)
        }
    }

    private func forgetWindowsOutsideStrips() {
        unparkLeavers()
        parkedAt = parkedAt.filter { workspaces.space(of: $0.key) != nil }
        for wid in pids.keys where workspaces.space(of: wid) == nil { widthJudge.forget(wid) }
        pids = pids.filter { workspaces.space(of: $0.key) != nil }
        written = written.filter { workspaces.space(of: $0.key) != nil }
        bands = bands.filter { workspaces.space(of: $0.key) != nil }
        probes = probes.filter { workspaces.space(of: $0.key) != nil }
        resizeJudged.formIntersection(pids.keys)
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

    /// The first flush inserts each Space's windows in their current left-to-right order.
    private func adoptionOrdered(_ intents: [LayoutIntent]) -> [LayoutIntent] {
        var inserts: [SpaceKey: [WindowID]] = [:]
        var others: [LayoutIntent] = []
        for intent in intents {
            guard case .insert(let wid, let key) = intent else { others.append(intent); continue }
            inserts[key, default: []].append(wid)
        }
        let frames = tracker.registry.windows.mapValues(\.frame)
        let ordered = inserts.keys.sorted { ($0.display, $0.space) < ($1.display, $1.space) }.flatMap { key in
            adoptionOrder(Dictionary(uniqueKeysWithValues: inserts[key, default: []].map { ($0, frames[$0] ?? nil) }))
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

    /// The front-most window (WindowServer lists on-screen windows front to back) that is in a strip.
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
            let wid = workspaces.strip(SpaceKey(display: display, space: space))?.focusedWindow
        else { return }
        focusWindow(wid)
    }

    /// Changes the active strip of the display under the focused window and writes. The focused
    /// window stays, so there is no AX focus call.
    private func changeStrip(_ change: (String) -> Void) {
        guard let display = focusedDisplay() else { return }
        change(display)
        write()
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

    /// Writes every active strip's difference from the cache; returns the number of ops.
    @discardableResult
    private func write() -> Int {
        var targets: [WindowID: Target] = [:]
        for (index, display) in displays.enumerated() {
            guard let layout = workspaces.layout(on: display.uuid) else { continue }
            targets.merge(self.targets(of: layout, on: index)) { first, _ in first }
        }
        let ops = FramePlan.plan(targets: targets, written: written)
        for (wid, target) in targets where ops.contains(where: { $0.window == wid }) { written[wid] = target }
        submit(ops)
        return ops.count
    }

    private func targets(of layout: Layout, on index: Int) -> [WindowID: Target] {
        let display = displays[index]
        var result = layout.frames.mapValues { Target.frame($0) }
        for (wid, parked) in layout.parked {
            let size = CGSize(width: parked.size.width.rounded(), height: parked.size.height.rounded())
            let origin = parkedOrigin(
                size: size, side: parked.side, displays: displays.map(\.geom), home: index,
                viewport: display.viewport, titleBand: bands[wid] ?? Self.defaultBand)
            result[wid] = .park(origin: origin, size: size)
            parkedAt[wid] = (display.uuid, parked.side)
        }
        return result
    }

    private static let defaultBand: CGFloat = 52

    /// Groups the ops by app and queues them (`isRestore`: they survive a display change's cancel); a window without an element is skipped and left out of the cache.
    private func submit(_ ops: [WindowOp], isRestore: Bool = false) {
        var byPid: [Int32: [WriteJob]] = [:]
        for op in ops {
            guard let element = tracker.element(of: op.window), let pid = pids[op.window] ?? tracker.registry.windows[op.window]?.pid
            else {
                log("no AX element or pid for window \(op.window.raw), not written")
                written[op.window] = nil
                continue
            }
            byPid[pid, default: []].append(WriteJob(window: WindowElement(element: element), op: probing(op), isRestore: isRestore))
        }
        for (pid, jobs) in byPid { writer.submit(jobs, pid: pid) }
    }

    /// A park of a window with an unknown title band asks for the probe spot instead. Any newer op
    /// for the window makes an older probe's result useless.
    private func probing(_ op: WindowOp) -> WindowOp {
        probes[op.window] = nil
        guard case .park(let wid, let origin, let size) = op, bands[wid] == nil, let key = workspaces.space(of: wid),
            let home = displays.first(where: { $0.uuid == key.display })?.geom,
            let probe = titleBandProbe(spot: origin, home: home)
        else { return op }
        probes[wid] = (home, probe)
        return .park(wid, origin: probe, size: size)
    }

    // MARK: Results

    private func wrote(_ result: WriteResult) {
        let wid = result.wid
        guard !result.isStale else { return dropStale(wid, isNewest: result.isNewest) }
        if let error = result.error {
            written[wid] = nil
            probes[wid] = nil
            return log("write error \(wid.raw) \(label(of: wid)): AXError \(error.rawValue)")
        }
        guard let landed = result.landed else {
            written[wid] = nil
            probes[wid] = nil
            return log("write \(wid.raw) \(label(of: wid)): no read-back")
        }
        switch result.op {
        case .setFrame(_, let asked): judge(wid, asked: asked, landed: landed)
        case .park(_, let origin, _): learnBand(wid, asked: origin, landed: landed)
        }
    }

    /// A result from before a display change says nothing about where the window is now. Only the
    /// newest job's clears the cache: an older one must not clear what a newer write recorded.
    private func dropStale(_ wid: WindowID, isNewest: Bool) {
        if isNewest {
            written[wid] = nil
            probes[wid] = nil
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

    /// A hit marks the window judged. A minimum width (see `WidthJudge`) lays the strip out again
    /// around it and does not spend the first-resize rule; a width-only miss seen once is asked again.
    /// Any other first miss floats the window; later ones are logged and accepted.
    private func judge(_ wid: WindowID, asked: CGRect, landed: CGRect) {
        switch widthJudge.judge(wid, asked: asked, got: landed) {
        case .hit: resizeJudged.insert(wid)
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

    /// A minimum beyond the viewport's `w − g` floats the window: below that it still fits the display's
    /// visible frame. Otherwise the column takes it (capped at `w − 2g`) and the strip is written again.
    private func learnMinimum(_ wid: WindowID, _ minimum: CGFloat) {
        if let viewport = workspaces.space(of: wid).flatMap({ workspaces.viewport(for: $0.display) }),
            minimum > viewport.frame.width - viewport.gap {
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

    /// The probe's read-back is the title band; the cache gets the spot recomputed with it.
    private func learnBand(_ wid: WindowID, asked: CGPoint, landed: CGRect) {
        guard let probe = probes[wid], probe.asked == asked else { return }
        probes[wid] = nil
        let band = learnedTitleBand(home: probe.home, landedY: landed.minY)
        bands[wid] = band
        log("title band \(wid.raw) \(label(of: wid)): \(band)")
        guard case .park(_, let size)? = written[wid], let key = workspaces.space(of: wid),
            let index = displays.firstIndex(where: { $0.uuid == key.display }),
            let parked = workspaces.layout(on: key.display)?.parked[wid]
        else { return }
        let recomputed = parkedOrigin(
            size: size, side: parked.side, displays: displays.map(\.geom), home: index,
            viewport: displays[index].viewport, titleBand: band)
        written[wid] = .park(origin: landed.origin, size: size)
        guard abs(recomputed.x - landed.minX) > 1 || abs(recomputed.y - landed.minY) > 1, buffer.isEmpty else { return }
        flush(force: true)
    }

    private func label(of wid: WindowID) -> String {
        let registry = tracker.registry
        guard let pid = registry.windows[wid]?.pid ?? pids[wid] else { return "?" }
        return registry.apps[pid]?.name ?? "pid \(pid)"
    }

    // MARK: Pause and quit

    /// Every parked window of every strip, on any Space, and every window written as parked and still
    /// in a strip, goes to `restoreOrigins`, keeping its size.
    private func restoreParked() {
        var parked: [String: [WindowID: ParkedWindow]] = [:]
        for (key, strip) in workspaces.allStrips {
            guard let viewport = workspaces.viewport(for: key.display) else { continue }
            for (wid, window) in Solver.solve(strip, in: viewport).parked {
                let size = CGSize(width: window.size.width.rounded(), height: window.size.height.rounded())
                parked[key.display, default: [:]][wid] = ParkedWindow(size: size, side: window.side)
            }
        }
        for (wid, target) in written {
            guard case .park(_, let size) = target, let key = workspaces.space(of: wid) else { continue }
            let side = parked[key.display]?[wid]?.side ?? .left
            parked[key.display, default: [:]][wid] = ParkedWindow(size: size, side: side)
        }
        for display in displays {
            guard let windows = parked[display.uuid] else { continue }
            let origins = restoreOrigins(windows, viewport: display.viewport)
            submit(origins.sorted { $0.key < $1.key }.map { .park($0.key, origin: $0.value, size: nil) }, isRestore: true)
        }
        written.removeAll()
    }

    // MARK: Dump

    private func columnLines(key: SpaceKey, layout: Layout?) -> [String] {
        guard let strip = workspaces.strip(key) else { return [] }
        return strip.columns.enumerated().map { index, column in
            let wids = column.windows
            var line = "    \(index + 1). " + wids.map { "\($0.raw) \(label(of: $0))" }.joined(separator: ", ")
            line += " width \(column.width.formatted(.number.precision(.fractionLength(0...2))))"
            if column.minimumWidth > 0 { line += " minimum \(Int(column.minimumWidth.rounded()))" }
            if column.width == 1 { line += " full" }
            if index == strip.focusedIndex { line += " focused" }
            if let parked = wids.first.flatMap({ layout?.parked[$0] }) { line += " parked \(parked.side)" }
            return line
        }
    }
}
