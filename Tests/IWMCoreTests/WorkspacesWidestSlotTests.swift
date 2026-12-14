import Testing
import CoreGraphics
import IWMCore

@Suite struct WorkspacesWidestSlotTests {
    private func workspaces(_ viewport: Viewport) -> Workspaces {
        var ws = Workspaces()
        ws.setViewport(viewport, for: "A")
        ws.setActiveSpace(1, on: "A")
        return ws
    }

    @Test func aDisplayWithoutAViewportHasNoSlot() {
        #expect(workspaces(landscapeViewport).widestSlot(on: "B") == nil)
    }

    @Test func landscapeIsNinetyPercentOfTheUsableWidth() {
        #expect(near(workspaces(landscapeViewport).widestSlot(on: "A"), 0.9 * (1440 - 3 * 16)))
    }

    @Test func portraitIsTheFrameWidthLessTwoGaps() {
        #expect(near(workspaces(portraitViewport).widestSlot(on: "A"), 1080 - 2 * 16))
    }

    @Test func aWiderGapNarrowsTheSlot() {
        let viewport = Viewport(frame: landscapeViewport.frame, gap: 20)
        #expect(near(workspaces(viewport).widestSlot(on: "A"), 0.9 * (1440 - 3 * 20)))
    }

    @Test(arguments: [0, 1, 4])
    func theTileContentsDoNotChangeTheSlot(count: Int) {
        var ws = workspaces(landscapeViewport)
        for id in 0..<count { ws.insert(WindowID(UInt32(id + 1)), into: SpaceKey(display: "A", space: 1)) }
        #expect(near(ws.widestSlot(on: "A"), 0.9 * (1440 - 3 * 16)))
    }
}
