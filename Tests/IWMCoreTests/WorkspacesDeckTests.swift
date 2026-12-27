import Testing
import CoreGraphics
import IWMCore

private let a1 = key("A", 1)
private let a2 = key("A", 2)
private let b7 = key("B", 7)

private let deckOffset = CGSize(width: 24, height: 28)

/// Whole = (10, 10, 980, 780) after the gap.
private let deckViewport = Viewport(
    frame: CGRect(x: 0, y: 0, width: 1000, height: 800), gap: 10, deckOffset: deckOffset)

/// Display "A", Space 1 in the deck: windows 1, 2, 3 (3 focused, in front).
private func deckSpace(_ viewport: Viewport = deckViewport) -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(viewport, for: "A")
    ws.setActiveSpace(1, on: "A")
    fill(&ws, a1, [1, 2, 3])
    cycleToDeck(&ws, on: "A")
    return ws
}

/// Laptop "A" and second display "B" with three windows each on their active Space; A is a deck.
private func deckAndMasterStack() -> Workspaces {
    var ws = twoDisplays()
    fill(&ws, a1, [1, 2, 3])
    fill(&ws, b7, [4, 5, 6])
    cycleToDeck(&ws, on: "A")
    return ws
}

@Suite struct WorkspacesDefaultLayoutTests {
    @Test func theDefaultLayoutIsMasterStack() {
        #expect(Workspaces().defaultLayout == .masterStack)
    }

    @Test func anActivatedSpaceGetsTheDefaultLayout() {
        var ws = workspaces()
        ws.defaultLayout = .deck
        ws.setActiveSpace(2, on: "A")
        #expect(ws.tile(a2)?.layout == .deck)
    }

    @Test func aTileCreatedByInsertGetsTheDefaultLayout() {
        var ws = workspaces()
        ws.defaultLayout = .deck
        ws.insert(1, into: key("A", 5))
        #expect(ws.tile(key("A", 5))?.layout == .deck)
    }

    @Test func aTileCreatedByAppendGetsTheDefaultLayout() {
        var ws = workspaces()
        ws.defaultLayout = .deck
        ws.append(1, into: key("A", 5))
        #expect(ws.tile(key("A", 5))?.layout == .deck)
    }

    @Test func existingTilesKeepTheirLayoutWhenTheDefaultChanges() {
        var ws = workspaces()
        ws.defaultLayout = .deck
        #expect(ws.tile(a1)?.layout == .masterStack)
    }

    @Test func aTileAlreadyCreatedIsNotChangedByLaterDefaults() {
        var ws = workspaces()
        ws.setActiveSpace(2, on: "A")
        ws.defaultLayout = .deck
        ws.setActiveSpace(2, on: "A")
        #expect(ws.tile(a2)?.layout == .masterStack)
    }
}

@Suite struct WorkspacesCycleLayoutTests {
    @Test func theFirstCycleSwitchesTheActiveTileToMasterDeck() {
        var ws = workspaces()
        ws.cycleLayout(on: "A")
        #expect(ws.tile(a1)?.layout == .masterDeck)
    }

    @Test func threeCyclesVisitMasterDeckTheDeckAndMasterStackAgain() {
        var ws = workspaces()
        var visited: [LayoutKind?] = []
        for _ in 0..<3 {
            ws.cycleLayout(on: "A")
            visited.append(ws.tile(a1)?.layout)
        }
        #expect(visited == [.masterDeck, .deck, .masterStack])
    }

    @Test func otherSpacesOfTheDisplayStayAsTheyWere() {
        var ws = workspaces()
        ws.setActiveSpace(2, on: "A")
        ws.setActiveSpace(1, on: "A")
        ws.cycleLayout(on: "A")
        #expect(ws.tile(a2)?.layout == .masterStack)
    }

    @Test func otherDisplaysStayAsTheyWere() {
        let ws = deckAndMasterStack()
        #expect(ws.tile(b7)?.layout == .masterStack)
    }

    @Test func aDisplayWithoutAnActiveSpaceIsANoOp() {
        var ws = workspaces()
        let before = ws
        ws.cycleLayout(on: "Z")
        #expect(ws == before)
    }

    @Test func theDeckKeepsTheWindowsAndTheFocus() {
        let ws = deckSpace()
        #expect(ws.tile(a1)?.windows == [1, 2, 3])
        #expect(ws.tile(a1)?.focused == 3)
    }
}

@Suite struct WorkspacesDeckLayoutTests {
    @Test func theLayoutUsesTheDeckGeometryWithTheViewportOffset() {
        let ws = deckSpace()
        let frames = ws.layout(on: "A")?.frames
        #expect(near(frames?[3], CGRect(x: 58, y: 66, width: 932, height: 724)))
        #expect(near(frames?[2], CGRect(x: 34, y: 38, width: 932, height: 724)))
        #expect(near(frames?[1], CGRect(x: 10, y: 10, width: 932, height: 724)))
    }

