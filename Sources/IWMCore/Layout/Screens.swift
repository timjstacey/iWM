import CoreGraphics

/// A display's frame in global top-left coordinates (origin at the top-left of the main display,
/// y grows downwards).
public struct DisplayGeom: Equatable, Sendable {
    public var frame: CGRect
    /// Height of the band at the top that a window's top edge can't enter (menu bar).
    public var topInset: CGFloat

    public init(frame: CGRect, topInset: CGFloat = 0) {
        self.frame = frame
        self.topInset = topInset
    }
}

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

/// `frame` with its size kept and its centre on `visible`'s. On an axis where the window is larger
/// than `visible`, its origin is `visible`'s minimum on that axis.
public func centred(_ frame: CGRect, in visible: CGRect) -> CGRect {
    func origin(_ size: CGFloat, _ low: CGFloat, _ extent: CGFloat) -> CGFloat {
        size > extent ? low : low + (extent - size) / 2
    }
    return CGRect(
        x: origin(frame.width, visible.minX, visible.width), y: origin(frame.height, visible.minY, visible.height),
        width: frame.width, height: frame.height)
}

/// The index of the display holding `frame`'s centre, else the one it overlaps most; nil when it
/// touches none.
public func display(for frame: CGRect, among displays: [CGRect]) -> Int? {
    let centre = CGPoint(x: frame.midX, y: frame.midY)
    if let index = displays.firstIndex(where: { $0.contains(centre) }) { return index }
    let overlaps = displays.map { area($0.intersection(frame)) }
    guard let best = overlaps.max(), best > 0 else { return nil }
    return overlaps.firstIndex(of: best)
}

private func area(_ rect: CGRect) -> CGFloat {
    rect.isNull ? 0 : rect.width * rect.height
}
