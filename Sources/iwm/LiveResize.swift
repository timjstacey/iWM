import AppKit
import IWMCore

/// What a display tick of a live edge drag has to do.
enum LiveTick {
    /// A preview is due.
    case preview
    /// Nothing is due yet; the link keeps running.
    case wait
    /// Nothing was due for `LiveResize.idleLimit` ticks; the link can stop.
    case idle
}

/// The bookkeeping of one edge drag whose neighbours follow the edge: which window is dragged,
/// what each neighbour was last asked live, which live writes are in flight, and the counters for
/// the log line at the release.
struct LiveResize {
    /// Ticks with nothing due before the link stops.
    static let idleLimit = 10
    /// A neighbour is written again only when its frame moved by more than this many points.
    private static let tolerance: CGFloat = 1

    /// The tiled window the user is dragging; nil when no live drag is running.
    private(set) var window: WindowID?
    private var isDue = false
    private var idleTicks = 0
    /// The frame last written live to each window.
    private var sent: [WindowID: CGRect] = [:]
    /// When each window's live write was submitted, while its result is out.
    private var inFlight: [WindowID: Double] = [:]
    /// Windows with no AX element or pid, left alone for the rest of the drag.
    private var unwritable: Set<WindowID> = []
    private var ticks = 0
    private var writes = 0
    private var skipped = 0
    private var worstLatency = 0.0

    /// Marks a preview as due for the dragged window; the first window marked stays the dragged one
    /// until the drag ends, so another window's move event cannot take its place.
    mutating func mark(_ wid: WindowID) {
        window = window ?? wid
        isDue = true
        idleTicks = 0
    }

    /// What a display tick has to do.
    mutating func tick() -> LiveTick {
        guard isDue else {
            idleTicks += 1
            return idleTicks >= Self.idleLimit ? .idle : .wait
        }
        isDue = false
        idleTicks = 0
        ticks += 1
        return .preview
    }

    /// The live writes `layout` calls for: every window but the dragged ones whose frame is over a
    /// point from the last one written live to it, or from `current` if none; with neither, it is written. A window with a live
    /// write in flight is skipped and counted.
    mutating func ops(for layout: Layout, excluding dragged: Set<WindowID>, current: (WindowID) -> CGRect?) -> [WindowOp] {
        var ops: [WindowOp] = []
        for (wid, frame) in layout.frames.sorted(by: { $0.key < $1.key }) where wid != window && !dragged.contains(wid) && !unwritable.contains(wid) {
            if let last = sent[wid] ?? current(wid), !Self.isFar(frame, from: last) { continue }
            guard inFlight[wid] == nil else { skipped += 1; continue }
            ops.append(.setFrame(wid, frame))
        }
        return ops
    }

    /// Records the windows of `ops` that were not queued, so they are not tried again this drag.
    mutating func skip(_ windows: [WindowID]) {
        unwritable.formUnion(windows)
    }

    /// Records the ops that were submitted at `time`.
    mutating func submitted(_ ops: [WindowOp], at time: Double) {
        for case .setFrame(let wid, let frame) in ops {
            sent[wid] = frame
            inFlight[wid] = time
            writes += 1
        }
    }

    /// A live write's result came back, stale or not, at `time`.
    mutating func finished(_ wid: WindowID, at time: Double) {
        guard let start = inFlight.removeValue(forKey: wid) else { return }
        worstLatency = max(worstLatency, time - start)
    }

    /// True once this drag has written a neighbour live, so one that must go back is not left behind.
    var hasWritten: Bool { !sent.isEmpty }

    /// The per-drag log line; nil if no preview ran.
    var summary: String? {
        guard ticks > 0 else { return nil }
        return "live resize: \(ticks) preview ticks, \(writes) live writes, \(skipped) skipped for backpressure, worst write \(Int((worstLatency * 1000).rounded())) ms"
    }

    private static func isFar(_ a: CGRect, from b: CGRect) -> Bool {
        [a.minX - b.minX, a.minY - b.minY, a.width - b.width, a.height - b.height].contains { abs($0) > tolerance }
    }
}

/// A display link on one screen that calls `onTick` once per display frame on the main run loop.
@MainActor final class DisplayTicker: NSObject {
    private var link: CADisplayLink?
    private let onTick: () -> Void

    init(screen: NSScreen, onTick: @escaping () -> Void) {
        self.onTick = onTick
        super.init()
        let link = screen.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Stops the ticks; the link holds its target until then.
    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick() {
        onTick()
    }
}
