import CoreGraphics

/// A window's CGWindowID.
public struct WindowID: Hashable, Comparable, ExpressibleByIntegerLiteral, Sendable {
    public let raw: UInt32

    public init(_ raw: UInt32) { self.raw = raw }
    public init(integerLiteral value: UInt32) { self.raw = value }

    public static func < (lhs: WindowID, rhs: WindowID) -> Bool { lhs.raw < rhs.raw }
}

/// The area a strip scrolls in: a display's visible frame (global top-left coordinates) and the gap.
public struct Viewport: Equatable, Sendable {
    public var frame: CGRect
    public var gap: CGFloat

    public init(frame: CGRect, gap: CGFloat = 16) {
        self.frame = frame
        self.gap = gap
    }
}

/// One column of the strip. One window per column until M3.
public struct Column: Equatable, Sendable {
    /// Width of a new column, as a fraction of the viewport (see `Strip.columnWidth`).
    public static let defaultWidth = 0.5

    public var windows: [WindowID]
    public var width: Double
    /// The narrowest width in points the column's window accepts; 0 = none.
    public var minimumWidth: CGFloat = 0

    public init(windows: [WindowID], width: Double = Column.defaultWidth) {
        self.windows = windows
        self.width = width
    }
}

/// An ordered row of columns scrolled by `viewOffset` (the strip x shown at the viewport's left edge).
/// Every mutation keeps the focused column fully visible with the least scrolling, and never
/// leaves empty space past either end.
public struct Strip: Equatable, Sendable {
    public private(set) var columns: [Column]
    /// nil iff the strip is empty.
    public private(set) var focusedIndex: Int?
    public private(set) var viewOffset: CGFloat
    /// The view from before the latest maximise, restored when that column goes back to ½.
    private var maximizedFrom: MaximizedView?

    /// The window that was maximised and the `viewOffset` it was maximised from.
    private struct MaximizedView: Equatable, Sendable {
        var window: WindowID
        var offset: CGFloat
    }

    public init() {
        self.init(columns: [], focusedIndex: nil, viewOffset: 0)
    }

    /// Stores its arguments as given. For tests.
    init(columns: [Column], focusedIndex: Int?, viewOffset: CGFloat) {
        self.columns = columns
        self.focusedIndex = focusedIndex
        self.viewOffset = viewOffset
    }

    /// Every window, in column order.
    public var windows: [WindowID] { columns.flatMap(\.windows) }

    public var focusedWindow: WindowID? {
        focusedIndex.flatMap { columns[$0].windows.first }
    }

    public func contains(_ window: WindowID) -> Bool {
        columnIndex(of: window) != nil
    }

    // MARK: Geometry (strip coordinates: x = 0 at the strip's left end)

    public func columnWidth(at index: Int, in viewport: Viewport) -> CGFloat {
        let w = viewport.frame.width, g = viewport.gap
        let fraction = columns[index].width * (w - g) - g
        // A minimum wider than the fraction (0.5 pt tolerance) makes the column full width, never
        // an in-between width.
        if columns[index].minimumWidth > fraction + 0.5 { return w - 2 * g }
        return min(fraction, w - 2 * g)
    }

    public func columnX(at index: Int, in viewport: Viewport) -> CGFloat {
        var x = viewport.gap
        for i in 0..<index { x += columnWidth(at: i, in: viewport) + viewport.gap }
        return x
    }

    // MARK: Mutations

    /// New column right of the focused one, which takes focus. False if already present.
    @discardableResult
    public mutating func insert(_ window: WindowID, in viewport: Viewport, minimumWidth: CGFloat = 0) -> Bool {
        guard !contains(window) else { return false }
        let index = focusedIndex.map { $0 + 1 } ?? 0
        columns.insert(newColumn(window, minimumWidth: minimumWidth), at: index)
        focusedIndex = index
        settle(in: viewport)
        return true
    }

    /// New column at the right end; the focus index stays (an empty strip focuses it). False if
    /// already present.
    @discardableResult
    public mutating func append(_ window: WindowID, in viewport: Viewport, minimumWidth: CGFloat = 0) -> Bool {
        guard !contains(window) else { return false }
        columns.append(newColumn(window, minimumWidth: minimumWidth))
        focusedIndex = focusedIndex ?? 0
        settle(in: viewport)
        return true
    }

    /// Removes the window's column. False if absent.
    @discardableResult
    public mutating func remove(_ window: WindowID, in viewport: Viewport) -> Bool {
        guard let index = columnIndex(of: window), let focused = focusedIndex else { return false }
        let removedWidth = columnWidth(at: index, in: viewport)
        if let first = columns[index].windows.first, first == maximizedFrom?.window { maximizedFrom = nil }
        columns.remove(at: index)
        if columns.isEmpty {
            focusedIndex = nil
        } else if index < focused {
            focusedIndex = focused - 1
            viewOffset -= removedWidth + viewport.gap
        } else if index == focused {
            focusedIndex = min(focused, columns.count - 1)
        }
        settle(in: viewport)
        return true
    }

    public mutating func focusLeft(in viewport: Viewport) {
        guard let focused = focusedIndex else { return }
        focusedIndex = max(focused - 1, 0)
        settle(in: viewport)
    }

