import CoreGraphics

/// A display's frame in global top-left coordinates (origin at the top-left of the main display,
/// y grows downwards).
public struct DisplayGeom: Equatable, Sendable {
    public var frame: CGRect
    /// Height of the band at the top that a window's top edge can't enter (menu bar). WindowServer
    /// clamps a window's top to frame.minY + topInset.
    public var topInset: CGFloat

    public init(frame: CGRect, topInset: CGFloat = 0) {
        self.frame = frame
        self.topInset = topInset
    }
}

public struct ParkSpot: Equatable, Sendable {
    public var origin: CGPoint
    /// The part of the parked window that stays visible (always on the home display).
    public var visible: CGRect
}

/// Where to park a window of `size` that belongs to `displays[home]`.
/// Rules: the parked window must not overlap any other display by even one point, and it must
/// keep at least `sliver` × `sliver` on its home display (a window entirely off every display
/// gets clamped back by WindowServer), and only a sliver of it may show (`sliver` wide, or
/// `titleBand` tall at the bottom edge). Among the spots that qualify, the one with the smallest
/// visible area wins; ties prefer the bottom edge, then the left side, then the smaller y.
/// Returns nil when no spot qualifies (the home display is boxed in by neighbours).
///
/// `titleBand`: how far the window's top must stay above the display's bottom edge. Measured in
/// phase 02: AppKit clamps a window's top to `maxY - titleBand` (32 pt for TextEdit, Terminal and
/// VS Code; 52 pt for Safari, whose toolbar is its title bar). Pass the value read back from AX
/// after one bottom park, or a safe default (52) before that.
public func parkingSpot(displays: [DisplayGeom], home: Int, size: CGSize, sliver s: CGFloat = 1,
                        titleBand: CGFloat = 52) -> ParkSpot? {
    let d = displays[home].frame
    let top = d.minY + displays[home].topInset
    let others = displays.indices.filter { $0 != home }.map { displays[$0].frame }
    let w = size.width, h = size.height
    let xLo = d.minX - w + s, xHi = d.maxX - s       // leftmost / rightmost x that keeps s visible
    let yLo = top, yHi = d.maxY - max(titleBand, s)  // top clamp / lowest y the bottom clamp allows
    guard xLo <= xHi, yLo <= yHi else { return nil }

    // Candidate coordinates: the extremes, plus the positions that just clear each neighbour.
    var xs: [CGFloat] = [xLo, xHi, d.minX, d.maxX - w]
    var ys: [CGFloat] = [yHi, yLo]
    for o in others {
        xs += [o.maxX, o.minX - w]
        ys += [o.maxY, o.minY - h]
    }
    let cx = Set(xs.map { min(max($0, xLo), xHi) })
    let cy = Set(ys.map { min(max($0, yLo), yHi) })

    var best: (spot: ParkSpot, key: (CGFloat, Int, CGFloat, CGFloat))?
    for x in cx {
        for y in cy {
            let r = CGRect(x: x, y: y, width: w, height: h)
            if others.contains(where: { overlaps($0, r) }) { continue }
            let v = r.intersection(d)
            // At least s × s stays visible, and it must be a sliver: s wide, or no taller than the
            // title band the bottom clamp leaves.
            guard v.width >= s, v.height >= s, v.width <= s || v.height <= max(titleBand, s) else { continue }
            // Smaller area first; then bottom edge (y == yHi); then smaller x (left side); then smaller y.
            let key = (v.width * v.height, y == yHi ? 0 : 1, x, y)
            if let current = best, current.key <= key { continue }
            best = (ParkSpot(origin: CGPoint(x: x, y: y), visible: v), key)
        }
    }
    return best?.spot
}

/// The spot to ask for on a window's first park, to learn its title band: a bottom spot's x with
/// y one point above the home display's bottom edge (WindowServer clamps it to maxY − band, and the
/// read-back gives the band). Nil when `spot` is not a bottom spot.
public func titleBandProbe(spot: CGPoint, home: DisplayGeom, defaultBand: CGFloat = 52) -> CGPoint? {
    let bottom = home.frame.maxY
    guard abs(spot.y - (bottom - defaultBand)) < 0.5 else { return nil }
    return CGPoint(x: spot.x, y: bottom - 1)
}

/// The title band a probe revealed: the home display's bottom edge minus where the window landed,
/// clamped to 1...200.
public func learnedTitleBand(home: DisplayGeom, landedY: CGFloat) -> CGFloat {
    min(max(home.frame.maxY - landedY, 1), 200)
}

/// Where to put a parked column's window: the parking spot's origin or, when the display is boxed
/// in, on screen at the strip's edge on the column's `side`.
public func parkedOrigin(size: CGSize, side: Side, displays: [DisplayGeom], home: Int,
                         viewport: Viewport, titleBand: CGFloat = 52) -> CGPoint {
    if let spot = parkingSpot(displays: displays, home: home, size: size, titleBand: titleBand) {
        return spot.origin
    }
    let frame = viewport.frame, g = viewport.gap
    let x = side == .left ? frame.minX + g : frame.maxX - g - size.width
    return CGPoint(x: x, y: frame.minY + g)
}

/// True when the two rectangles share area (touching edges do not count).
func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
    let i = a.intersection(b)
    return !i.isNull && i.width > 0 && i.height > 0
}
