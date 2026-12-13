import CoreGraphics

/// A Cocoa rectangle (origin at the bottom-left of the primary display, y up) in global top-left
/// coordinates.
public func topLeftRect(_ cocoa: CGRect, primaryHeight: CGFloat) -> CGRect {
    CGRect(x: cocoa.minX, y: primaryHeight - cocoa.maxY, width: cocoa.width, height: cocoa.height)
}

/// A display's geometry from its Cocoa `frame` and `visibleFrame`: the frame in top-left
/// coordinates and the menu-bar band as the top inset.
public func displayGeom(frame: CGRect, visibleFrame: CGRect, primaryHeight: CGFloat) -> DisplayGeom {
    let full = topLeftRect(frame, primaryHeight: primaryHeight)
    let visible = topLeftRect(visibleFrame, primaryHeight: primaryHeight)
    return DisplayGeom(frame: full, topInset: visible.minY - full.minY)
}

/// The visible frame with any menu bar along the display's top edge taken out (all top-left).
/// `visibleFrame` excludes the menu bar only on the main display, but with separate Spaces every
/// display has one; `menuBars` are WindowServer's "Menubar" windows.
public func excludingMenuBars(_ visible: CGRect, display: CGRect, menuBars: [CGRect]) -> CGRect {
    let tolerance: CGFloat = 1
    var top = visible.minY
    for bar in menuBars
    where abs(bar.minY - display.minY) <= tolerance && bar.maxX > display.minX && bar.minX < display.maxX {
        top = max(top, bar.maxY)
    }
    return CGRect(x: visible.minX, y: top, width: visible.width, height: visible.maxY - top)
}
