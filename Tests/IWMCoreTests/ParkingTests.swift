import Testing
import CoreGraphics
import IWMCore

private func geom(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, inset: CGFloat = 0) -> DisplayGeom {
    DisplayGeom(frame: CGRect(x: x, y: y, width: w, height: h), topInset: inset)
}

private let laptop = geom(0, 0, 1440, 900, inset: 30)
private let small = CGSize(width: 700, height: 500)
private let large = CGSize(width: 1400, height: 860)

struct ParkCase: Sendable, CustomTestStringConvertible {
    let layout: String
    let displays: [DisplayGeom]
    let home: Int
    let size: CGSize
    /// origin x, y, then visible x, y, w, h. nil: boxed in.
    let expected: [CGFloat]?

    var testDescription: String { "\(layout), display \(home), \(Int(size.width))x\(Int(size.height))" }
}

/// Two rows per display, in the selftest's order: 700x500 then 1400x860. Each row is
/// [origin x, origin y, visible x, visible y, visible w, visible h] or nil for "none".
private func cases(_ layout: String, _ displays: [DisplayGeom], _ rows: [[CGFloat]?]) -> [ParkCase] {
    rows.enumerated().map { i, row in
        ParkCase(layout: layout, displays: displays, home: i / 2, size: i % 2 == 0 ? small : large, expected: row)
    }
}

private let dellRight = [laptop, geom(1440, 0, 1920, 1080, inset: 25)]
private let dellLeft = [laptop, geom(-1920, 0, 1920, 1080, inset: 25)]
private let dellAbove = [laptop, geom(-240, -1080, 1920, 1080, inset: 25)]
private let dellBelow = [laptop, geom(-240, 900, 1920, 1080, inset: 25)]
private let threeInRow = [laptop, geom(-1920, 0, 1920, 1080, inset: 25), geom(1440, 0, 1920, 1080, inset: 25)]
private let diagonal = [laptop, geom(1440, 900, 1920, 1080, inset: 25)]
private let boxedIn = [laptop, geom(-1920, 0, 1920, 1080), geom(1440, 0, 1920, 1080), geom(-240, 900, 1920, 1080)]

private let selftestCases: [ParkCase] =
    cases("laptop alone", [laptop], [
        [-699, 848, 0, 848, 1, 52], [-1399, 848, 0, 848, 1, 52],
    ])
    + cases("Dell right", dellRight, [
        [-699, 848, 0, 848, 1, 52], [-1399, 848, 0, 848, 1, 52],
        [741, 1028, 1440, 1028, 1, 52], [41, 1028, 1440, 1028, 1, 52],
    ])
    + cases("Dell left", dellLeft, [
        [1439, 848, 1439, 848, 1, 52], [1439, 848, 1439, 848, 1, 52],
        [-2619, 1028, -1920, 1028, 1, 52], [-3319, 1028, -1920, 1028, 1, 52],
    ])
    + cases("Dell above", dellAbove, [
        [-699, 848, 0, 848, 1, 52], [-1399, 848, 0, 848, 1, 52],
        [-939, -52, -240, -52, 1, 52], [-1639, -52, -240, -52, 1, 52],
    ])
    + cases("Dell below", dellBelow, [
        [], [],  // laptop: y is a tie, see DellBelowLaptopTests
        [-939, 1928, -240, 1928, 1, 52], [-1639, 1928, -240, 1928, 1, 52],
    ]).filter { $0.home == 1 }
    + cases("three in a row", threeInRow, [
        [0, 848, 0, 848, 700, 52], [0, 848, 0, 848, 1400, 52],
        [-2619, 1028, -1920, 1028, 1, 52], [-3319, 1028, -1920, 1028, 1, 52],
        [741, 1028, 1440, 1028, 1, 52], [41, 1028, 1440, 1028, 1, 52],
    ])
    + cases("diagonal", diagonal, [
        [-699, 848, 0, 848, 1, 52], [-1399, 848, 0, 848, 1, 52],
        [741, 1928, 1440, 1928, 1, 52], [41, 1928, 1440, 1928, 1, 52],
    ])
    + cases("boxed in", boxedIn, [
        nil, nil,
        [-2619, 1028, -1920, 1028, 1, 52], [-3319, 1028, -1920, 1028, 1, 52],
        [3359, 1028, 3359, 1028, 1, 52], [3359, 1028, 3359, 1028, 1, 52],
        [-939, 1928, -240, 1928, 1, 52], [-1639, 1928, -240, 1928, 1, 52],
    ])

