import Testing
import Foundation
import IWMCore

// Replays excerpts of the 05 recordings (research/05-events/results) through Registry and Settle.
// Expected values come from the recordings: see the comment above each suite.

private let displayOfSpace: [UInt64: String] = [
    1: laptopUUID, 83: laptopUUID, 72: dellUUID, 68: dellUUID, 101: dellUUID,
]

/// Laptop Spaces 1, 83 and Dell Spaces 72, 68, each display on its first Space.
private let recordedTopology = [
    DisplaySpaces(display: laptopUUID, current: 1, spaces: [1, 83]),
    DisplaySpaces(display: dellUUID, current: 72, spaces: [72, 68]),
]
/// After the unplug the Dell's Space 68 sits on the laptop and Space 72 is gone (manual: laptop 2 -> 3 Spaces).
private let mergedTopology = [DisplaySpaces(display: laptopUUID, current: 1, spaces: [1, 83, 68])]
/// After the replug the Dell has Spaces 101 (current, c1329 at 107215) and 68.
private let replugTopology = [
    DisplaySpaces(display: laptopUUID, current: 1, spaces: [1, 83]),
    DisplaySpaces(display: dellUUID, current: 101, spaces: [101, 68]),
]

private struct LoggedIntent {
    let time: Double
    let intent: LayoutIntent
}

/// Applies the events and logs each intent with the time of the event that produced it.
private func run(_ registry: inout Registry, _ events: [TimedEvent]) -> [LoggedIntent] {
    events.flatMap { timed in
        registry.apply(timed.event).map { LoggedIntent(time: timed.time, intent: $0) }
    }
}

private func intents(_ log: [LoggedIntent]) -> [LayoutIntent] { log.map(\.intent) }

private func fixtureEvents(_ name: String) throws -> [TimedEvent] {
    replay(try loadFixture(name), displayOfSpace: displayOfSpace)
}

private func close(_ a: Double?, _ b: Double, tolerance: Double = 1e-6) -> Bool {
    guard let a else { return false }
    return abs(a - b) < tolerance
}

// script-20261210-142912, 78.7 s to 85.5 s: five TextEdit windows opened and closed within 0.3 s
// (1942...1946) and a burst of five (1947...1951). AX `destroyed` never carries a wid here: the
// closes come from SkyLight 804 (`win-closed`).
@Suite struct FastOpenCloseFixtureTests {
    private let events: [TimedEvent]
    private let burst: [WindowID] = [1947, 1948, 1949, 1950, 1951]
    private let fast: [WindowID] = [1942, 1943, 1944, 1945, 1946]

    init() throws { events = try fixtureEvents("fast-open-close-burst") }

    @Test func everyCreatedWindowEndsGoneWithNoRecordLeft() {
        var r = registry(topology: recordedTopology)
        _ = run(&r, events)
        #expect(r.windows.isEmpty)
    }

    @Test func theBurstHasOneRecordPerWindowBeforeTheCloses() {
        var r = registry(topology: recordedTopology)
        _ = run(&r, events.filter { $0.time < 84.9 })
        #expect(Set(r.windows.keys) == Set(burst))
    }

    @Test func eachBurstWindowIsInsertedOnceThenRemovedOnce() {
        var r = registry(topology: recordedTopology)
        let all = intents(run(&r, events))
        for wid in burst {
            #expect(windowIntents(all, wid) == [.insert(wid, into: laptopKey(1)), .remove(wid)])
        }
    }

    @Test func fastOpenCloseWindowsNeverReachAStrip() {
        var r = registry(topology: recordedTopology)
        let all = intents(run(&r, events))
        for wid in fast {
            #expect(windowIntents(all, wid) == [])
        }
    }

    @Test func noWindowIsLeftInAnyStrip() {
        var r = Registry()
        var ws = workspacesWithBothDisplays()
        ws.apply(r.apply(.spacesRead(recordedTopology)))
        ws.apply(intents(run(&r, events)))
        for wid in burst + fast {
            #expect(ws.space(of: wid) == nil)
        }
    }
}

