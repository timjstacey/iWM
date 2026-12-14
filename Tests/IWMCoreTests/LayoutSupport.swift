import CoreGraphics
import IWMCore

// Shared by the Tile, Solver and Workspaces tests.

/// Laptop visible frame below a 30 pt menu bar; gap 16 (the default).
let laptopViewport = Viewport(frame: CGRect(x: 0, y: 30, width: 1440, height: 870), gap: 16)

/// Landscape frame with clean numbers: right edge 1440, bottom edge 900.
let landscapeViewport = Viewport(frame: CGRect(x: 0, y: 32, width: 1440, height: 868), gap: 16)

/// A portrait display to the right of the laptop.
let portraitViewport = Viewport(frame: CGRect(x: 1440, y: 0, width: 1080, height: 1920), gap: 16)

func near(_ a: CGFloat?, _ b: CGFloat, tolerance: CGFloat = 0.001) -> Bool {
    guard let a else { return false }
    return abs(a - b) <= tolerance
}

func near(_ a: Double?, _ b: Double, tolerance: Double = 0.0001) -> Bool {
    guard let a else { return false }
    return abs(a - b) <= tolerance
}

func near(_ a: [Double]?, _ b: [Double], tolerance: Double = 0.0001) -> Bool {
    guard let a, a.count == b.count else { return false }
    return zip(a, b).allSatisfy { abs($0 - $1) <= tolerance }
}

func near(_ a: CGRect?, _ b: CGRect, tolerance: CGFloat = 0.001) -> Bool {
    guard let a else { return false }
    return near(a.minX, b.minX, tolerance: tolerance) && near(a.minY, b.minY, tolerance: tolerance)
        && near(a.width, b.width, tolerance: tolerance) && near(a.height, b.height, tolerance: tolerance)
}

/// A tile built by inserting the windows in order: the first is the master, the rest stack top to
/// bottom, and the last inserted is focused.
func tileOf(_ ids: [WindowID]) -> Tile {
    var tile = Tile()
    for id in ids { tile.insert(id) }
    return tile
}

/// `tileOf(ids)` with `focus` focused.
func tileOf(_ ids: [WindowID], focus: WindowID) -> Tile {
    var tile = tileOf(ids)
    tile.focus(focus)
    return tile
}
