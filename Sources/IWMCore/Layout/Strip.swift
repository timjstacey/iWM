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

/// One column of the strip. M1: one window per column.
public struct Column: Equatable, Sendable {
    /// Width of a new column, as a fraction of the viewport (see `Strip.columnWidth`).
    public static let defaultWidth = 0.5

    public var windows: [WindowID]
    public var width: Double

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
        return min(columns[index].width * (w - g) - g, w - 2 * g)
    }

    public func columnX(at index: Int, in viewport: Viewport) -> CGFloat {
        var x = viewport.gap
        for i in 0..<index { x += columnWidth(at: i, in: viewport) + viewport.gap }
        return x
    }

    // MARK: Mutations

    /// New column right of the focused one, which takes focus. False if already present.
    @discardableResult
    public mutating func insert(_ window: WindowID, in viewport: Viewport) -> Bool {
        guard !contains(window) else { return false }
        let index = focusedIndex.map { $0 + 1 } ?? 0
        columns.insert(Column(windows: [window]), at: index)
        focusedIndex = index
        settle(in: viewport)
        return true
    }

    /// New column at the right end; the focus index stays (an empty strip focuses it). False if
    /// already present.
    @discardableResult
    public mutating func append(_ window: WindowID, in viewport: Viewport) -> Bool {
        guard !contains(window) else { return false }
        columns.append(Column(windows: [window]))
        focusedIndex = focusedIndex ?? 0
        settle(in: viewport)
        return true
    }

    /// Removes the window's column. False if absent.
    @discardableResult
    public mutating func remove(_ window: WindowID, in viewport: Viewport) -> Bool {
        guard let index = columnIndex(of: window), let focused = focusedIndex else { return false }
        let removedWidth = columnWidth(at: index, in: viewport)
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
        settle(in: viewport)
        return true
    }

    /// Re-applies the scroll rule after the viewport changed.
    public mutating func fit(in viewport: Viewport) {
        settle(in: viewport)
    }

    // MARK: Private

    private func columnIndex(of window: WindowID) -> Int? {
        columns.firstIndex { $0.windows.contains(window) }
    }

    /// Minimum scroll so the focused column is fully visible, then clamp into the strip's range.
    private mutating func settle(in viewport: Viewport) {
        let w = viewport.frame.width, g = viewport.gap
        if let focused = focusedIndex {
            let left = columnX(at: focused, in: viewport)
            let right = left + columnWidth(at: focused, in: viewport)
            if left - viewOffset < g { viewOffset = left - g }
            if right - viewOffset > w - g { viewOffset = right - (w - g) }
        }
        var length = g
        for i in columns.indices { length += columnWidth(at: i, in: viewport) + g }
        viewOffset = min(max(viewOffset, 0), max(0, length - w))
    }
}
