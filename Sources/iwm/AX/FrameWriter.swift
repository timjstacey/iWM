import AppKit
import ApplicationServices
import IWMCore

/// AXUIElement is not Sendable. A window's element crosses to its app's serial queue and is used
/// only there (and by the main actor for reads), so sharing it is safe.
struct WindowElement: @unchecked Sendable {
    let element: AXUIElement
}

/// One op for one window, with the element to write it through.
struct WriteJob: Sendable {
    let window: WindowElement
    let op: WindowOp
    /// Its tile was not on an active Space when it was submitted; its result is not judged.
    var isOffSpace = false
    /// Centres a floating window; its result is not judged as a tile write.
    var isCentre = false
    /// A preview write during an edge drag; skipped once a newer job for the window exists, and its result is not judged.
    var isLive = false
    /// An in-between frame of an animation (also `isLive`); its result is not judged.
    var isAnimation = false
    /// False when the size is left alone because it is already what the window has.
    /// False to skip the read-back and the retry: the result says only that the writes went through.
    var readsBack = true
    /// Stamped by `FrameWriter.submit`; a delayed retry is dropped once a newer job for the window exists.
    var generation: UInt64 = 0
    /// Stamped by `FrameWriter.submit`; a job from an older epoch than the writer's is skipped.
    var epoch: UInt64 = 0
}

extension WindowOp {
    var window: WindowID {
        switch self {
        case .setFrame(let wid, _): return wid
        }
    }
}

/// What a write did: the frame read back and whether the app took what was asked.
struct WriteResult: Sendable {
    let wid: WindowID
    let op: WindowOp
    let landed: CGRect?
    let isHit: Bool
    /// The first AX error of the write; nil when it went through.
    let error: AXError?
    /// Cancelled before it ran, or from an older epoch than the writer's: its outcome says nothing
    /// about where the window is now.
    var isStale = false
    /// The job's `isOffSpace`.
    var isOffSpace = false
    /// The job's `isCentre`.
    var isCentre = false
    /// The job's `isLive`.
    var isLive = false
    /// The job's `isAnimation`.
    var isAnimation = false
    /// The job's generation, from `FrameWriter.submit`.
    var generation: UInt64 = 0
    /// No newer job for the window had been submitted when the result came back; set on the main actor.
    var isNewest = true

    /// A job skipped because its epoch is over.
    static func cancelled(_ job: WriteJob) -> WriteResult {
        WriteResult(
            wid: job.op.window, op: job.op, landed: nil, isHit: false, error: nil, isStale: true, isOffSpace: job.isOffSpace,
            isCentre: job.isCentre, isLive: job.isLive, isAnimation: job.isAnimation, generation: job.generation)
    }
}

/// The writer's epoch, read on the apps' queues and bumped on the main actor.
private final class Epoch: @unchecked Sendable {
    private let lock = NSLock()
    private var value: UInt64 = 0

    var current: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func bump() {
        lock.lock()
        value += 1
        lock.unlock()
    }
}

/// The newest submitted generation per window, set on the main actor at submit and read on the
/// apps' queues; only a live job's skip check uses it, since `AppQueue.latest` is set when a queue runs the submit.
private final class Newest: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [WindowID: UInt64] = [:]

    subscript(window: WindowID) -> UInt64? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return values[window]
        }
        set {
            lock.lock()
            values[window] = newValue
            lock.unlock()
        }
    }
}

/// Writes window frames over AX on each app's queue, so a hung app never blocks the main
/// actor or another app. Results come back on the main actor through `onResult`.
@MainActor final class FrameWriter {
    /// An app's queue. `isSlow` (logged once, when the app first times out) is touched only on `queue`.
    private final class AppQueue: @unchecked Sendable {
        let queue: DispatchQueue
        var isSlow = false
        /// The newest submitted generation per window. Touched only on `queue`.
        var latest: [WindowID: UInt64] = [:]
        let epoch: Epoch
        let submitted: Newest

