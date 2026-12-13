/// Holds Registry intents until things go quiet, then nets them per window and pairs tab handovers.
public struct IntentBuffer: Equatable, Sendable {
    /// Seconds without a new intent before a flush.
    public var quiet: Double
    /// Seconds from the first buffered intent after which a flush is due however busy it stays.
    public var cap: Double

    private var intents: [LayoutIntent] = []
    private var first = 0.0
    private var last = 0.0

    public init(quiet: Double = 0.03, cap: Double = 0.15) {
        self.quiet = quiet
        self.cap = cap
    }

    public var isEmpty: Bool { intents.isEmpty }

    /// Buffers the intents as of `time` (seconds). An empty list changes nothing.
    public mutating func add(_ new: [LayoutIntent], at time: Double) {
        guard !new.isEmpty else { return }
        if intents.isEmpty { first = time }
        last = time
        intents += new
    }

    /// When to flush: `quiet` after the last intent, but at most `cap` after the first. Nil when empty.
    public func flushTime() -> Double? {
        guard !intents.isEmpty else { return nil }
        return min(last + quiet, first + cap)
    }

    /// Everything buffered, in order; the buffer is empty afterwards.
    public mutating func take() -> [LayoutIntent] {
        defer { intents = [] }
        return intents
    }
}

extension IntentBuffer {
    /// Nets the batch per window against `placement` (the strips before the batch) and turns a
    /// remove plus an insert of another window of the same app into the same Space into a replace.
    /// Output order: removes, replaces, removed Spaces, active Spaces, inserts.
    public static func coalesce(
        _ intents: [LayoutIntent], placement: (WindowID) -> SpaceKey?, pid: (WindowID) -> Int32?
    ) -> [LayoutIntent] {
        let nets = netted(intents, placement: placement)
        let dropped = Set(intents.compactMap { intent -> SpaceKey? in
            if case .removeSpace(let key) = intent { return key }
            return nil
        })
        let (replaces, removes, inserts) = pair(nets, dropped: dropped, pid: pid)
        return removes.map { .remove($0) } + replaces + removedSpaces(in: intents).map { .removeSpace($0) }
            + activeSpaces(in: intents) + inserts.map { .insert($0.window, into: $0.key) }
    }

    /// After a display change: windows that move from one strip to another go to the right end of
    /// the target strip, in their old order. Input is `coalesce`'s output. The appends replace the
    /// inserts' block (they come first: sources on a connected display before those on a gone one,
    /// then by source display, source Space, then position in
    /// that strip; an unknown position sorts last, by window), then the other inserts.
    public static func appendingMoves(
        _ intents: [LayoutIntent], placement: (WindowID) -> SpaceKey?, index: (WindowID) -> Int?,
        isConnected: (String) -> Bool = { _ in true }
    ) -> [LayoutIntent] {
        var moves: [(window: WindowID, source: SpaceKey, target: SpaceKey)] = []
        var inserts: [LayoutIntent] = []
        var others: [LayoutIntent] = []
        var blockPosition: Int?
        for intent in intents {
            guard case .insert(let window, let target) = intent else {
                others.append(intent)
                continue
            }
            blockPosition = blockPosition ?? others.count
            guard let source = placement(window), source != target else {
                inserts.append(intent)
                continue
            }
            moves.append((window, source, target))
        }
        let appends = moves.sorted { sortsBefore($0.window, $0.source, $1.window, $1.source, index: index, isConnected: isConnected) }
            .map { LayoutIntent.append($0.window, into: $0.target) }
        others.insert(contentsOf: appends + inserts, at: blockPosition ?? others.count)
        return others
    }

    private static func sortsBefore(
        _ a: WindowID, _ sourceA: SpaceKey, _ b: WindowID, _ sourceB: SpaceKey, index: (WindowID) -> Int?,
        isConnected: (String) -> Bool
    ) -> Bool {
        // Windows of a display that is still connected go before those of a gone display.
        let connectedA = isConnected(sourceA.display), connectedB = isConnected(sourceB.display)
        if connectedA != connectedB { return connectedA }
        if sourceA.display != sourceB.display { return sourceA.display < sourceB.display }
        if sourceA.space != sourceB.space { return sourceA.space < sourceB.space }
        switch (index(a), index(b)) {
        case (let x?, let y?) where x != y: return x < y
        case (nil, _?): return false
        case (_?, nil): return true
        default: return a < b
        }
    }

    /// A window's net change: where it started and ends, and the index of its last insert.
    private struct Net {
        var start: SpaceKey?
        var end: SpaceKey?
        var insertIndex = 0
    }

    private static func netted(_ intents: [LayoutIntent], placement: (WindowID) -> SpaceKey?) -> [WindowID: Net] {
        var nets: [WindowID: Net] = [:]
        func net(_ window: WindowID) -> Net {
            nets[window] ?? Net(start: placement(window), end: placement(window))
        }
        for (index, intent) in intents.enumerated() {
            switch intent {
            case .insert(let window, let key), .append(let window, let key):
                var entry = net(window)
                entry.end = key
                entry.insertIndex = index
                nets[window] = entry
            case .remove(let window):
                var entry = net(window)
                entry.end = nil
                nets[window] = entry
            case .replace(let old, let new):
                var oldEntry = net(old)
                var newEntry = net(new)
                newEntry.end = oldEntry.end
                newEntry.insertIndex = index
                oldEntry.end = nil
                nets[old] = oldEntry
                nets[new] = newEntry
            case .setActiveSpace, .removeSpace:
                break
            }
        }
        return nets.filter { $0.value.start != $0.value.end }
    }

    private struct Insert {
        var window: WindowID
        var key: SpaceKey
    }

    /// Splits the nets into replaces, plain removes (by window) and plain inserts (by last insert).
    /// Only a window that was in no strip before the batch can take over a column.
    private static func pair(
        _ nets: [WindowID: Net], dropped: Set<SpaceKey>, pid: (WindowID) -> Int32?
    ) -> (replaces: [LayoutIntent], removes: [WindowID], inserts: [Insert]) {
        var inserts = nets.compactMap { window, net in net.end.map { (Insert(window: window, key: $0), net.insertIndex) } }
            .sorted { $0.1 < $1.1 }.map(\.0)
        var replaces: [LayoutIntent] = []
        var removes: [WindowID] = []
        for window in nets.filter({ $0.value.start != nil }).keys.sorted() {
            guard let key = nets[window]?.start, !dropped.contains(key), let owner = pid(window),
                let match = inserts.firstIndex(where: {
                    $0.key == key && nets[$0.window]?.start == nil && pid($0.window) == owner
                })
            else {
                removes.append(window)
                continue
            }
            replaces.append(.replace(window, with: inserts.remove(at: match).window))
        }
        return (replaces, removes, inserts)
    }

    private static func removedSpaces(in intents: [LayoutIntent]) -> [SpaceKey] {
        var seen = Set<SpaceKey>()
        return intents.compactMap { intent in
            guard case .removeSpace(let key) = intent, seen.insert(key).inserted else { return nil }
            return key
        }
    }

    /// The last `setActiveSpace` per display, ordered by each display's last one.
    private static func activeSpaces(in intents: [LayoutIntent]) -> [LayoutIntent] {
        var seen = Set<String>()
        var result: [LayoutIntent] = []
        for intent in intents.reversed() {
            guard case .setActiveSpace(_, let display) = intent, seen.insert(display).inserted else { continue }
            result.append(intent)
        }
        return result.reversed()
    }
}
