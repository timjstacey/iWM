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

@Suite struct RestoreOriginsTests {
    private let viewport = laptopViewport   // x 0...1440, y 30..., gap 16

    private func parked(_ side: Side, width: CGFloat = 700) -> ParkedWindow {
        ParkedWindow(size: CGSize(width: width, height: 500), side: side)
    }

    @Test func leftWindowsCascadeFromTheTopLeftCornerInsideTheGap() {
        let origins = restoreOrigins([1: parked(.left), 2: parked(.left), 3: parked(.left)], viewport: viewport)
        #expect(origins == [
            1: CGPoint(x: 16, y: 46), 2: CGPoint(x: 40, y: 70), 3: CGPoint(x: 64, y: 94),
        ])
    }

    @Test func rightWindowsCascadeFromTheTopRightCornerInwards() {
        let origins = restoreOrigins([1: parked(.right), 2: parked(.right)], viewport: viewport)
        #expect(origins == [1: CGPoint(x: 724, y: 46), 2: CGPoint(x: 700, y: 70)])
    }

    @Test func aRightWindowsOriginUsesItsOwnWidth() {
        let origins = restoreOrigins([1: parked(.right, width: 600)], viewport: viewport)
        #expect(origins == [1: CGPoint(x: 824, y: 46)])
    }

    @Test func eachSideCascadesInWindowOrderIndependently() {
        let origins = restoreOrigins(
            [4: parked(.left), 2: parked(.right), 3: parked(.left), 1: parked(.right)], viewport: viewport)
        #expect(origins == [
            3: CGPoint(x: 16, y: 46), 4: CGPoint(x: 40, y: 70),
            1: CGPoint(x: 724, y: 46), 2: CGPoint(x: 700, y: 70),
        ])
    }

    @Test func noParkedWindowsGiveNoOrigins() {
        #expect(restoreOrigins([:], viewport: viewport) == [:])
    }
}
