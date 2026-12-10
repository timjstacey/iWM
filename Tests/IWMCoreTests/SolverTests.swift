import Testing
import CoreGraphics
import IWMCore

private func solve(_ strip: Strip, _ viewport: Viewport = laptopViewport) -> Layout {
    Solver.solve(strip, in: viewport)
}

private func viewport(width: CGFloat) -> Viewport {
    Viewport(frame: CGRect(x: 0, y: 30, width: width, height: 870))
}

@Suite struct SolverShownColumnTests {
    @Test func oneWindowGetsFrameAtGapInsideViewport() {
        let layout = solve(stripOf([1]))
        #expect(near(layout.frames[1], CGRect(x: 16, y: 46, width: 696, height: 838)))
        #expect(layout.parked.isEmpty)
    }

    @Test func twoWindowsFillViewportWithGaps() {
        let layout = solve(stripOf([1, 2]))
        #expect(near(layout.frames[1], CGRect(x: 16, y: 46, width: 696, height: 838)))
        #expect(near(layout.frames[2], CGRect(x: 728, y: 46, width: 696, height: 838)))
        #expect(layout.parked.isEmpty)
    }

    @Test func threeWindowsShowLastTwoAndParkFirstOnLeft() {
        let layout = solve(stripOf([1, 2, 3]))
        #expect(layout.frames.count == 2)
        #expect(near(layout.frames[2], CGRect(x: 16, y: 46, width: 696, height: 838)))
        #expect(near(layout.frames[3], CGRect(x: 728, y: 46, width: 696, height: 838)))
        #expect(layout.parked[1]?.side == .left)
        #expect(near(layout.parked[1]?.size, CGSize(width: 696, height: 838)))
    }

    @Test func customGapChangesFramesAndWidth() {
        // g = 10, W = 1000: width = 0.5 * 990 - 10 = 485; frame height 870 - 20.
        let vp = Viewport(frame: CGRect(x: 0, y: 30, width: 1000, height: 870), gap: 10)
        let layout = solve(stripOf([1], in: vp), vp)
        #expect(near(layout.frames[1], CGRect(x: 10, y: 40, width: 485, height: 850)))
    }

    @Test func viewportWithNonZeroOriginOffsetsFrames() {
        // Second display's visible frame: W = 1920, width = 936, x = 16, 968, 1920; o = 952.
        let vp = Viewport(frame: CGRect(x: 1440, y: 25, width: 1920, height: 1055))
        let layout = solve(stripOf([1, 2, 3], in: vp), vp)
        #expect(near(layout.frames[2], CGRect(x: 1456, y: 41, width: 936, height: 1023)))
        #expect(near(layout.frames[3], CGRect(x: 2408, y: 41, width: 936, height: 1023)))
        #expect(layout.parked[1]?.side == .left)
    }

    @Test func viewportStartingBelowMenuBarOffsetsY() {
        let layout = solve(stripOf([1]))
        #expect(near(layout.frames[1]?.minY, 46))
    }
}

@Suite struct SolverParkedColumnTests {
    @Test func columnPartlyOffLeftIsParkedNotFramed() {
        // Strip made at W = 1440 (o = 712), solved at W = 1400: width 676, x = 16, 708, 1400.
        // Window 2 spans -4..672: partly visible, so parked. Window 3 spans 688..1364: shown.
        let layout = solve(stripOf([1, 2, 3]), viewport(width: 1400))
        #expect(layout.frames.keys.sorted() == [3])
        #expect(near(layout.frames[3], CGRect(x: 688, y: 46, width: 676, height: 838)))
        #expect(layout.parked[2]?.side == .left)
        #expect(near(layout.parked[2]?.size, CGSize(width: 676, height: 838)))
        #expect(layout.parked[1]?.side == .left)
    }

    @Test func columnPartlyOffRightIsParkedWithRightSide() {
        // Four columns at o = 0, solved at W = 1500: width 726, x = 16, 742, 1468, 2194.
        // Window 3 spans 1468..2194, partly visible; window 4 is fully outside.
        var s = stripOf([1, 2, 3, 4])
        s.focus(1, in: laptopViewport)
        let layout = solve(s, viewport(width: 1500))
        #expect(layout.frames.keys.sorted() == [1, 2])
        #expect(layout.parked[3]?.side == .right)
        #expect(layout.parked[4]?.side == .right)
        #expect(near(layout.parked[3]?.size, CGSize(width: 726, height: 838)))
    }

    @Test func columnFullyOutsideRightKeepsItsSizeAndSide() {
        var s = stripOf([1, 2, 3])
        s.focus(1, in: laptopViewport)
        let layout = solve(s)
        #expect(layout.frames.keys.sorted() == [1, 2])
        #expect(layout.parked[3]?.side == .right)
        #expect(near(layout.parked[3]?.size, CGSize(width: 696, height: 838)))
    }

    @Test func everyWindowIsInExactlyOneOfFramesAndParked() {
        let ids: [WindowID] = [1, 2, 3, 4, 5, 6]
        var s = stripOf(ids)
        s.focus(3, in: laptopViewport)
        let layout = solve(s)
        #expect(Set(layout.frames.keys).union(layout.parked.keys) == Set(ids))
        #expect(Set(layout.frames.keys).isDisjoint(with: layout.parked.keys))
    }
}

@Suite struct SolverEdgeCaseTests {
    @Test func emptyStripSolvesToEmptyLayout() {
        let layout = solve(Strip())
        #expect(layout.frames.isEmpty)
        #expect(layout.parked.isEmpty)
    }

    @Test func columnWiderThanViewportIsClampedToViewportMinusGaps() {
        let layout = solve(strip(widths: [1.5], focused: 0, offset: 0))
        #expect(near(layout.frames[1], CGRect(x: 16, y: 46, width: 1408, height: 838)))
        #expect(layout.parked.isEmpty)
    }

    @Test func everyColumnParkedExceptTheFocusedFullWidthOne() {
        let s = strip(widths: [0.5, 1.0, 0.5], focused: 1, offset: 712)
        let layout = solve(s)
        #expect(layout.frames.keys.sorted() == [2])
        #expect(near(layout.frames[2], CGRect(x: 16, y: 46, width: 1408, height: 838)))
        #expect(layout.parked[1]?.side == .left)
        #expect(layout.parked[3]?.side == .right)
        #expect(near(layout.parked[1]?.size, CGSize(width: 696, height: 838)))
        #expect(near(layout.parked[3]?.size, CGSize(width: 696, height: 838)))
    }
}
