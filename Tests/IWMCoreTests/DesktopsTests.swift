import Testing
import CoreGraphics
import IWMCore

private let displays = [
    DisplaySpaces(display: "A", current: 1, spaces: [1, 2, 3], fullScreen: [2]),
    DisplaySpaces(display: "B", current: 10, spaces: [10, 11]),
]

@Suite struct DesktopsTests {
    @Test(arguments: [
        (1, SpaceKey(display: "A", space: 1)), (2, SpaceKey(display: "A", space: 3)),
        (3, SpaceKey(display: "B", space: 10)), (4, SpaceKey(display: "B", space: 11)),
    ])
    func desktopCountsSpacesAcrossDisplaysSkippingFullScreen(number: Int, expected: SpaceKey) {
        #expect(Desktops.space(number: number, in: displays) == expected)
    }

    @Test(arguments: [-1, 0, 5, 9])
    func desktopOutOfRangeIsNil(number: Int) {
        #expect(Desktops.space(number: number, in: displays) == nil)
    }

    @Test func desktopFollowsTheGivenDisplayOrder() {
        #expect(Desktops.space(number: 1, in: displays.reversed()) == SpaceKey(display: "B", space: 10))
    }

    @Test func noDisplaysHaveNoDesktops() {
        #expect(Desktops.space(number: 1, in: []) == nil)
    }

    @Test func grabPointIsFiveBelowTheCloseButtonCentre() {
        let point = Desktops.grabPoint(closeButton: CGRect(x: 20, y: 10, width: 14, height: 16))
        #expect(point == CGPoint(x: 27, y: 31))
    }
}
