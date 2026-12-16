import Testing
import CoreGraphics
import IWMCore

@Suite struct SolverDeckTinyOffsetTests {
    @Test func aTinyOffsetDoesNotOverflowTheStepCap() {
        let viewport = Viewport(frame: CGRect(x: 0, y: 0, width: 1000, height: 800), gap: 10,
                                deckOffset: CGSize(width: 1e-300, height: 0))
        var tile = Tile(layout: .deck)
        for id: UInt32 in 1...3 { tile.insert(WindowID(id)) }
        let layout = Solver.solve(tile, in: viewport, orientation: .landscape)
        let whole = CGRect(x: 10, y: 10, width: 980, height: 780)
        #expect(layout.frames.count == 3)
        for frame in layout.frames.values {
            #expect(abs(frame.minX - whole.minX) < 1e-6)
            #expect(abs(frame.minY - whole.minY) < 1e-6)
            #expect(abs(frame.width - whole.width) < 1e-6)
            #expect(abs(frame.height - whole.height) < 1e-6)
        }
    }
}