// spaces-20261210-143057: TextEdit 1958 (pid 49540) created at 1.97 s on Space 1; the user holds its
// title bar and presses Ctrl+Right at 38249 ms: 1327 at 38252, 1326 (Space 1) at 38262, 1329 x2 at
// 38540.0 and .1, 1328 at 38540.3, 1325 (Space 83) at 38540.513.
@Suite struct TitleBarSpaceMoveFixtureTests {
    private let events: [TimedEvent]
    private let dropTime = 38.540513

    init() throws { events = try fixtureEvents("title-bar-space-move") }

    @Test func theWindowIsCarriedAfterTheLeaveAndKeepsItsStrip() {
        var r = registry(topology: recordedTopology)
        _ = run(&r, events.filter { $0.time < 38.5 })
        #expect(r.windows[1958]?.isCarried == true)
        #expect(r.windows[1958]?.space == 1)
        #expect(r.windows[1958]?.placement == laptopKey(1))
    }

    @Test func removeAndInsertAreEmittedOnlyAtTheJoin() {
        var r = registry(topology: recordedTopology)
        let moves = run(&r, events).filter { $0.time > 30 && !windowIntents([$0.intent], 1958).isEmpty }
        #expect(intents(moves) == [.remove(1958), .insert(1958, into: laptopKey(83))])
        #expect(moves.allSatisfy { close($0.time, dropTime) })
    }

    @Test func theWindowEndsOnTheNewSpaceNotCarried() {
        var r = registry(topology: recordedTopology)
        _ = run(&r, events)
        #expect(r.windows[1958]?.isCarried == false)
        #expect(r.windows[1958]?.space == 83)
        #expect(r.windows[1958]?.placement == laptopKey(83))
    }

    @Test func theActiveSpaceFollowsTheFlagOneRow() {
        var r = registry(topology: recordedTopology)
        _ = run(&r, events)
        #expect(r.displays.first { $0.display == laptopUUID }?.current == 83)
    }

    @Test func theLayoutFollowsTheMove() {
        var r = Registry()
        var ws = workspacesWithBothDisplays()
        ws.apply(r.apply(.spacesRead(recordedTopology)))
        ws.apply(intents(run(&r, events)))
        #expect(ws.space(of: 1958) == laptopKey(83))
        #expect(ws.activeSpace(on: laptopUUID) == 83)
    }
}

// manual-20261210-145215, Finder 1279 dragged to another Space in Mission Control: 1325 (Space 83)
// at 52025.521 and 1326 (Space 1) at 52025.554. The window predates the excerpt (startup enumeration).
@Suite struct MissionControlDragFixtureTests {
    private let events: [TimedEvent]

    init() throws { events = try fixtureEvents("mission-control-drag") }

    private func seeded() -> Registry {
        var r = registry(topology: recordedTopology)
        addWindow(&r, 1279, pid: 1505, space: 1)
        return r
    }

    @Test func theDragMovesTheWindowOnceAtTheJoin() {
        var r = seeded()
        let log = run(&r, events)
        #expect(intents(log) == [.remove(1279), .insert(1279, into: laptopKey(83))])
        #expect(log.allSatisfy { close($0.time, 52.025521) })
    }

    @Test func theLateLeaveDoesNotCarryTheWindow() {
        var r = seeded()
        _ = run(&r, events)
        #expect(r.windows[1279]?.isCarried == false)
        #expect(r.windows[1279]?.space == 83)
    }
}

// manual-20261210-145215, unplug: 1512 at 93273, CGDisplay `begin` and 100 at 93290, 101 at 93352,
// screen parameters at 93369, four more 1512 until 93370, CGDisplay remove and shape at 93371.5 and
// 93372.65. Apps move windows until the last AX/SkyLight move at 93761.901. Safari 2101, System
// Settings 1772 and kitty 105 sat on the Dell's Space 72 and each got 1325 (Space 1) then 1326 (Space 72).
@Suite struct UnplugFixtureTests {
    private let rows: [TimedEvent]
    private let lastSignal = 93.372652
    private let lastMove = 93.761901
    private let windows: [WindowID] = [1772, 105, 2101]
    private let readTime = 93.4

