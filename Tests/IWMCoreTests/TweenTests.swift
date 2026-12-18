import Testing
import CoreGraphics
import IWMCore

@Suite struct TweenTests {
    private let from = CGRect(x: 0, y: 0, width: 400, height: 300)
    private let to = CGRect(x: 100, y: 50, width: 200, height: 500)

    @Test func easingHasFixedEndsAndOnlyRises() {
        #expect(Tween.easeOutCubic(0) == 0)
        #expect(Tween.easeOutCubic(1) == 1)
        #expect(Tween.easeOutCubic(-1) == 0)
        #expect(Tween.easeOutCubic(2) == 1)
        let values = stride(from: 0.0, through: 1.0, by: 0.05).map(Tween.easeOutCubic)
        #expect(values == values.sorted())
        #expect(Tween.easeOutCubic(0.5) > 0.5)
    }

    @Test func frameStartsAtFromAndEndsAtTo() {
        #expect(Tween.frame(from: from, to: to, progress: 0) == from)
        #expect(Tween.frame(from: from, to: to, progress: 1) == to)
        #expect(Tween.frame(from: from, to: to, progress: 1.5) == to)
    }

    @Test func frameMovesAndResizesMidWay() {
        let mid = Tween.frame(from: from, to: to, progress: 0.5)
        let eased = CGFloat(Tween.easeOutCubic(0.5))
        #expect(mid.minX == (100 * eased).rounded())
        #expect(mid.width < 400 && mid.width > 200)
        #expect(mid.height > 300 && mid.height < 500)
    }

    @Test(arguments: [0.1, 0.33, 0.5, 0.9])
    func edgesAreWholePoints(progress: Double) {
        let rect = Tween.frame(from: from, to: to, progress: progress)
        for edge in [rect.minX, rect.minY, rect.maxX, rect.maxY] { #expect(edge == edge.rounded()) }
    }
}