    @Test func layoutOfAnInactiveDeckTileUsesTheDeckGeometryToo() {
        var ws = deckSpace()
        ws.setActiveSpace(2, on: "A")
        #expect(near(ws.layout(of: a1)?.frames[3], CGRect(x: 58, y: 66, width: 932, height: 724)))
    }

    @Test func aChangedViewportOffsetMovesTheDeck() {
        var ws = deckSpace()
        var viewport = deckViewport
        viewport.deckOffset = .zero
        ws.setViewport(viewport, for: "A")
        #expect(near(ws.layout(on: "A")?.frames[1], CGRect(x: 10, y: 10, width: 980, height: 780)))
    }

    @Test func focusDownBringsTheBackWindowToTheFront() {
        var ws = deckSpace()
        ws.focus(.down, on: "A")
        #expect(ws.tile(a1)?.focused == 1)
        #expect(near(ws.layout(on: "A")?.frames[1], CGRect(x: 58, y: 66, width: 932, height: 724)))
    }

    @Test func theOtherDisplayKeepsItsMasterStackLayout() {
        var plain = twoDisplays()
        fill(&plain, b7, [4, 5, 6])
        #expect(deckAndMasterStack().layout(on: "B") == plain.layout(on: "B"))
    }
}

@Suite struct WorkspacesDeckActionTests {
    @Test func resizeChangesNothing() {
        var ws = deckSpace()
        let before = ws
        ws.resize(.right, on: "A")
        ws.resize(.down, on: "A")
        #expect(ws == before)
    }

    @Test func moveChangesNothing() {
        var ws = deckSpace()
        let before = ws
        ws.move(.down, on: "A")
        #expect(ws == before)
    }

    @Test func anEdgeDropSnapsBackAndLeavesTheTile() {
        var ws = deckSpace(Viewport(frame: dropLandscape.frame, gap: 16, deckOffset: deckOffset))
        let before = ws.tile(a1)
        #expect(drop(&ws, 3, EdgeShift(right: -100)) == .snapBack)
        #expect(ws.tile(a1) == before)
    }

    @Test func aCornerDropSnapsBack() {
        var ws = deckSpace()
        #expect(drop(&ws, 3, EdgeShift(left: 40, top: 40)) == .snapBack)
    }

    @Test func aTitleBarDropOntoAnotherDisplayMovesTheWindow() {
        var ws = deckAndMasterStack()
        #expect(drop(&ws, 3, .translate(dx: 1000, dy: 0)) == .moved(b7))
        #expect(ws.space(of: 3) == b7)
    }

    @Test func fullScreenWorksAsInMasterStack() {
        var ws = deckSpace()
        ws.toggleFullScreen(on: "A")
        #expect(ws.layout(on: "A")?.fullScreen == 3)
        #expect(near(ws.layout(on: "A")?.frames[3], CGRect(x: 10, y: 10, width: 980, height: 780)))
    }
}

@Suite struct WorkspacesRemoveClosedTests {
    @Test func theDeckFrontClosingFocusesTheNextInRecency() {
        var ws = deckSpace()
        #expect(ws.removeClosed(3) == 2)
        #expect(ws.tile(a1)?.focused == 2)
    }

    @Test func aDeckWindowBehindTheFrontClosingNeedsNoFocus() {
        var ws = deckSpace()
        #expect(ws.removeClosed(1) == nil)
        #expect(ws.tile(a1)?.windows == [2, 3])
    }

    @Test func aMasterStackTileNeedsNoFocus() {
        var ws = workspaces()
        ws.setActiveSpace(1, on: "A")
        fill(&ws, a1, [1, 2, 3])
        #expect(ws.removeClosed(ws.tile(a1)?.focused ?? 3) == nil)
        #expect(ws.tile(a1)?.windows.count == 2)
    }

    @Test func aDeckOnAnInactiveSpaceNeedsNoFocus() {
        var ws = deckSpace()
        ws.setActiveSpace(2, on: "A")
        #expect(ws.removeClosed(3) == nil)
        #expect(ws.tile(a1)?.windows.contains(3) == false)
    }

    @Test func theLastWindowClosingNeedsNoFocus() {
        var ws = workspaces()
        ws.setActiveSpace(1, on: "A")
        fill(&ws, a1, [1])
        cycleToDeck(&ws, on: "A")
        #expect(ws.removeClosed(1) == nil)
    }

    @Test func aWindowInNoTileNeedsNoFocus() {
        var ws = deckSpace()
        #expect(ws.removeClosed(99) == nil)
    }
}
