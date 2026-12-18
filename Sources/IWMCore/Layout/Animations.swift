import CoreGraphics

/// The bookkeeping of one animation run, from the first animated write to the last final write's
/// result: where each window is going, what it was last sent, which in-between writes are in
/// flight, and the counters for the log line at the end. Modelled on `LiveResize`.
public struct Animations {
    /// A window is not written again when its next frame is within this many points of the last one sent.
    private static let tolerance: CGFloat = 0.5

    private struct Entry {
        var from: CGRect
        var to: CGRect
        var start: Double
        /// The frame last written in between; nil before the first tick.
        var lastSent: CGRect?
    }

    public var config: AnimationConfig
    private var entries: [WindowID: Entry] = [:]
    /// When each window's in-between write was submitted, while its result is out.
    private var inFlight: [WindowID: Double] = [:]
    /// How long a final write's result is awaited: the AX timeout is 0.25 s, plus one 0.5 s retry.
    static let finalDeadline = 1.0

    /// Windows whose final write is out, with the frame of that write and when it was submitted.
    private var finalsAwaited: [WindowID: (frame: CGRect, at: Double)] = [:]
    private var runStart: Double?
    private var ticks = 0
    private var writes = 0
    private var skipped = 0
    private var worstLatency = 0.0
    private var writesPerWindow: [WindowID: Int] = [:]
    private var finalsSubmitted = 0
    private var lastFinalBack: Double?
    private var finalsTimedOut = 0

    public init(config: AnimationConfig = AnimationConfig()) {
        self.config = config
    }

    private var duration: Double { Double(config.durationMs) / 1000 }

    /// Starts moving `wid` from `from` to `to` at `time`. A window already animating restarts from the
    /// last frame sent to it, or from where it is by now if none was; one whose final write is out, from that frame.
    public mutating func start(_ wid: WindowID, from: CGRect, to: CGRect, at time: Double) {
        runStart = runStart ?? time
        writesPerWindow[wid] = writesPerWindow[wid] ?? 0
        var origin = from
        if let old = entries[wid] { origin = old.lastSent ?? frame(of: old, at: time) }
        else if let final = finalsAwaited[wid] { origin = final.frame }
        entries[wid] = Entry(from: origin, to: to, start: time, lastSent: entries[wid]?.lastSent)
    }

    /// What is due at `now`: an in-between write per window that has moved and has none in flight, and
    /// the final frame of every window whose time is up. Finals awaited longer than `finalDeadline` are dropped.
    public mutating func tick(at now: Double) -> (steps: [WindowOp], finals: [WindowOp]) {
        dropOverdueFinals(at: now)
        var steps: [WindowOp] = []
        var finals: [WindowOp] = []
        for (wid, entry) in entries.sorted(by: { $0.key < $1.key }) {
            if now - entry.start >= duration {
                finals.append(.setFrame(wid, entry.to))
                entries[wid] = nil
                finalsAwaited[wid] = (entry.to, now)
                finalsSubmitted += 1
                continue
            }
            guard inFlight[wid] == nil else { skipped += 1; continue }
            let next = frame(of: entry, at: now)
            // Before the first write the window is where it started, rounded as the tween rounds.
            let sent = entry.lastSent ?? Tween.frame(from: entry.from, to: entry.from, progress: 0)
            if Self.isNear(next, sent) { continue }
            steps.append(.setFrame(wid, next))
        }
        if !steps.isEmpty || !finals.isEmpty { ticks += 1 }
        return (steps, finals)
    }

    /// Stops `wid`'s animation without a final frame: the caller writes the window another way.
    public mutating func cancel(_ wid: WindowID) {
        entries[wid] = nil
    }

    /// Stops the animation of every window not in `kept`, without a final frame: they left their tiles.
    /// A final write already out stays awaited.
    public mutating func cancel(except kept: Set<WindowID>) {
        for wid in entries.keys where !kept.contains(wid) { entries[wid] = nil }
    }

