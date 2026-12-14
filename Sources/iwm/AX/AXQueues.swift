import Foundation
import IWMCore

/// One serial queue per pid for every AX call on an app: writes, reads and focus calls queue
/// behind each other, so a hung app costs only its own queue and never the main actor.
@MainActor final class AXQueues {
    private var queues: [Int32: DispatchQueue] = [:]
    private var readQueues: [Int32: DispatchQueue] = [:]

    func queue(for pid: Int32) -> DispatchQueue {
        if let existing = queues[pid] { return existing }
        let created = DispatchQueue(label: "iwm.ax.\(pid)")
        queues[pid] = created
        return created
    }

    /// The app's queue for reads that must not wait behind its write batches (focus reads).
    func readQueue(for pid: Int32) -> DispatchQueue {
        if let existing = readQueues[pid] { return existing }
        let created = DispatchQueue(label: "iwm.ax.read.\(pid)")
        readQueues[pid] = created
        return created
    }

    /// Runs `work` on `queue` and delivers the result on the main actor. A read on the write queue
    /// comes after that app's queued writes.
    func read<T: Sendable>(
        on queue: DispatchQueue, _ work: @escaping @Sendable () -> T, deliver: @escaping @MainActor (T) -> Void
    ) {
        queue.async {
            let result = work()
            DispatchQueue.main.async { MainActor.assumeIsolated { deliver(result) } }
        }
    }

    /// Reads on the app's write queue, after its queued writes.
    func read<T: Sendable>(pid: Int32, _ work: @escaping @Sendable () -> T, deliver: @escaping @MainActor (T) -> Void) {
        read(on: queue(for: pid), work, deliver: deliver)
    }

    /// The id of the app's focused window; nil when it has none or the read fails. On the read queue.
    func readFocusedWindow(pid: Int32, deliver: @escaping @MainActor (WindowID?) -> Void) {
        read(on: readQueue(for: pid), { AXWindow.focusedWindow(of: pid).flatMap { AXWindow.windowID($0) } }, deliver: deliver)
    }
}