@Suite struct ParkingSelftestTests {
    @Test(arguments: selftestCases)
    func spotMatchesSelftestResult(_ c: ParkCase) {
        let spot = parkingSpot(displays: c.displays, home: c.home, size: c.size)
        guard let e = c.expected else {
            #expect(spot == nil)
            return
        }
        #expect(near(spot?.origin, CGPoint(x: e[0], y: e[1])))
        #expect(near(spot?.visible, CGRect(x: e[2], y: e[3], width: e[4], height: e[5])))
    }
}

/// Laptop above a Dell: the window can't take the bottom edge (it would overlap the Dell), so it
/// parks as a full-height 1 pt strip on the left edge. Several y values give the same area (the
/// 02 selftest picked 400 and 30 through Set order); the tie-break "smaller y last" pins it to the
/// top clamp, 30.
@Suite struct ParkingDellBelowLaptopTests {
    @Test(arguments: [(small, -699.0), (large, -1399.0)])
    func laptopParksAsFullHeightSliverOnLeftEdgeAtTheTop(size: CGSize, x: Double) {
        let spot = parkingSpot(displays: dellBelow, home: 0, size: size)
        #expect(near(spot?.origin, CGPoint(x: x, y: 30)))
        #expect(near(spot?.visible, CGRect(x: 0, y: 30, width: 1, height: size.height)))
    }
}

// MARK: Second desk

private let landscape = geom(0, 0, 2560, 1440)
private let portraitTopsAligned = geom(-1440, 0, 1440, 2560)
private let portraitBottomsAligned = geom(-1440, -1120, 1440, 2560)

struct DeskCase: Sendable, CustomTestStringConvertible {
    let arrangement: String
    let displays: [DisplayGeom]
    let home: Int
    let size: CGSize
    let origin: CGPoint
    let visible: CGRect

    var testDescription: String { "\(arrangement), display \(home), \(Int(size.width))x\(Int(size.height))" }
}

private func deskCases(_ name: String, _ portrait: DisplayGeom, portraitMaxY: CGFloat) -> [DeskCase] {
    let displays = [landscape, portrait]
    return [small, large].flatMap { size -> [DeskCase] in
        let w = size.width
        return [
            DeskCase(arrangement: name, displays: displays, home: 0, size: size,
                     origin: CGPoint(x: 2559, y: 1440 - 52),
                     visible: CGRect(x: 2559, y: 1440 - 52, width: 1, height: 52)),
            DeskCase(arrangement: name, displays: displays, home: 1, size: size,
                     origin: CGPoint(x: -1440 - w + 1, y: portraitMaxY - 52),
                     visible: CGRect(x: -1440, y: portraitMaxY - 52, width: 1, height: 52)),
        ]
    }
}

private let deskTable = deskCases("tops aligned", portraitTopsAligned, portraitMaxY: 2560)
    + deskCases("bottoms aligned", portraitBottomsAligned, portraitMaxY: 1440)

@Suite struct ParkingSecondDeskTests {
    @Test(arguments: deskTable)
    func landscapeParksBottomRightAndPortraitBottomLeft(_ c: DeskCase) {
        let spot = parkingSpot(displays: c.displays, home: c.home, size: c.size)
        #expect(near(spot?.origin, c.origin))
        #expect(near(spot?.visible, c.visible))
    }
}

// MARK: Options and fallback

@Suite struct ParkingOptionTests {
    @Test func customTitleBandMovesBottomEdgeSpot() {
        let spot = parkingSpot(displays: [laptop], home: 0, size: small, titleBand: 32)
        #expect(near(spot?.origin, CGPoint(x: -699, y: 868)))
        #expect(near(spot?.visible, CGRect(x: 0, y: 868, width: 1, height: 32)))
    }

    @Test func parkedOriginIsTheSpotOriginWhenOneExists() {
        let origin = parkedOrigin(size: small, side: .left, displays: [laptop], home: 0,
                                  viewport: laptopViewport, titleBand: 52)
        #expect(near(origin, CGPoint(x: -699, y: 848)))
    }

    @Test func parkedOriginIgnoresSideWhenSpotExists() {
        let origin = parkedOrigin(size: small, side: .right, displays: dellRight, home: 1,
                                  viewport: laptopViewport, titleBand: 52)
        #expect(near(origin, CGPoint(x: 741, y: 1028)))
    }

    @Test func boxedInLeftSideStaysOnScreenAtLeftEdge() {
        let origin = parkedOrigin(size: small, side: .left, displays: boxedIn, home: 0,
                                  viewport: laptopViewport, titleBand: 52)
        #expect(near(origin, CGPoint(x: 16, y: 46)))
    }

    @Test func boxedInRightSideStaysOnScreenAtRightEdge() {
        // x = maxX - g - width = 1440 - 16 - 700.
        let origin = parkedOrigin(size: small, side: .right, displays: boxedIn, home: 0,
                                  viewport: laptopViewport, titleBand: 52)
        #expect(near(origin, CGPoint(x: 724, y: 46)))
    }
}
