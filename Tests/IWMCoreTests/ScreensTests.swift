import Testing
import CoreGraphics
import IWMCore

// Cocoa: origin at the bottom-left of the primary display, y up. Primary (laptop) is 1440x900.

@Suite struct TopLeftRectTests {
    @Test func theLaptopFrameStaysAtTheOrigin() {
        let rect = topLeftRect(CGRect(x: 0, y: 0, width: 1440, height: 900), primaryHeight: 900)
        #expect(near(rect, CGRect(x: 0, y: 0, width: 1440, height: 900)))
    }

    @Test func aTallerDisplayAlignedAtTheLaptopsBottomSticksUpAboveIt() {
        let rect = topLeftRect(CGRect(x: 1440, y: 0, width: 1920, height: 1080), primaryHeight: 900)
        #expect(near(rect, CGRect(x: 1440, y: -180, width: 1920, height: 1080)))
    }

    @Test func aVisibleFrameBelowTheMenuBarStartsLower() {
        let rect = topLeftRect(CGRect(x: 0, y: 0, width: 1440, height: 870), primaryHeight: 900)
        #expect(near(rect, CGRect(x: 0, y: 30, width: 1440, height: 870)))
    }

    @Test func aDisplayAboveThePrimaryHasANegativeY() {
        let rect = topLeftRect(CGRect(x: 0, y: 900, width: 1920, height: 1080), primaryHeight: 900)
        #expect(near(rect, CGRect(x: 0, y: -1080, width: 1920, height: 1080)))
    }
}

@Suite struct DisplayGeomTests {
    @Test func theTopInsetIsTheMenuBarBand() {
        let geom = displayGeom(
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 870), primaryHeight: 900)
        #expect(geom == DisplayGeom(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), topInset: 30))
    }

    @Test func aDisplayWithoutAMenuBarInsetHasZeroTopInset() {
        let frame = CGRect(x: 1440, y: -180, width: 1920, height: 1080)
        let geom = displayGeom(frame: frame, visibleFrame: frame, primaryHeight: 900)
        #expect(geom == DisplayGeom(frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080), topInset: 0))
    }

    @Test func aBottomDockDoesNotChangeTheTopInset() {
        let geom = displayGeom(
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 70, width: 1440, height: 800), primaryHeight: 900)
        #expect(geom.topInset == 30)
    }

    @Test func aSecondaryMenuBarInsetIsMeasuredFromItsOwnTop() {
        let geom = displayGeom(
            frame: CGRect(x: 1440, y: -180, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 1440, y: -180, width: 1920, height: 1055), primaryHeight: 900)
        #expect(geom.frame == CGRect(x: 1440, y: 0, width: 1920, height: 1080))
        #expect(geom.topInset == 25)
    }
}

/// `visibleFrame` takes the menu bar out only on the main display; with separate Spaces every
/// display has one (2026-12-13: a 30 pt WindowServer "Menubar" window on each display).
@Suite struct MenuBarExclusionTests {
    private let portrait = CGRect(x: -1440, y: -504, width: 1440, height: 2560)
    private let landscape = CGRect(x: 0, y: 0, width: 2560, height: 1440)

    @Test func aMenuBarAtTheDisplaysTopIsTakenOut() {
        let bars = [CGRect(x: -1440, y: -504, width: 1440, height: 30), CGRect(x: 0, y: 0, width: 2560, height: 30)]
        let result = excludingMenuBars(portrait, display: portrait, menuBars: bars)
        #expect(result == CGRect(x: -1440, y: -474, width: 1440, height: 2530))
    }

    @Test func aVisibleFrameThatAlreadyExcludesItIsKept() {
        let visible = CGRect(x: 0, y: 30, width: 2560, height: 1410)
        let bars = [CGRect(x: 0, y: 0, width: 2560, height: 30)]
        #expect(excludingMenuBars(visible, display: landscape, menuBars: bars) == visible)
    }

    @Test func anotherDisplaysMenuBarIsIgnored() {
        let bars = [CGRect(x: 0, y: 0, width: 2560, height: 30)]
        #expect(excludingMenuBars(portrait, display: portrait, menuBars: bars) == portrait)
    }

