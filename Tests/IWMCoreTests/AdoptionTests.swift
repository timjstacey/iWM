import Testing
import CoreGraphics
@testable import IWMCore

private func frame(_ x: CGFloat, _ y: CGFloat) -> CGRect? {
    CGRect(x: x, y: y, width: 700, height: 500)
}

@Suite struct AdoptionOrderTests {
    @Test func windowsAreOrderedByMinX() {
        let windows: [WindowID: CGRect?] = [1: frame(900, 0), 2: frame(100, 0), 3: frame(500, 0)]
        #expect(adoptionOrder(windows) == [2, 3, 1])
    }

    @Test func equalMinXIsOrderedByMinY() {
        let windows: [WindowID: CGRect?] = [1: frame(100, 300), 2: frame(100, 50), 3: frame(100, 200)]
        #expect(adoptionOrder(windows) == [2, 3, 1])
    }

    @Test func equalFramesAreOrderedByWindowID() {
        let windows: [WindowID: CGRect?] = [7: frame(100, 50), 3: frame(100, 50), 5: frame(100, 50)]
        #expect(adoptionOrder(windows) == [3, 5, 7])
    }

    @Test func windowsWithoutAFrameComeLastByWindowID() {
        let windows: [WindowID: CGRect?] = [9: nil, 1: nil, 5: frame(900, 0), 2: frame(100, 0)]
        #expect(adoptionOrder(windows) == [2, 5, 1, 9])
    }

    @Test func noWindowsGiveNoOrder() {
        #expect(adoptionOrder([:]) == [])
    }
}
