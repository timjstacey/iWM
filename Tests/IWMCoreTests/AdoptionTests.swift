import Testing
import CoreGraphics
@testable import IWMCore

private func frame(_ x: CGFloat, _ y: CGFloat) -> CGRect? {
    CGRect(x: x, y: y, width: 700, height: 500)
}

@Suite struct AdoptionOrderTests {
    @Test func windowsAreOrderedByMinX() {
        let windows: [WindowID: CGRect?] = [1: frame(900, 0), 2: frame(100, 0), 3: frame(500, 0)]
        #expect(adoptionOrder(windows, orientation: .landscape) == [2, 3, 1])
    }

    @Test func equalMinXIsOrderedByMinY() {
        let windows: [WindowID: CGRect?] = [1: frame(100, 300), 2: frame(100, 50), 3: frame(100, 200)]
        #expect(adoptionOrder(windows, orientation: .landscape) == [2, 3, 1])
    }

    @Test func equalFramesAreOrderedByWindowID() {
        let windows: [WindowID: CGRect?] = [7: frame(100, 50), 3: frame(100, 50), 5: frame(100, 50)]
        #expect(adoptionOrder(windows, orientation: .landscape) == [3, 5, 7])
    }

    @Test func windowsWithoutAFrameComeLastByWindowID() {
        let windows: [WindowID: CGRect?] = [9: nil, 1: nil, 5: frame(900, 0), 2: frame(100, 0)]
        #expect(adoptionOrder(windows, orientation: .landscape) == [2, 5, 1, 9])
    }

    @Test func noWindowsGiveNoOrder() {
        #expect(adoptionOrder([:], orientation: .landscape) == [])
    }
}

@Suite struct AdoptionOrderPortraitTests {
    @Test func windowsAreOrderedByMinY() {
        let windows: [WindowID: CGRect?] = [1: frame(0, 900), 2: frame(0, 100), 3: frame(0, 500)]
        #expect(adoptionOrder(windows, orientation: .portrait) == [2, 3, 1])
    }

    @Test func equalMinYIsOrderedByMinX() {
        let windows: [WindowID: CGRect?] = [1: frame(300, 100), 2: frame(50, 100), 3: frame(200, 100)]
        #expect(adoptionOrder(windows, orientation: .portrait) == [2, 3, 1])
    }

    @Test func minYWinsOverMinX() {
        let windows: [WindowID: CGRect?] = [1: frame(0, 900), 2: frame(900, 0)]
        #expect(adoptionOrder(windows, orientation: .portrait) == [2, 1])
        #expect(adoptionOrder(windows, orientation: .landscape) == [1, 2])
    }

    @Test func equalFramesAreOrderedByWindowID() {
        let windows: [WindowID: CGRect?] = [7: frame(100, 50), 3: frame(100, 50), 5: frame(100, 50)]
        #expect(adoptionOrder(windows, orientation: .portrait) == [3, 5, 7])
    }

    @Test func windowsWithoutAFrameComeLastByWindowID() {
        let windows: [WindowID: CGRect?] = [9: nil, 1: nil, 5: frame(0, 900), 2: frame(0, 100)]
        #expect(adoptionOrder(windows, orientation: .portrait) == [2, 5, 1, 9])
    }
}
