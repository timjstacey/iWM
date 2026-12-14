import Testing
import CoreGraphics
import IWMCore

private let a1 = key("A", 1)
private let a2 = key("A", 2)

/// The widest slot on display "A" of `ws`.
private func slotWidth(_ ws: Workspaces, on display: String = "A") -> CGFloat {
    ws.widestSlot(on: display) ?? 0
}

@Suite struct WorkspacesTooWideTests {
    @Test func startsEmpty() {
        #expect(workspaces().tooWide.isEmpty)
    }

    @Test func aWindowWithoutAMinimumWidthIsNotListed() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        #expect(ws.tooWide.isEmpty)
    }

    @Test func landscapeAMinimumOverNinetyPercentOfTheUsableWidthIsListed() {
        var ws = workspaces()  // 0.9 * (1440 - 48) = 1252.8
        fill(&ws, a1, [1, 2])
        ws.setMinimumWidth(slotWidth(ws) + 1, for: 2)
        #expect(ws.tooWide == [2])
    }

    @Test func aMinimumExactlyTheWidestSlotIsNotListed() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        ws.setMinimumWidth(slotWidth(ws), for: 2)
        #expect(ws.tooWide.isEmpty)
    }

    @Test func aMinimumUnderTheWidestSlotIsNotListed() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        ws.setMinimumWidth(slotWidth(ws) - 1, for: 1)
        #expect(ws.tooWide.isEmpty)
    }

    @Test func portraitAMinimumOverTheFullRowWidthIsListed() {
        var ws = Workspaces()  // 1080 - 32 = 1048
        ws.setViewport(portraitViewport, for: "P")
        ws.setActiveSpace(3, on: "P")
        ws.insert(1, into: key("P", 3))
        ws.setMinimumWidth(1049, for: 1)
        #expect(ws.tooWide == [1])
    }

    @Test func portraitAMinimumExactlyTheRowWidthIsNotListed() {
        var ws = Workspaces()
        ws.setViewport(portraitViewport, for: "P")
        ws.setActiveSpace(3, on: "P")
        ws.insert(1, into: key("P", 3))
        ws.setMinimumWidth(1048, for: 1)
        #expect(ws.tooWide.isEmpty)
    }

    @Test func rotatingTheDisplayToPortraitMakesAWideWindowTooWide() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        ws.setMinimumWidth(1000, for: 2)
        #expect(ws.tooWide.isEmpty)
        ws.setViewport(Viewport(frame: CGRect(x: 0, y: 0, width: 870, height: 1440), gap: 16), for: "A")  // slot 838
        #expect(ws.tooWide == [2])
    }

    @Test func rotatingBackToLandscapeClearsIt() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        ws.setMinimumWidth(1000, for: 2)
        ws.setViewport(Viewport(frame: CGRect(x: 0, y: 0, width: 870, height: 1440), gap: 16), for: "A")
        ws.setViewport(laptopViewport, for: "A")
        #expect(ws.tooWide.isEmpty)
    }

    @Test func eachDisplayIsJudgedAgainstItsOwnSlot() {
        // 1500 fits B (0.9 * (1920 - 48) = 1684.8) but not A (1252.8).
        var ws = twoDisplays()
        fill(&ws, a1, [1])
        fill(&ws, key("B", 7), [4])
        ws.setMinimumWidth(1500, for: 1)
        ws.setMinimumWidth(1500, for: 4)
        #expect(ws.tooWide == [1])
    }

    @Test func aWindowOfAnInactiveSpaceIsListedToo() {
        var ws = workspaces()
        fill(&ws, a1, [1])
        fill(&ws, a2, [7])
        ws.setMinimumWidth(1300, for: 7)
        #expect(ws.tooWide == [7])
    }

    @Test func theListIsSortedByWindowID() {
        var ws = workspaces()
        fill(&ws, a1, [9, 5])
        fill(&ws, a2, [3])
        for id in [9, 5, 3] as [WindowID] { ws.setMinimumWidth(1300, for: id) }
        #expect(ws.tooWide == [3, 5, 9])
    }

    @Test func aMinimumRecordedForAWindowInNoTileIsNotListed() {
        var ws = workspaces()
        fill(&ws, a1, [1])
        ws.setMinimumWidth(1300, for: 99)
        #expect(ws.tooWide.isEmpty)
    }

    @Test func aWindowQueuedForADisplayWithoutAViewportIsNotListed() {
        var ws = workspaces()
        ws.insert(5, into: key("C", 3))
        ws.setMinimumWidth(1300, for: 5)
        #expect(ws.tooWide.isEmpty)
    }

    @Test func aWindowThatLeftItsTileIsNotListed() {
        var ws = workspaces()
        fill(&ws, a1, [1, 2])
        ws.setMinimumWidth(1300, for: 2)
        ws.remove(2)
        #expect(ws.tooWide.isEmpty)
    }
}
