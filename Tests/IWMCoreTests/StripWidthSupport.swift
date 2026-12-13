import CoreGraphics
@testable import IWMCore

/// A one-window column (window id `id`) with a width fraction, and minimum.
func column(_ id: UInt32, width: Double = 0.5, minimum: CGFloat = 0) -> Column {
    var column = Column(windows: [WindowID(id)], width: width)
    column.minimumWidth = minimum
    return column
}

/// A strip of the columns with the given focus and offset.
func strip(columns: [Column], focused: Int, offset: CGFloat) -> Strip {
    Strip(columns: columns, focusedIndex: focused, viewOffset: offset)
}

/// The focused column is fully visible (inside the gaps) and there is no empty space past either end.
func invariantsHold(_ strip: Strip, in viewport: Viewport = laptopViewport) -> Bool {
    guard let focused = strip.focusedIndex else { return strip.viewOffset == 0 }
    let w = viewport.frame.width, g = viewport.gap
    let left = strip.columnX(at: focused, in: viewport) - strip.viewOffset
    let right = left + strip.columnWidth(at: focused, in: viewport)
    var length = g
    for i in strip.columns.indices { length += strip.columnWidth(at: i, in: viewport) + g }
    let epsilon: CGFloat = 0.001
    return left >= g - epsilon && right <= w - g + epsilon
        && strip.viewOffset >= -epsilon && strip.viewOffset <= max(0, length - w) + epsilon
}
