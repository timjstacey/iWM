import CoreGraphics
import IWMCore

// Shared by the drop, drop-resize and drop-move tests (phase 19).

/// How far each edge of a window's frame moves in a drag; positive is right / down.
struct EdgeShift: Sendable {
    var left: CGFloat = 0
    var right: CGFloat = 0
    var top: CGFloat = 0
    var bottom: CGFloat = 0

    /// The whole frame moves by (dx, dy): a title-bar drag.
    static func translate(dx: CGFloat, dy: CGFloat) -> EdgeShift {
        EdgeShift(left: dx, right: dx, top: dy, bottom: dy)
    }
}

func shifted(_ frame: CGRect, by shift: EdgeShift) -> CGRect {
    CGRect(
        x: frame.minX + shift.left, y: frame.minY + shift.top,
        width: frame.width + shift.right - shift.left, height: frame.height + shift.bottom - shift.top)
}

/// The window's solved frame on the display's active tile.
func slot(_ ws: Workspaces, _ window: WindowID, on display: String = "A") -> CGRect {
    ws.layout(on: display)?.frames[window] ?? .null
}

/// Drops `window` after its edges moved by `shift` from its solved frame (the read-back).
func drop(_ ws: inout Workspaces, _ window: WindowID, _ shift: EdgeShift, on display: String = "A") -> DropResult {
    let old = slot(ws, window, on: display)
    return ws.drop(window, from: old, to: shifted(old, by: shift))
}

/// Landscape 1000 x 802, gap 16: usable width 952, master 476 wide, stack x 508...984 (476 wide),
/// total stack height 802 - 4*16 = 738 so three rows are 246 each at tops 16, 278, 540.
let dropLandscape = Viewport(frame: CGRect(x: 0, y: 0, width: 1000, height: 802), gap: 16)

/// Portrait 800 x 1200, gap 16: with two stack rows usable height 1200 - 4*16 = 1136; master 568
/// (16...584), rows 284 each at tops 600 and 900.
let dropPortrait = Viewport(frame: CGRect(x: 0, y: 0, width: 800, height: 1200), gap: 16)

let dropSpace = SpaceKey(display: "A", space: 1)

/// Display "A", Space 1, `viewport`, the windows inserted in order (first is the master).
func dropWorkspaces(_ viewport: Viewport, _ ids: [WindowID]) -> Workspaces {
    var ws = Workspaces()
    ws.setViewport(viewport, for: "A")
    ws.setActiveSpace(1, on: "A")
    for id in ids { ws.insert(id, into: dropSpace) }
    return ws
}