    init() throws {
        rows = try fixtureEvents("display-unplug")
    }

    private var events: [TimedEvent] {
        merged(rows, with: [TimedEvent(time: readTime, event: .spacesRead(mergedTopology))])
    }

    private func seeded() -> Registry {
        var r = registry(topology: recordedTopology)
        addWindow(&r, 2101, pid: 49549, space: 72)
        addWindow(&r, 1772, pid: 93730, space: 72)
        addWindow(&r, 105, pid: 1683, space: 72)
        return r
    }

    private func settled() -> Settle {
        var s = Settle()
        for timed in rows { s.record(timed.event, at: timed.time) }
        return s
    }

    @Test func eachWindowFollowsItsPairIntoTheLaptopsSpaceOne() {
        var r = seeded()
        let all = intents(run(&r, events))
        for wid in windows {
            #expect(windowIntents(all, wid) == [.remove(wid), .insert(wid, into: laptopKey(1))])
        }
    }

    @Test func theLateLeavesOfSpace72AreIgnored() {
        var r = seeded()
        _ = run(&r, events)
        for wid in windows {
            #expect(r.windows[wid]?.isCarried == false)
            #expect(r.windows[wid]?.space == 1)
        }
    }

    @Test func theDellsSpacesAreRemovedWhenTheTopologyIsRead() {
        var r = seeded()
        let removed = intents(run(&r, events)).filter {
            if case .removeSpace = $0 { return true }
            return false
        }
        #expect(removed == [.removeSpace(dellKey(72)), .removeSpace(dellKey(68))])
    }

    @Test func theLayoutHasAllThreeWindowsInTheLaptopStripAndNoDellStrips() {
        var r = Registry()
        var ws = workspacesWithBothDisplays()
        ws.apply(r.apply(.spacesRead(recordedTopology)))
        ws.apply(addWindow(&r, 2101, pid: 49549, space: 72))
        ws.apply(addWindow(&r, 1772, pid: 93730, space: 72))
        ws.apply(addWindow(&r, 105, pid: 1683, space: 72))
        ws.apply(intents(run(&r, events)))
        #expect(ws.strip(laptopKey(1))?.windows == [1772, 105, 2101])
        #expect(ws.strip(dellKey(72)) == nil)
        #expect(ws.strip(dellKey(68)) == nil)
    }

    @Test func settlingNeverEndsBeforeTheLastMove() {
        var s = Settle()
        let early = rows.map { timed -> Bool in
            s.record(timed.event, at: timed.time)
            return s.takeSettledDisplayChange(at: timed.time)
        }
        #expect(!early.contains(true))
    }

    @Test func displaysAreSettlingUntilAboutThreeTenthsAfterTheLastMove() {
        let s = settled()
        #expect(s.displaysSettling(at: lastMove + 0.25))
        #expect(!s.displaysSettling(at: lastMove + 0.35))
    }

    @Test func theLastMoveNotTheCapDecidesTheSettleTime() {
        #expect(lastMove + 0.35 < lastSignal + 1.5)
        #expect(close(settled().nextCheck(at: lastMove + 0.01), lastMove + 0.3))
    }

    @Test func theSettledChangeIsTakenExactlyOnce() {
        var s = settled()
        let taken1 = s.takeSettledDisplayChange(at: lastMove + 0.25)
        #expect(!taken1)
        let taken2 = s.takeSettledDisplayChange(at: lastMove + 0.35)
        #expect(taken2)
        let taken3 = s.takeSettledDisplayChange(at: lastMove + 0.4)
        #expect(!taken3)
        let taken4 = s.takeSettledDisplayChange(at: lastMove + 10)
        #expect(!taken4)
    }

    @Test func nothingIsInATransitionAtTheEnd() {
        #expect(settled().isQuiet(at: lastMove + 0.35))
    }
}