        init(queue: DispatchQueue, epoch: Epoch, submitted: Newest) {
            self.queue = queue
            self.epoch = epoch
            self.submitted = submitted
        }
    }

    var onResult: ((WriteResult) -> Void)?

    private let axQueues: AXQueues
    private var queues: [Int32: AppQueue] = [:]
    private var generation: UInt64 = 0
    /// The newest submitted generation per window, for telling a stale result from a superseded one.
    private var newest: [WindowID: UInt64] = [:]
    private let epoch = Epoch()
    private let newestSubmitted = Newest()

    nonisolated private static let retryDelay: DispatchTimeInterval = .milliseconds(500)

    init(queues: AXQueues) {
        axQueues = queues
    }

    /// Queues the app's ops, in order: enhanced UI off, the ops, enhanced UI back.
    func submit(_ submitted: [WriteJob], pid: Int32) {
        guard !submitted.isEmpty else { return }
        let submittedEpoch = epoch.current
        let jobs = submitted.map { job -> WriteJob in
            generation += 1
            var stamped = job
            stamped.generation = generation
            stamped.epoch = submittedEpoch
            newest[job.op.window] = generation
            newestSubmitted[job.op.window] = generation
            return stamped
        }
        let app = appQueue(pid)
        app.queue.async { [weak self] in
            for job in jobs { app.latest[job.op.window] = job.generation }
            Self.run(jobs, pid: pid, app: app, isRetry: false) { result in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        var delivered = result
                        delivered.isStale = result.isStale || submittedEpoch != self.epoch.current
                        delivered.isNewest = self.newest[result.wid] == result.generation
                        self.onResult?(delivered)
                    }
                }
            }
        }
    }

    /// Starts a new epoch: ops queued or waiting to retry from before it are skipped and reported
    /// as stale, and results already running come back stale.
    func cancelAll() {
        epoch.bump()
    }

    /// Raises the window, makes it main and activates its app; logs if the app is not frontmost
    /// 100 ms later. No AXFrontmost on the app: that brings every window of the app forward, which
    /// breaks the deck's order (research/21-focus).
    func focus(_ window: WindowElement, pid: Int32) {
        appQueue(pid).queue.async {
            let errors = [AXWindow.raise(window.element), AXWindow.makeMain(window.element)]
            if let error = errors.first(where: { $0 != .success }) { log("focus error pid \(pid): AXError \(error.rawValue)") }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    _ = NSRunningApplication(processIdentifier: pid)?.activate()
                    Self.checkFrontmost(pid)
                }
            }
        }
    }

    /// Raises the window without making it main or activating its app, which puts a background
    /// app's window directly behind the focused one (research/21-focus).
    func raise(_ window: WindowElement, pid: Int32) {
        appQueue(pid).queue.async {
            let error = AXWindow.raise(window.element)
            if error != .success { log("raise error pid \(pid): AXError \(error.rawValue)") }
        }
    }

    private static func checkFrontmost(_ pid: Int32) {
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(100)) {
            MainActor.assumeIsolated {
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier != pid else { return }
                let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "pid \(pid)"
                log("focus: \(name) not frontmost after activate")
            }
        }
    }

    /// Waits until every queue has finished what it held when called, or `timeout` seconds pass.
    func drain(timeout: Double) {
        let group = DispatchGroup()
        for app in queues.values {
            group.enter()
            app.queue.async { group.leave() }
        }
        _ = group.wait(timeout: .now() + timeout)
    }

    private func appQueue(_ pid: Int32) -> AppQueue {
        if let existing = queues[pid] { return existing }
        let created = AppQueue(queue: axQueues.queue(for: pid), epoch: epoch, submitted: newestSubmitted)
        queues[pid] = created
        return created
    }

    // MARK: On the app's queue

    /// A `cannotComplete` marks the app slow and the op is retried once, 0.5 s later, on the same queue.
    nonisolated private static func run(
        _ submitted: [WriteJob], pid: Int32, app: AppQueue, isRetry: Bool, deliver: @escaping @Sendable (WriteResult) -> Void
    ) {
        let jobs = submitted.filter { job in
            let isCurrent = job.epoch == app.epoch.current
            if !isCurrent { deliver(.cancelled(job)) }
            return isCurrent
        }
        guard !jobs.isEmpty else { return }
        let application = AXWindow.application(pid)
        let wasEnhanced = AXWindow.enhancedUI(application) == true
        if wasEnhanced { AXWindow.setEnhancedUI(application, false) }
        defer { if wasEnhanced { AXWindow.setEnhancedUI(application, true) } }

        var retries: [WriteJob] = []
        for job in jobs {
            guard job.epoch == app.epoch.current, !isSuperseded(job, on: app) else { deliver(.cancelled(job)); continue }
            let result = perform(job, timeout: AXWindow.timeout)
            guard result.error == .cannotComplete, !isRetry else { deliver(result); continue }
            if !app.isSlow { log("app pid \(pid) is slow") }
            app.isSlow = true
            retries.append(job)
        }
        guard !retries.isEmpty else { return }
        let again = retries
        app.queue.asyncAfter(deadline: .now() + retryDelay) {
            let current = again.filter { app.latest[$0.op.window] == $0.generation }
            for job in again where !current.contains(where: { $0.op.window == job.op.window }) {
                log("retry dropped for \(job.op.window.raw): a newer write was submitted")
            }
            run(current, pid: pid, app: app, isRetry: true, deliver: deliver)
        }
    }

    /// A live job for a window that has a newer job; the newer one says where the window should be.
    nonisolated private static func isSuperseded(_ job: WriteJob, on app: AppQueue) -> Bool {
        guard job.isLive, let newest = app.submitted[job.op.window] else { return false }
        return newest > job.generation
    }

    /// Origin and width took; only the height differs.
    nonisolated private static func isHeightOnlyMiss(asked: CGRect, got: CGRect) -> Bool {
        abs(got.minX - asked.minX) <= 1 && abs(got.minY - asked.minY) <= 1
            && (asked.width - 32)...(asked.width + 1) ~= got.width
    }

    nonisolated private static func perform(_ job: WriteJob, timeout: Float) -> WriteResult {
        let element = job.window.element
        switch job.op {
        case .setFrame(let wid, let rect):
            let steps = [
                { AXWindow.setPosition(element, rect.origin, timeout: timeout) },
                { AXWindow.setSize(element, rect.size, timeout: timeout) },
            ]
            let first = attempt(steps)
            guard job.readsBack else {
                return WriteResult(
                    wid: wid, op: job.op, landed: nil, isHit: false, error: first, isOffSpace: job.isOffSpace,
                    isCentre: job.isCentre, isLive: job.isLive, isAnimation: job.isAnimation, generation: job.generation)
            }
            var landed = AXWindow.frame(element, timeout: timeout)
            var error = first
            // A height-only miss is accepted (a minimum height in a short stack slot): no retry.
            if error == nil, let got = landed, !FramePlan.isHit(asked: rect, got: got),
                !isHeightOnlyMiss(asked: rect, got: got) {
                error = attempt([
                    { AXWindow.setSize(element, rect.size, timeout: timeout) },
                    { AXWindow.setPosition(element, rect.origin, timeout: timeout) },
                    { AXWindow.setSize(element, rect.size, timeout: timeout) },
                ])
                landed = AXWindow.frame(element, timeout: timeout)
            }
            let isHit = landed.map { FramePlan.isHit(asked: rect, got: $0) } ?? false
            return WriteResult(
                wid: wid, op: job.op, landed: landed, isHit: isHit, error: error, isOffSpace: job.isOffSpace,
                isCentre: job.isCentre, isLive: job.isLive, isAnimation: job.isAnimation, generation: job.generation)
        }
    }

    /// Runs the steps in order and returns the first error; nil when all went through.
    nonisolated private static func attempt(_ steps: [() -> AXError]) -> AXError? {
        for step in steps {
            let error = step()
            if error != .success { return error }
        }
        return nil
    }
}
