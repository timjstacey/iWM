import Testing
import CoreGraphics
import IWMCore

let secondViewport = Viewport(frame: CGRect(x: 1440, y: 25, width: 1920, height: 1055), gap: 16)

func key(_ display: String, _ space: UInt64) -> SpaceKey {
    SpaceKey(display: display, space: space)
}

/// Display "A" with the laptop viewport and active Space 1.
func workspaces() -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(laptopViewport, for: "A")
    ws.setActiveSpace(1, on: "A")
    return ws
}

/// Displays "A" (laptop, Space 1) and "B" (second viewport, Space 7).
func twoDisplays() -> Workspaces {
    var ws = workspaces()
    ws.setViewport(secondViewport, for: "B")
    ws.setActiveSpace(7, on: "B")
    return ws
}

func fill(_ ws: inout Workspaces, _ k: SpaceKey, _ ids: [WindowID]) {
    for id in ids { ws.insert(id, into: k) }
}

@Suite struct WorkspacesInsertTests {
    @Test func insertGoesToTheGivenSpacesTile() {
        var ws = workspaces()
        let result = ws.insert(1, into: key("A", 1))
        #expect(result)
        #expect(ws.tile(key("A", 1))?.windows == [1])
        #expect(ws.space(of: 1) == key("A", 1))
    }

    @Test func insertIntoUnseenSpaceCreatesItsTile() {
        var ws = workspaces()
        let result = ws.insert(1, into: key("A", 5))
        #expect(result)
        #expect(ws.tile(key("A", 5))?.windows == [1])
    }

    @Test func insertIntoNonActiveSpaceLeavesActiveTileAlone() {
        var ws = workspaces()
        ws.insert(1, into: key("A", 1))
        ws.insert(2, into: key("A", 5))
        #expect(ws.tile(key("A", 1))?.windows == [1])
    }

    @Test func insertPutsTheWindowAtTheBottomOfTheStackAndFocusesIt() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        #expect(ws.tile(key("A", 1))?.master == 1)
        #expect(ws.tile(key("A", 1))?.stack == [2, 3])
        #expect(ws.tile(key("A", 1))?.focused == 3)
    }

    @Test func insertFailsWithoutViewportForDisplay() {
        var ws = workspaces()
        let result = ws.insert(1, into: key("Z", 1))
        #expect(!result)
        #expect(ws.space(of: 1) == nil)
    }

    @Test func insertFailsForWindowAlreadyInSameTile() {
        var ws = workspaces()
        ws.insert(1, into: key("A", 1))
        let result = ws.insert(1, into: key("A", 1))
        #expect(!result)
        #expect(ws.tile(key("A", 1))?.windows == [1])
    }

    @Test func insertFailsForWindowAlreadyInAnotherSpace() {
        var ws = workspaces()
        ws.insert(1, into: key("A", 1))
        let result = ws.insert(1, into: key("A", 2))
        #expect(!result)
        #expect(ws.space(of: 1) == key("A", 1))
    }

    @Test func insertFailsForWindowAlreadyOnAnotherDisplay() {
        var ws = twoDisplays()
        ws.insert(1, into: key("A", 1))
        let result = ws.insert(1, into: key("B", 7))
        #expect(!result)
    }
}

@Suite struct WorkspacesActiveSpaceTests {
    @Test func setActiveSpaceRecordsItAndCreatesAnEmptyTile() {
        var ws = Workspaces()
        ws.setViewport(laptopViewport, for: "A")
        ws.setActiveSpace(3, on: "A")
        #expect(ws.activeSpace(on: "A") == 3)
        #expect(ws.tile(key("A", 3))?.windows == [])
    }

    @Test func unknownDisplayHasNoActiveSpace() {
        #expect(workspaces().activeSpace(on: "Z") == nil)
    }

    @Test func activeSpacesAreIndependentPerDisplay() {
        let ws = twoDisplays()
        #expect(ws.activeSpace(on: "A") == 1)
        #expect(ws.activeSpace(on: "B") == 7)
    }

    @Test func switchingActiveSpaceKeepsTheOtherTilesFocus() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        ws.focus(.left, on: "A")
        let before = ws.tile(key("A", 1))
        ws.setActiveSpace(2, on: "A")
        fill(&ws, key("A", 2), [4, 5, 6])
        ws.focus(.left, on: "A")
        #expect(ws.activeSpace(on: "A") == 2)
        #expect(ws.tile(key("A", 1)) == before)
        #expect(ws.tile(key("A", 1))?.focused == 1)
    }

    @Test func switchingBackToASpaceFindsItsTileAsLeft() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        let before = ws.tile(key("A", 1))
        ws.setActiveSpace(2, on: "A")
        ws.setActiveSpace(1, on: "A")
        #expect(ws.tile(key("A", 1)) == before)
    }

    @Test func allTilesListsEveryTileActiveOrNot() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1])
        fill(&ws, key("A", 5), [2])
        let keys = ws.allTiles.map(\.key).sorted { $0.space < $1.space }
        #expect(keys == [key("A", 1), key("A", 5)])
        #expect(ws.allTiles.first { $0.key == key("A", 5) }?.tile.windows == [2])
    }
}