// manual-20261210-145215, replug: 1512 at 105535, CGDisplay `begin` and 100 at 107207.8 (1.67 s
// later), 101 at 107219.6, screen parameters at 107235.1, CGDisplay `add` at 107235.3, a stray screen
// parameters at 107553.3. Moves end at 107698.928. 1327 ids 0x66 (107235.5) and 0x67 (107236.2) never get a
// 1328. Windows 1772, 105 and 2101 get 1325 for Space 101 (the Dell's new first Space) at 107215/107219.
@Suite struct ReplugFixtureTests {
    private let rows: [TimedEvent]
    private let lastSignal = 107.553280
    private let lastMove = 107.698928
    private let windows: [WindowID] = [105, 1772, 2101]
    private let readTime = 107.25

    init() throws { rows = try fixtureEvents("display-replug") }

    private var events: [TimedEvent] {
        merged(rows, with: [TimedEvent(time: readTime, event: .spacesRead(replugTopology))])
    }

    private func seeded() -> Registry {
        var r = registry(topology: mergedTopology)
        addWindow(&r, 2101, pid: 49549, space: 1)
        addWindow(&r, 1772, pid: 93730, space: 1)
        addWindow(&r, 105, pid: 1683, space: 1)
        return r
    }

    private func settled() -> Settle {
        var s = Settle()
        for timed in rows { s.record(timed.event, at: timed.time) }
        return s
    }

    @Test func eachWindowLeavesTheLaptopAndEntersTheDellsSpace101() {
        var r = seeded()
        let all = intents(run(&r, events))
        for wid in windows {
            #expect(windowIntents(all, wid) == [.remove(wid), .insert(wid, into: dellKey(101))])
        }
    }

    @Test func theWindowsEndPlacedOnTheDell() {
        var r = seeded()
        _ = run(&r, events)
        for wid in windows {
            #expect(r.windows[wid]?.placement == dellKey(101))
        }
    }

    @Test func theDellBecomesActiveOnItsNewSpaceWhenTheTopologyIsRead() {
        var r = seeded()
        let all = intents(run(&r, events))
        #expect(all.contains(.setActiveSpace(101, on: dellUUID)))
    }

    @Test func theLayoutHasTheThreeWindowsInTheDellStrip() {
        var r = Registry()
        var ws = workspacesWithBothDisplays()
        ws.apply(r.apply(.spacesRead(mergedTopology)))
        ws.apply(addWindow(&r, 2101, pid: 49549, space: 1))
        ws.apply(addWindow(&r, 1772, pid: 93730, space: 1))
        ws.apply(addWindow(&r, 105, pid: 1683, space: 1))
        ws.apply(intents(run(&r, events)))
        #expect(ws.strip(dellKey(101))?.windows == [105, 1772, 2101])
        #expect(ws.strip(laptopKey(68)) == nil)
    }

    @Test func aBeganOnlyGapOfOnePointSevenSecondsKeepsSettling() {
        var s = Settle()
        for timed in rows where timed.time < 107.0 { s.record(timed.event, at: timed.time) }
        #expect(s.displaysSettling(at: 106.9))
    }

    @Test func settlingNeverEndsBeforeTheLastMove() {
        var s = Settle()
        let early = rows.map { timed -> Bool in
            s.record(timed.event, at: timed.time)
            return s.takeSettledDisplayChange(at: timed.time)
        }
        #expect(!early.contains(true))
    }

    @Test func displaysSettleAboutThreeTenthsAfterTheLastMove() {
        let s = settled()
        #expect(s.displaysSettling(at: lastMove + 0.25))
        #expect(!s.displaysSettling(at: lastMove + 0.35))
        #expect(lastMove + 0.35 < lastSignal + 1.5)
    }

    @Test func theSettledChangeIsTakenExactlyOnce() {
        var s = settled()
        let taken5 = s.takeSettledDisplayChange(at: lastMove + 0.35)
        #expect(taken5)
        let taken6 = s.takeSettledDisplayChange(at: lastMove + 0.4)
        #expect(!taken6)
    }

    @Test func theUnmatchedTransitionsKeepThingsBusyUntilTheyExpire() {
        let s = settled()
        #expect(s.inTransition(at: 108.5))
        #expect(!s.isQuiet(at: 108.5))
        #expect(!s.inTransition(at: 108.8))
        #expect(s.isQuiet(at: 108.8))
    }