    /// Every window still moving, ended now: the final frames to write.
    public mutating func finishAll(at time: Double) -> [WindowOp] {
        var finals: [WindowOp] = []
        for (wid, entry) in entries.sorted(by: { $0.key < $1.key }) {
            finals.append(.setFrame(wid, entry.to))
            finalsAwaited[wid] = (entry.to, time)
            finalsSubmitted += 1
        }
        entries.removeAll()
        return finals
    }

    /// Records the in-between writes that were submitted at `time`.
    public mutating func submitted(_ steps: [WindowOp], at time: Double) {
        for case .setFrame(let wid, let frame) in steps {
            entries[wid]?.lastSent = frame
            inFlight[wid] = time
            writes += 1
            writesPerWindow[wid, default: 0] += 1
        }
    }

    /// An in-between write's result came back, stale or not, at `time`.
    public mutating func finished(_ wid: WindowID, at time: Double) {
        guard let start = inFlight.removeValue(forKey: wid) else { return }
        worstLatency = max(worstLatency, time - start)
    }

    /// Stops awaiting the finals submitted more than `finalDeadline` before `now`; they are counted as timed out.
    private mutating func dropOverdueFinals(at now: Double) {
        let overdue = finalsAwaited.filter { now - $0.value.at > Self.finalDeadline }.keys
        for wid in overdue { finalsAwaited[wid] = nil }
        finalsTimedOut += overdue.count
    }

    /// A final write's result came back, or the final could not be queued, at `time`.
    public mutating func finalFinished(_ wid: WindowID, at time: Double) {
        guard finalsAwaited.removeValue(forKey: wid) != nil else { return }
        lastFinalBack = time
    }

    /// True while a window is moving or a final write's result is out.
    public var isActive: Bool { !entries.isEmpty || !finalsAwaited.isEmpty }

    /// Where an animating window is by now as far as iWM knows: the frame last sent to it, or its start;
    /// the frame of its final write while that result is out.
    public func current(_ wid: WindowID) -> CGRect? {
        entries[wid].map { $0.lastSent ?? $0.from } ?? finalsAwaited[wid]?.frame
    }

    /// The windows with frames still to be written in between, in window order.
    public var animating: [WindowID] { entries.keys.sorted() }

    /// True while `wid` has frames still to be written in between.
    public func isAnimating(_ wid: WindowID) -> Bool { entries[wid] != nil }

    /// True while `wid`'s final write is out.
    public func awaitsFinal(_ wid: WindowID) -> Bool { finalsAwaited[wid] != nil }

    /// Drops every animation and returns the windows that had not finished (still moving, or final
    /// result out), which the caller must write again.
    public mutating func cancelAll() -> [WindowID] {
        let unfinished = Set(entries.keys).union(finalsAwaited.keys).sorted()
        entries.removeAll()
        inFlight.removeAll()
        finalsAwaited.removeAll()
        return unfinished
    }

    /// The per-run log line; nil if nothing was animated.
    public var summary: String? {
        guard let runStart, !writesPerWindow.isEmpty else { return nil }
        let counts = writesPerWindow.values.sorted()
        let timedOut = finalsTimedOut > 0 ? ", \(finalsTimedOut) finals timed out" : ""
        let lastBack = lastFinalBack.map { "\(Self.ms($0 - runStart)) ms" } ?? "n/a"
        return "animation: \(counts.count) windows, \(config.durationMs) ms, "
            + "\(ticks) ticks, \(writes) in-between writes, \(skipped) skipped for backpressure, worst write \(Self.ms(worstLatency)) ms, "
            + "writes per window min \(counts[0]) median \(counts[counts.count / 2]), "
            + "\(finalsSubmitted) finals, last final back after \(lastBack)\(timedOut)"
    }

    /// The eased frame of `entry` at `time`.
    private func frame(of entry: Entry, at time: Double) -> CGRect {
        Tween.frame(from: entry.from, to: entry.to, progress: (time - entry.start) / duration)
    }

    private static func isNear(_ a: CGRect, _ b: CGRect) -> Bool {
        [a.minX - b.minX, a.minY - b.minY, a.maxX - b.maxX, a.maxY - b.maxY].allSatisfy { abs($0) <= tolerance }
    }

    private static func ms(_ seconds: Double) -> Int {
        Int((seconds * 1000).rounded())
    }
}