@Suite struct WorkspacesRemoveTests {
    @Test func removeFindsTheHoldingTileAndReturnsItsKey() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2])
        fill(&ws, key("A", 2), [3, 4])
        let result = ws.remove(4)
        #expect(result == key("A", 2))
        #expect(ws.tile(key("A", 2))?.windows == [3])
        #expect(ws.tile(key("A", 1))?.windows == [1, 2])
        #expect(ws.space(of: 4) == nil)
    }

    @Test func removeOfTheMasterPromotesTheTopStackWindow() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        ws.remove(1)
        #expect(ws.tile(key("A", 1))?.master == 2)
    }

    @Test func removeAbsentWindowReturnsNil() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1])
        let result = ws.remove(9)
        #expect(result == nil)
    }

    @Test func removeSpaceReturnsWindowsMasterThenStack() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        ws.focus(3)
        let result = ws.removeSpace(key("A", 1))
        #expect(result == [1, 2, 3])
        #expect(ws.tile(key("A", 1)) == nil)
        #expect(ws.space(of: 2) == nil)
    }

    @Test func removeActiveSpaceClearsActiveEntry() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1])
        ws.removeSpace(key("A", 1))
        #expect(ws.activeSpace(on: "A") == nil)
    }

    @Test func removeNonActiveSpaceKeepsActiveEntry() {
        var ws = workspaces()
        fill(&ws, key("A", 2), [1])
        ws.removeSpace(key("A", 2))
        #expect(ws.activeSpace(on: "A") == 1)
    }

    @Test func removedSpaceWindowsCanBeReinserted() {
        var ws = workspaces()
        fill(&ws, key("A", 2), [1, 2])
        let handedBack = ws.removeSpace(key("A", 2))
        fill(&ws, key("A", 1), handedBack)
        #expect(ws.tile(key("A", 1))?.windows == [1, 2])
    }
}

@Suite struct WorkspacesReplaceTests {
    private let a1 = key("A", 1)
    private let a5 = key("A", 5)

    @Test func replaceSwapsTheWindowInItsTileAndReturnsTheSpace() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2, 3])
        let result = ws.replace(2, with: 9)
        #expect(result == a1)
        #expect(ws.tile(a1)?.windows == [1, 9, 3])
        #expect(ws.space(of: 2) == nil)
        #expect(ws.space(of: 9) == a1)
    }

    @Test func replaceWorksInANonActiveSpace() {
        var ws = workspaces()
        fill(&ws, a5, [4, 5])
        let result = ws.replace(5, with: 9)
        #expect(result == a5)
        #expect(ws.tile(a5)?.windows == [4, 9])
    }

    @Test func replaceOfAWindowInNoTileIsANilNoOp() {
        var ws = workspaces()
        fill(&ws, a1, [1])
        let before = ws
        #expect(ws.replace(7, with: 9) == nil)
        #expect(ws == before)
    }

    @Test(arguments: [(1, 2), (1, 3)])
    func replaceWithAWindowAlreadyInATileIsANilNoOp(old: WindowID, new: WindowID) {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        fill(&ws, a5, [3])
        let before = ws
        #expect(ws.replace(old, with: new) == nil)
        #expect(ws == before)
    }

    @Test func applyReplaceIntentSwapsTheWindow() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        ws.apply([.replace(1, with: 9)])
        #expect(ws.tile(a1)?.windows == [9, 2])
    }

    @Test func applyReplaceIntentOfAnUnknownWindowChangesNothing() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        let before = ws
        ws.apply([.replace(7, with: 9)])
        #expect(ws == before)
    }
}

@Suite struct WorkspacesFocusWindowTests {
    @Test func focusSelectsTheWindowInTheActiveTile() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2, 3])
        let result = ws.focus(1)
        #expect(result)
        #expect(ws.tile(key("A", 1))?.focused == 1)
    }

    @Test func focusWorksInANonActiveSpace() {
        var ws = workspaces()
        fill(&ws, key("A", 5), [4, 5, 6])
        let result = ws.focus(4)
        #expect(result)
        #expect(ws.tile(key("A", 5))?.focused == 4)
    }

    @Test func focusOfAWindowInNoTileIsFalseAndChangesNothing() {
        var ws = workspaces()
        fill(&ws, key("A", 1), [1, 2])
        let before = ws
        let result = ws.focus(7)
        #expect(!result)
        #expect(ws == before)
    }
}
