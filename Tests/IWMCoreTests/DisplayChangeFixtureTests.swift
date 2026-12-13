import Testing
import Foundation
import IWMCore

// The 05 unplug and replug recordings, run through Registry, coalesce, appendingMoves and
// Workspaces.apply, against a Workspaces built to the state before the change.

private let dellWindows: [WindowID] = [2101, 1772, 105]
private let laptopOwn: [WindowID] = [10, 11, 12]

/// All intents of the replay, in order.
private func intentsOf(_ registry: inout Registry, _ events: [TimedEvent]) -> [LayoutIntent] {
    events.flatMap { registry.apply($0.event) }
}

/// Coalesces and then appends the moves against the strips in `ws` (taken before the batch).
private func flushed(_ batch: [LayoutIntent], registry: Registry, ws: Workspaces) -> [LayoutIntent] {
    let pids = registry.windows.mapValues(\.pid)
    let coalesced = IntentBuffer.coalesce(batch, placement: { ws.space(of: $0) }, pid: { pids[$0] })
    return IntentBuffer.appendingMoves(
        coalesced,
        placement: { ws.space(of: $0) },
        index: { window in ws.space(of: window).flatMap { ws.strip($0)?.windows.firstIndex(of: window) } })
}

/// Laptop strip (Space 1) with its own windows focused on the first; the given Dell windows in
/// the Dell strip of Space 72.
private func beforeUnplug() -> Workspaces {
    var ws = workspacesWithBothDisplays()
    ws.setActiveSpace(1, on: laptopUUID)
    ws.setActiveSpace(72, on: dellUUID)
    for id in laptopOwn { ws.insert(id, into: laptopKey(1)) }
    ws.focus(laptopOwn[0])
    for id in dellWindows { ws.insert(id, into: dellKey(72)) }
    return ws
}

/// Laptop strip (Space 1) holding its own windows and the three Dell windows (in that order).
private func beforeReplug(order: [WindowID]) -> Workspaces {
    var ws = workspacesWithBothDisplays()
    ws.setActiveSpace(1, on: laptopUUID)
    for id in laptopOwn + order { ws.insert(id, into: laptopKey(1)) }
    ws.focus(laptopOwn[0])
    return ws
}

@Suite struct UnplugAppendMovesTests {
    private let before = beforeUnplug()
    private let events: [TimedEvent]

    init() throws {
        events = merged(try fixtureEvents("display-unplug"), with: [TimedEvent(time: 93.4, event: .spacesRead(mergedTopology))])
    }

    private func seeded() -> Registry {
        var r = registry(topology: recordedTopology)
        addWindow(&r, 2101, pid: 49549, space: 72)
        addWindow(&r, 1772, pid: 93730, space: 72)
        addWindow(&r, 105, pid: 1683, space: 72)
        return r
    }

    private func result() -> [LayoutIntent] {
        var r = seeded()
        let batch = intentsOf(&r, events)
        return flushed(batch, registry: r, ws: before)
    }

    @Test func theDellWindowsAreAppendedToTheLaptopStripInDellStripOrder() {
        let appends = result().filter { if case .append = $0 { return true } else { return false } }
        #expect(appends == dellWindows.map { .append($0, into: laptopKey(1)) })
    }

    @Test func noWindowIsInsertedOneByOne() {
        let inserts = result().filter { if case .insert = $0 { return true } else { return false } }
        #expect(inserts == [])
    }

    @Test func theLaptopStripEndsWithItsOwnColumnsThenTheMovedWindows() {
        var ws = before
        ws.apply(result())
        #expect(ws.strip(laptopKey(1))?.windows == laptopOwn + dellWindows)
    }

    @Test func theLaptopStripKeepsItsFocus() {
        var ws = before
        ws.apply(result())
        #expect(ws.strip(laptopKey(1))?.focusedWindow == laptopOwn[0])
        #expect(ws.strip(laptopKey(1))?.focusedIndex == 0)
    }

    @Test func theDellStripsAreGone() {
        var ws = before
        ws.apply(result())
        #expect(ws.strip(dellKey(72)) == nil)
        #expect(ws.strip(dellKey(68)) == nil)
    }
}

@Suite struct ReplugAppendMovesTests {
    private let laptopOrder: [WindowID] = [105, 2101, 1772]
    private let events: [TimedEvent]

    init() throws {
        events = merged(try fixtureEvents("display-replug"), with: [TimedEvent(time: 107.25, event: .spacesRead(replugTopology))])
    }

    private func seeded() -> Registry {
        var r = registry(topology: mergedTopology)
        addWindow(&r, 2101, pid: 49549, space: 1)
        addWindow(&r, 1772, pid: 93730, space: 1)
        addWindow(&r, 105, pid: 1683, space: 1)
        return r
    }

    private func result(before: Workspaces) -> [LayoutIntent] {
        var r = seeded()
        let batch = intentsOf(&r, events)
        return flushed(batch, registry: r, ws: before)
    }

    @Test func theWindowsAreAppendedToTheDellsSpace101InTheirLaptopOrder() {
        let appends = result(before: beforeReplug(order: laptopOrder)).filter {
            if case .append = $0 { return true } else { return false }
        }
        #expect(appends == laptopOrder.map { .append($0, into: dellKey(101)) })
    }

    @Test func theDellStripHoldsTheWindowsInTheirOldOrder() {
        let before = beforeReplug(order: laptopOrder)
        var ws = before
        ws.apply(result(before: before))
        #expect(ws.strip(dellKey(101))?.windows == laptopOrder)
    }

    @Test func theLaptopStripKeepsOnlyItsOwnColumnsAndFocus() {
        let before = beforeReplug(order: laptopOrder)
        var ws = before
        ws.apply(result(before: before))
        #expect(ws.strip(laptopKey(1))?.windows == laptopOwn)
        #expect(ws.strip(laptopKey(1))?.focusedWindow == laptopOwn[0])
    }

    @Test func aDifferentLaptopOrderGivesTheDifferentDellOrder() {
        let order: [WindowID] = [1772, 105, 2101]
        let before = beforeReplug(order: order)
        var ws = before
        ws.apply(result(before: before))
        #expect(ws.strip(dellKey(101))?.windows == order)
    }
}