    @Test func aMenuBarNotAtTheTopIsIgnored() {
        let bars = [CGRect(x: -1440, y: 200, width: 1440, height: 30)]
        #expect(excludingMenuBars(portrait, display: portrait, menuBars: bars) == portrait)
    }

    @Test func noMenuBarsChangesNothing() {
        #expect(excludingMenuBars(portrait, display: portrait, menuBars: []) == portrait)
    }
}

private let visible = CGRect(x: 0, y: 30, width: 1440, height: 870)

@Suite struct CentredTests {
    @Test func aSmallerWindowIsCentredInTheVisibleFrame() {
        let result = centred(CGRect(x: 5, y: 7, width: 400, height: 300), in: visible)
        #expect(result == CGRect(x: 520, y: 315, width: 400, height: 300))
    }

    @Test func aDisplayAtANegativeXCentresInItsOwnCoordinates() {
        let second = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let result = centred(CGRect(x: 0, y: 0, width: 800, height: 600), in: second)
        #expect(result == CGRect(x: -1360, y: 240, width: 800, height: 600))
    }

    @Test func aDisplayAboveCentresAtANegativeY() {
        let above = CGRect(x: 0, y: -1080, width: 1920, height: 1055)
        let result = centred(CGRect(x: 10, y: 10, width: 1000, height: 55), in: above)
        #expect(result == CGRect(x: 460, y: -580, width: 1000, height: 55))
    }

    @Test func aWindowTallerThanTheFrameIsPinnedToTheTopAndCentredAcrossTheWidth() {
        let result = centred(CGRect(x: 0, y: 0, width: 400, height: 1000), in: visible)
        #expect(result == CGRect(x: 520, y: 30, width: 400, height: 1000))
    }

    @Test func aWindowWiderThanTheFrameIsPinnedToTheLeftAndCentredDownTheHeight() {
        let second = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let result = centred(CGRect(x: 0, y: 0, width: 2500, height: 600), in: second)
        #expect(result == CGRect(x: -1920, y: 240, width: 2500, height: 600))
    }

    @Test func aWindowLargerOnBothAxesIsPinnedToTheTopLeft() {
        let result = centred(CGRect(x: 100, y: 100, width: 2000, height: 1000), in: visible)
        #expect(result == CGRect(x: 0, y: 30, width: 2000, height: 1000))
    }

    @Test func aWindowTheSizeOfTheFrameFillsIt() {
        #expect(centred(visible.offsetBy(dx: 50, dy: 50), in: visible) == visible)
    }
}

@Suite struct DisplayForFrameTests {
    private static let displays = [
        CGRect(x: 0, y: 0, width: 1440, height: 900),
        CGRect(x: 1440, y: -180, width: 1920, height: 1080),
    ]

    @Test func theDisplayHoldingTheCentrePointWins() {
        let frame = CGRect(x: 1500, y: 100, width: 400, height: 300)
        #expect(display(for: frame, among: Self.displays) == 1)
    }

    @Test func theCentrePointBeatsALargerOverlapElsewhere() {
        // Centre (1000, 450) is on display 0.
        let frame = CGRect(x: 700, y: 300, width: 600, height: 300)
        #expect(display(for: frame, among: Self.displays) == 0)
    }

    @Test func aCentreInNoDisplayFallsBackToTheLargestOverlap() {
        let gapped = [CGRect(x: 0, y: 0, width: 1000, height: 1000), CGRect(x: 1200, y: 0, width: 1000, height: 1000)]
        // Centre x = 1150 lies in the gap; 100 pt overlap with display 0, 200 pt with display 1.
        let frame = CGRect(x: 900, y: 100, width: 500, height: 200)
        #expect(display(for: frame, among: gapped) == 1)
    }

    @Test func aFrameTouchingNoDisplayHasNoDisplay() {
        let frame = CGRect(x: 5000, y: 5000, width: 100, height: 100)
        #expect(display(for: frame, among: Self.displays) == nil)
    }

    @Test func noDisplaysGiveNil() {
        #expect(display(for: CGRect(x: 0, y: 0, width: 10, height: 10), among: []) == nil)
    }
}
