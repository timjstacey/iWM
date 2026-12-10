/// Tracks Space transitions and display reconfigurations so the Tracker knows when the system is quiet.
/// Times are seconds on one monotonic clock.
public struct Settle: Equatable, Sendable {
    /// Quiet needed after the last signal or window activity once an end signal came.
    public var quiet: Double
    /// Longest settling after the last display signal once an end signal came.
    public var cap: Double
    /// Longest settling after the last display signal when no end signal has come.
    public var beganCap: Double
    /// An unmatched transition counts as closed after this long.
    public var transitionCap: Double

    private var transitions: [UInt32: Double] = [:]
    private var lastSignal: Double?
    private var lastActivity: Double?
    private var isPending = false
    private var endSeen = false

    public init(quiet: Double = 0.3, cap: Double = 1.5, beganCap: Double = 3.0, transitionCap: Double = 1.5) {
        self.quiet = quiet
        self.cap = cap
        self.beganCap = beganCap
        self.transitionCap = transitionCap
    }

    public mutating func record(_ event: WindowEvent, at time: Double) {
        switch event {
        case .transitionBegan(let id): transitions[id] = time
        case .transitionEnded(let id): transitions[id] = nil
        case .activeSpaceChanged: transitions.removeAll()
        case .displayReconfigurationBegan: recordDisplaySignal(at: time, isEnd: false)
        case .displayReconfigurationEnded: recordDisplaySignal(at: time, isEnd: true)
        case .moved, .resized: lastActivity = time
        default: break
        }
    }

    public func inTransition(at time: Double) -> Bool {
        transitionDeadline(at: time) != nil
    }

    public func displaysSettling(at time: Double) -> Bool {
        guard let deadline = displayDeadline() else { return false }
        return time < deadline
    }

    public func isQuiet(at time: Double) -> Bool {
        !inTransition(at: time) && !displaysSettling(at: time)
    }

    /// The earliest time `isQuiet` may turn true; nil if it is quiet now.
    public func nextCheck(at time: Double) -> Double? {
        let display = displaysSettling(at: time) ? displayDeadline() : nil
        return [transitionDeadline(at: time), display].compactMap { $0 }.max()
    }

    /// True once per display change, at the first call where the displays are no longer settling.
    public mutating func takeSettledDisplayChange(at time: Double) -> Bool {
        guard isPending, !displaysSettling(at: time) else { return false }
        isPending = false
        return true
    }

    private mutating func recordDisplaySignal(at time: Double, isEnd: Bool) {
        lastSignal = time
        isPending = true
        endSeen = isEnd
    }

    /// When the last still-open transition expires.
    private func transitionDeadline(at time: Double) -> Double? {
        transitions.values.map { $0 + transitionCap }.filter { time < $0 }.max()
    }

    /// When the pending display change stops settling; nil without one.
    private func displayDeadline() -> Double? {
        guard isPending, let lastSignal else { return nil }
        guard endSeen else { return lastSignal + beganCap }
        let quietAt = max(lastSignal, lastActivity ?? lastSignal) + quiet
        return min(lastSignal + cap, quietAt)
    }
}
