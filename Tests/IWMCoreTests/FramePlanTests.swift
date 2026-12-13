import Testing
import CoreGraphics
import IWMCore

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

private func size(_ w: CGFloat, _ h: CGFloat) -> CGSize { CGSize(width: w, height: h) }

private func parkTarget(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Target {
    .park(origin: CGPoint(x: x, y: y), size: size(w, h))
}

@Suite struct FrameRoundingTests {
    @Test(arguments: [
        (rect(10.3, 20.2, 100.1, 50.1), rect(10, 20, 100, 50)),
        (rect(10.6, 20.6, 100, 50), rect(11, 21, 100, 50)),
        (rect(10.5, 20.5, 100, 50), rect(11, 21, 100, 50)),
        (rect(10.4, 20.4, 100.4, 50.4), rect(10, 20, 101, 51)),
        (rect(-0.5, -10.5, 100, 50), rect(-1, -11, 101, 51)),
        (rect(16, 46, 696, 838), rect(16, 46, 696, 838)),
    ])
    func edgesRoundToTheNearestWholePoint(input: CGRect, expected: CGRect) {
        #expect(FramePlan.rounded(input) == expected)
    }

    @Test func neighbouringGapsStayWithinOnePointOfSixteen() {
        let left = FramePlan.rounded(rect(16.4, 46, 695.7, 838))
        let right = FramePlan.rounded(rect(728.1, 46, 695.7, 838))
        #expect(abs((right.minX - left.maxX) - 16) <= 1)
    }
}

@Suite struct FramePlanPlanTests {
    @Test func aFrameNotWrittenYetIsSetRounded() {
        let ops = FramePlan.plan(targets: [1: .frame(rect(10.3, 20.2, 100.1, 50.1))], written: [:])
        #expect(ops == [.setFrame(1, rect(10, 20, 100, 50))])
    }

    @Test func aFrameEqualToTheWrittenOneIsSkipped() {
        let target = Target.frame(rect(16, 46, 696, 838))
        #expect(FramePlan.plan(targets: [1: target], written: [1: target]) == [])
    }

    @Test func framesAreComparedRounded() {
        let ops = FramePlan.plan(
            targets: [1: .frame(rect(16.2, 46.2, 695.8, 838.1))], written: [1: .frame(rect(16, 46, 696, 838))])
        #expect(ops == [])
    }

    @Test func aChangedFrameIsSet() {
        let ops = FramePlan.plan(
            targets: [1: .frame(rect(728, 46, 696, 838))], written: [1: .frame(rect(16, 46, 696, 838))])
        #expect(ops == [.setFrame(1, rect(728, 46, 696, 838))])
    }

    @Test func aParkNotWrittenYetCarriesItsSize() {
        let ops = FramePlan.plan(targets: [1: parkTarget(-699.4, 848.6, 700, 500)], written: [:])
        #expect(ops == [.park(1, origin: CGPoint(x: -699, y: 849), size: size(700, 500))])
    }

    @Test func aParkEqualToTheWrittenOneIsSkipped() {
        let target = parkTarget(-699, 848, 700, 500)
        #expect(FramePlan.plan(targets: [1: target], written: [1: target]) == [])
    }

    @Test func aParkMovedWithTheSameSizeCarriesNoSize() {
        let ops = FramePlan.plan(
            targets: [1: parkTarget(1439, 848, 700, 500)], written: [1: parkTarget(-699, 848, 700, 500)])
        #expect(ops == [.park(1, origin: CGPoint(x: 1439, y: 848), size: nil)])
    }

    @Test func aParkWithAnotherWrittenSizeCarriesTheSize() {
        let ops = FramePlan.plan(
            targets: [1: parkTarget(-699, 848, 700, 500)], written: [1: parkTarget(-599, 848, 600, 500)])
        #expect(ops == [.park(1, origin: CGPoint(x: -699, y: 848), size: size(700, 500))])
    }

    @Test func aWindowParkedFromAFrameOfAnotherSizeCarriesTheSize() {
        let ops = FramePlan.plan(
            targets: [1: parkTarget(-699, 848, 700, 500)], written: [1: .frame(rect(16, 46, 696, 838))])
        #expect(ops == [.park(1, origin: CGPoint(x: -699, y: 848), size: size(700, 500))])
    }

    @Test func aWindowParkedFromAFrameOfTheSameSizeCarriesNoSize() {
        let ops = FramePlan.plan(
            targets: [1: parkTarget(-699, 848, 700, 500)], written: [1: .frame(rect(16, 46, 700, 500))])
        #expect(ops == [.park(1, origin: CGPoint(x: -699, y: 848), size: nil)])
    }

    @Test func aWindowWithAWrittenEntryButNoTargetGetsNoOp() {
        let ops = FramePlan.plan(targets: [:], written: [9: .frame(rect(16, 46, 696, 838))])
        #expect(ops == [])
    }

    @Test func parksComeFirstThenShrinkingFramesThenTheRestEachByWindow() {
        let targets: [WindowID: Target] = [
            6: .frame(rect(0, 0, 100, 100)),
            5: parkTarget(-699, 848, 700, 500),
            4: .frame(rect(0, 0, 500, 500)),
            3: parkTarget(-699, 848, 700, 500),
            2: .frame(rect(0, 0, 600, 600)),
            1: .frame(rect(0, 0, 400, 400)),
        ]
        let written: [WindowID: Target] = [
            4: .frame(rect(0, 0, 600, 600)),
            2: .frame(rect(0, 0, 500, 500)),
            1: .frame(rect(0, 0, 600, 600)),
        ]
        let ids = FramePlan.plan(targets: targets, written: written).map(opWindow)
        #expect(ids == [3, 5, 1, 4, 2, 6])
    }

    private func opWindow(_ op: WindowOp) -> WindowID {
        switch op {
        case .setFrame(let id, _), .park(let id, _, _): return id
        }
    }
}

@Suite struct FrameHitTests {
    private let asked = rect(100, 100, 800, 600)

    @Test func anExactFrameIsAHit() {
        #expect(FramePlan.isHit(asked: asked, got: asked))
    }

    @Test(arguments: [(1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0), (1.0, -1.0)])
    func anOriginWithinOnePointIsAHit(dx: Double, dy: Double) {
        #expect(FramePlan.isHit(asked: asked, got: asked.offsetBy(dx: dx, dy: dy)))
    }

    @Test(arguments: [(1.5, 0.0), (-1.5, 0.0), (0.0, 1.5), (0.0, -1.5), (2.0, 2.0)])
    func anOriginMoreThanOnePointOffIsAMiss(dx: Double, dy: Double) {
        #expect(!FramePlan.isHit(asked: asked, got: asked.offsetBy(dx: dx, dy: dy)))
    }

    @Test(arguments: [(0.0, 0.0), (-32.0, 0.0), (1.0, 0.0), (0.0, -32.0), (0.0, 1.0), (-20.0, -10.0)])
    func aSizeWithinTheCellSnapRangeIsAHit(dw: Double, dh: Double) {
        let got = rect(100, 100, 800 + dw, 600 + dh)
        #expect(FramePlan.isHit(asked: asked, got: got))
    }

    @Test(arguments: [(-33.0, 0.0), (2.0, 0.0), (0.0, -33.0), (0.0, 2.0), (200.0, 0.0), (0.0, 120.0)])
    func aSizeOutsideTheRangeIsAMiss(dw: Double, dh: Double) {
        let got = rect(100, 100, 800 + dw, 600 + dh)
        #expect(!FramePlan.isHit(asked: asked, got: got))
    }
}
