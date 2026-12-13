import Testing
import CoreGraphics
import IWMCore

private let laptop = DisplayGeom(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), topInset: 30)
private let dell = DisplayGeom(frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080), topInset: 25)

@Suite struct TitleBandProbeTests {
    @Test func aBottomSpotProbesOnePointAboveTheBottomEdge() {
        let probe = titleBandProbe(spot: CGPoint(x: -699, y: 848), home: laptop)
        #expect(probe == CGPoint(x: -699, y: 899))
    }

    @Test func theProbeUsesTheHomeDisplaysBottomEdge() {
        let probe = titleBandProbe(spot: CGPoint(x: 741, y: 1028), home: dell)
        #expect(probe == CGPoint(x: 741, y: 1079))
    }

    @Test func aCustomDefaultBandDecidesWhatABottomSpotIs() {
        let probe = titleBandProbe(spot: CGPoint(x: -699, y: 868), home: laptop, defaultBand: 32)
        #expect(probe == CGPoint(x: -699, y: 899))
    }

    @Test func aSpotAtAnotherBandIsNotABottomSpot() {
        #expect(titleBandProbe(spot: CGPoint(x: -699, y: 868), home: laptop) == nil)
    }

    @Test(arguments: [CGPoint(x: -699, y: 30), CGPoint(x: 1439, y: 400), CGPoint(x: 0, y: 900)])
    func aNonBottomSpotHasNoProbe(spot: CGPoint) {
        #expect(titleBandProbe(spot: spot, home: laptop) == nil)
    }
}

@Suite struct LearnedTitleBandTests {
    @Test(arguments: [(868.0, 32.0), (848.0, 52.0), (899.0, 1.0), (700.0, 200.0)])
    func theBandIsTheDistanceFromTheBottomEdge(landedY: Double, band: Double) {
        #expect(learnedTitleBand(home: laptop, landedY: CGFloat(landedY)) == CGFloat(band))
    }

    @Test(arguments: [(900.0, 1.0), (950.0, 1.0), (600.0, 200.0), (0.0, 200.0)])
    func theBandIsClampedToOneThroughTwoHundred(landedY: Double, band: Double) {
        #expect(learnedTitleBand(home: laptop, landedY: CGFloat(landedY)) == CGFloat(band))
    }

    @Test func theBottomEdgeIsTheHomeDisplaysMaxY() {
        #expect(learnedTitleBand(home: dell, landedY: 1048) == 32)
    }
}
