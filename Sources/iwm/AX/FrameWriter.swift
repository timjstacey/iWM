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
    /// Stamped by `FrameWriter.submit`; a delayed retry is dropped once a newer job for the window exists.
    var generation: UInt64 = 0
}

extension WindowOp {
    var window: WindowID {
        switch self {
        case .setFrame(let wid, _), .park(let wid, _, _): return wid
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
}

/// Writes window frames over AX, one serial queue per pid, so a hung app never blocks the main
/// actor or another app. Results come back on the main actor through `onResult`.
@MainActor final class FrameWriter {
    /// An app's queue. `isSlow` (logged once, when the app first times out) is touched only on `queue`.
    private final class AppQueue: @unchecked Sendable {
        let queue: DispatchQueue
        var isSlow = false
        /// The newest submitted generation per window. Touched only on `queue`.
        var latest: [WindowID: UInt64] = [:]

        init(pid: Int32) {
            queue = DispatchQueue(label: "iwm.ax.\(pid)")
        }
    }

    var onResult: ((WriteResult) -> Void)?

    private var queues: [Int32: AppQueue] = [:]
    private var generation: UInt64 = 0

    nonisolated private static let retryDelay: DispatchTimeInterval = .milliseconds(500)

    /// Queues the app's ops, in order: enhanced UI off, the ops, enhanced UI back.
    func submit(_ submitted: [WriteJob], pid: Int32) {
        guard !submitted.isEmpty else { return }
        let jobs = submitted.map { job -> WriteJob in
            generation += 1
            var stamped = job
            stamped.generation = generation
            return stamped
        }
        let app = appQueue(pid)
        app.queue.async { [weak self] in
            for job in jobs { app.latest[job.op.window] = job.generation }
            Self.run(jobs, pid: pid, app: app, isRetry: false) { result in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.onResult?(result) } }
            }
        }
    }

    /// Raises the window, makes it main, sets its app frontmost and activates it; logs if the app
    /// is not frontmost 100 ms later.
    func focus(_ window: WindowElement, pid: Int32) {
        appQueue(pid).queue.async {
            let errors = [
                AXWindow.raise(window.element), AXWindow.makeMain(window.element),
                AXWindow.setFrontmost(AXWindow.application(pid)),
            ]
            if let error = errors.first(where: { $0 != .success }) { log("focus error pid \(pid): AXError \(error.rawValue)") }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    _ = NSRunningApplication(processIdentifier: pid)?.activate()
                    Self.checkFrontmost(pid)
                }
            }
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
        let created = AppQueue(pid: pid)
        queues[pid] = created
        return created
    }

    // MARK: On the app's queue

    /// A `cannotComplete` marks the app slow and the op is retried once, 0.5 s later, on the same queue.
    nonisolated private static func run(
        _ jobs: [WriteJob], pid: Int32, app: AppQueue, isRetry: Bool, deliver: @escaping @Sendable (WriteResult) -> Void
    ) {
        let application = AXWindow.application(pid)
        let wasEnhanced = AXWindow.enhancedUI(application) == true
        if wasEnhanced { AXWindow.setEnhancedUI(application, false) }
        defer { if wasEnhanced { AXWindow.setEnhancedUI(application, true) } }

        var retries: [WriteJob] = []
        for job in jobs {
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

    nonisolated private static func perform(_ job: WriteJob, timeout: Float) -> WriteResult {
        let element = job.window.element
        switch job.op {
        case .setFrame(let wid, let rect):
            let first = attempt([
                { AXWindow.setPosition(element, rect.origin, timeout: timeout) },
                { AXWindow.setSize(element, rect.size, timeout: timeout) },
            ])
            var landed = AXWindow.frame(element, timeout: timeout)
            var error = first
            if error == nil, let got = landed, !FramePlan.isHit(asked: rect, got: got) {
                error = attempt([
                    { AXWindow.setSize(element, rect.size, timeout: timeout) },
                    { AXWindow.setPosition(element, rect.origin, timeout: timeout) },
                    { AXWindow.setSize(element, rect.size, timeout: timeout) },
                ])
                landed = AXWindow.frame(element, timeout: timeout)
            }
            let isHit = landed.map { FramePlan.isHit(asked: rect, got: $0) } ?? false
            return WriteResult(wid: wid, op: job.op, landed: landed, isHit: isHit, error: error)
        case .park(let wid, let origin, let size):
            let error = attempt(
                (size.map { size in [{ AXWindow.setSize(element, size, timeout: timeout) }] } ?? [])
                    + [{ AXWindow.setPosition(element, origin, timeout: timeout) }])
            return WriteResult(wid: wid, op: job.op, landed: AXWindow.frame(element, timeout: timeout), isHit: error == nil, error: error)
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