    @Test func nextCheckIsTheLastTransitionsExpiry() {
        #expect(close(settled().nextCheck(at: 107.9), 107.236156 + 1.5))
    }
}

// script-20261210-141238, Finder pid 1505, Space 1: cmd-T at 46911 ms, then close-tab at 48164 ms.
// New tab: 1820 joins Space 1 at 47230.042; the old tab 1799 gets 816 at 47230.059 and 1326 at 47230.072;
// 1820 is described at 47234.572. Close tab: 1799 joins at 48293.141, 1820 gets 816 and 1326 at
// 48293.155 and .174, 1799 gets 815 at 48293.186, 1820 is closed at 48299.300.
@Suite struct FinderTabFixtureTests {
    private let events: [TimedEvent]
    private let newTab: [TimedEvent]
    private let closeTab: [TimedEvent]

    init() throws {
        events = try fixtureEvents("finder-tab-switch")
        newTab = events.filter { $0.time < 48.0 }
        closeTab = events.filter { $0.time > 48.0 }
    }

    /// Finder window 1799 is already a managed window on Space 1 when the recording starts.
    private func finderRegistry() -> Registry {
        var r = registry(topology: recordedTopology)
        addWindow(&r, 1799, pid: 1505, space: 1)
        return r
    }

    private func afterNewTab() -> Registry {
        var r = finderRegistry()
        _ = run(&r, newTab)
        return r
    }

    @Test func newTabRemovesTheOldTabAndInsertsTheNewOne() {
        var r = finderRegistry()
        let all = intents(run(&r, newTab))
        #expect(all == [.remove(1799), .insert(1820, into: laptopKey(1))])
    }

    @Test func newTabLeavesTheOldTabHiddenNotCarried() {
        let r = afterNewTab()
        #expect(r.windows[1799]?.isTabHidden == true)
        #expect(r.windows[1799]?.isCarried == false)
        #expect(r.windows[1799]?.placement == nil)
    }

    @Test func closeTabInsertsTheOldTabAndRemovesTheClosedOne() {
        var r = afterNewTab()
        let all = intents(run(&r, closeTab))
        #expect(windowIntents(all, 1799) == [.insert(1799, into: laptopKey(1))])
        #expect(windowIntents(all, 1820) == [.remove(1820)])
        #expect(all.count == 2)
    }

    @Test func closeTabLeavesOnlyTheOldTabShown() {
        var r = afterNewTab()
        _ = run(&r, closeTab)
        #expect(r.windows[1820] == nil)
        #expect(r.windows[1799]?.isTabHidden == false)
        #expect(r.windows[1799]?.isOrderedOut == false)
        #expect(r.windows[1799]?.placement == laptopKey(1))
    }

    @Test func newTabIntentsCoalesceIntoOneReplace() {
        var r = finderRegistry()
        var ws = workspacesWithBothDisplays()
        ws.apply([.insert(1799, into: laptopKey(1))])
        let batch = intents(run(&r, newTab))
        let coalesced = IntentBuffer.coalesce(batch, placement: { ws.space(of: $0) }, pid: { r.windows[$0]?.pid })
        #expect(coalesced == [.replace(1799, with: 1820)])
        ws.apply(coalesced)
        #expect(ws.strip(laptopKey(1))?.windows == [1820])
    }

    /// The pids are read before the replay: the Registry has dropped 1820 by the time its close ends the batch.
    @Test func closeTabIntentsCoalesceIntoOneReplace() {
        var r = afterNewTab()
        let pids = r.windows.mapValues(\.pid)
        var ws = workspacesWithBothDisplays()
        ws.apply([.insert(1820, into: laptopKey(1))])
        let batch = intents(run(&r, closeTab))
        let coalesced = IntentBuffer.coalesce(batch, placement: { ws.space(of: $0) }, pid: { pids[$0] })
        #expect(coalesced == [.replace(1820, with: 1799)])
    }
}
