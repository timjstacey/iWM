import Testing
import IWMCore

/// A tile built by inserting the windows in order (first is the master, last is focused).
private func recencyTile(_ ids: [WindowID]) -> Tile {
    var tile = Tile()
    for id in ids { tile.insert(id) }
    return tile
}

@Suite struct TileRemoveRecencyTests {
    @Test func removingTheFocusedMasterKeepsFocusInFront() {
        var tile = recencyTile([1, 2, 3])
        tile.focus(1)
        tile.remove(1)
        #expect(tile.focused == 2)
        #expect(tile.recency.first == tile.focused)
        tile.setLayout(.deck)
        tile.focus(.up, .landscape)
        #expect(tile.focused != 2)
    }

    @Test func removingAFocusedStackWindowKeepsFocusInFront() {
        var tile = recencyTile([1, 2, 3, 4])
        tile.focus(3)
        tile.remove(3)
        #expect(tile.focused == 4)
        #expect(tile.recency.first == tile.focused)
        tile.setLayout(.deck)
        tile.focus(.up, .landscape)
        #expect(tile.focused != 4)
    }
}

@Suite struct TileOrderRecencyTests {
    @Test func listedWindowsGoFirstInListOrder() {
        var tile = recencyTile([1, 2, 3])
        tile.orderRecency(frontToBack: [2, 1, 3])
        #expect(tile.recency == [2, 1, 3])
        #expect(tile.focused == 2)
        #expect(tile.windows == [1, 2, 3])
    }

    @Test func absentWindowsKeepTheirOrderAfterTheListed() {
        var tile = recencyTile([1, 2, 3, 4])
        #expect(tile.recency == [4, 3, 2, 1])
        tile.orderRecency(frontToBack: [2])
        #expect(tile.recency == [2, 4, 3, 1])
    }

    @Test func windowsOfOtherTilesAreIgnored() {
        var tile = recencyTile([1, 2])
        tile.orderRecency(frontToBack: [9, 1, 8, 2])
        #expect(tile.recency == [1, 2])
        #expect(tile.focused == 1)
    }

    @Test func aStackFrontWindowBecomesLastStack() {
        var tile = recencyTile([1, 2, 3])
        tile.orderRecency(frontToBack: [2])
        #expect(tile.lastStack == 2)
    }

    @Test func anEmptyTileStaysEmpty() {
        var tile = Tile()
        tile.orderRecency(frontToBack: [1, 2])
        #expect(tile.recency.isEmpty)
        #expect(tile.focused == nil)
    }
}

@Suite struct WorkspacesOrderRecencyTests {
    @Test func everyTileIsOrderedByItsOwnWindows() {
        var ws = twoDisplays()
        fill(&ws, key("A", 1), [1, 2, 3])
        fill(&ws, key("B", 7), [4, 5])
        ws.orderRecency(frontToBack: [5, 2, 4, 1, 9])
        #expect(ws.tile(key("A", 1))?.recency == [2, 1, 3])
        #expect(ws.tile(key("B", 7))?.recency == [5, 4])
        #expect(ws.tile(key("A", 1))?.focused == 2)
    }

    @Test func anEmptyTileIsUnchanged() {
        var ws = twoDisplays()
        fill(&ws, key("A", 1), [1, 2])
        ws.orderRecency(frontToBack: [2])
        #expect(ws.tile(key("B", 7))?.recency == [])
        #expect(ws.tile(key("B", 7))?.focused == nil)
    }
}