    public mutating func focusRight(in viewport: Viewport) {
        guard let focused = focusedIndex else { return }
        focusedIndex = min(focused + 1, columns.count - 1)
        settle(in: viewport)
    }

    /// Focuses the window's column. False if absent.
    @discardableResult
    public mutating func focus(_ window: WindowID, in viewport: Viewport) -> Bool {
        guard let index = columnIndex(of: window) else { return false }
        focusedIndex = index
        settle(in: viewport)
        return true
    }

    /// `new` takes `old`'s place in its column (same index and width); the focus index stays.
    /// False (no change) if `old` is absent or `new` is already in the strip.
    @discardableResult
    public mutating func replace(_ old: WindowID, with new: WindowID, in viewport: Viewport) -> Bool {
        guard let index = columnIndex(of: old), !contains(new) else { return false }
        columns[index].windows = columns[index].windows.map { $0 == old ? new : $0 }
        if maximizedFrom?.window == old { maximizedFrom?.window = new }
        settle(in: viewport)
        return true
    }

    /// Sets the minimum width of the window's column. False if absent.
    @discardableResult
    public mutating func setMinimumWidth(_ width: CGFloat, for window: WindowID, in viewport: Viewport) -> Bool {
        guard let index = columnIndex(of: window) else { return false }
        columns[index].minimumWidth = width
        settle(in: viewport)
        return true
    }

    /// The focused column becomes full width, or ½ if it already is. Going back to ½ returns to the
    /// view from before the maximise, if this column was the latest one maximised.
    public mutating func toggleMaximize(in viewport: Viewport) {
        guard let focused = focusedIndex else { return }
        let first = columns[focused].windows.first
        if columns[focused].width != 1 {
            columns[focused].width = 1
            if let first { maximizedFrom = MaximizedView(window: first, offset: viewOffset) }
            settle(in: viewport)
            return
        }
        columns[focused].width = 0.5
        if let saved = maximizedFrom, saved.window == first {
            viewOffset = saved.offset
            maximizedFrom = nil
        }
        settle(in: viewport)
    }

    /// Swaps the focused column with its left neighbour; focus follows it.
    public mutating func moveLeft(in viewport: Viewport) {
        guard let focused = focusedIndex, focused > 0 else { return }
        swapFocused(with: focused - 1, in: viewport)
    }

    /// Swaps the focused column with its right neighbour; focus follows it.
    public mutating func moveRight(in viewport: Viewport) {
        guard let focused = focusedIndex, focused < columns.count - 1 else { return }
        swapFocused(with: focused + 1, in: viewport)
    }

    /// Re-applies the scroll rule after the viewport changed.
    public mutating func fit(in viewport: Viewport) {
        settle(in: viewport)
    }

    // MARK: Private

    private func newColumn(_ window: WindowID, minimumWidth: CGFloat) -> Column {
        var column = Column(windows: [window])
        column.minimumWidth = minimumWidth
        return column
    }

    private mutating func swapFocused(with other: Int, in viewport: Viewport) {
        guard let focused = focusedIndex else { return }
        columns.swapAt(focused, other)
        focusedIndex = other
        settle(in: viewport)
    }

    private func columnIndex(of window: WindowID) -> Int? {
        columns.firstIndex { $0.windows.contains(window) }
    }

    /// Minimum scroll so the focused column is fully visible, then (unless moving a column) the pair snap, then clamp into the strip's range.
    private mutating func settle(in viewport: Viewport) {
        let w = viewport.frame.width, g = viewport.gap
        if let focused = focusedIndex {
            let left = columnX(at: focused, in: viewport)
            let right = left + columnWidth(at: focused, in: viewport)
            if left - viewOffset < g { viewOffset = left - g }
            if right - viewOffset > w - g { viewOffset = right - (w - g) }
            snapToPair(focused, in: viewport)
        }
        var length = g
        for i in columns.indices { length += columnWidth(at: i, in: viewport) + g }
        viewOffset = min(max(viewOffset, 0), max(0, length - w))
    }

    private func isHalf(_ index: Int?, in viewport: Viewport) -> Bool {
        guard let index, columns.indices.contains(index) else { return false }
        return columnWidth(at: index, in: viewport) < viewport.frame.width - 2 * viewport.gap
    }

    /// With ½ and full only, a half column alone at the viewport's left or right slot leaves an
    /// empty half when a half partner sits on its other side; scroll so the pair fills the screen.
    /// full | ½ | full still leaves an empty half, and all-½ strips never trigger this.
    private mutating func snapToPair(_ focused: Int, in viewport: Viewport) {
        guard isHalf(focused, in: viewport) else { return }
        let w = viewport.frame.width, g = viewport.gap
        let left = columnX(at: focused, in: viewport)
        let width = columnWidth(at: focused, in: viewport)
        let step = width + g
        let leftHalf = isHalf(focused - 1, in: viewport), rightHalf = isHalf(focused + 1, in: viewport)
        if abs(left - viewOffset - g) < 0.5, leftHalf, !rightHalf {
            viewOffset -= step
        } else if abs(left + width - viewOffset - (w - g)) < 0.5, rightHalf, !leftHalf {
            viewOffset += step
        }
    }
}
