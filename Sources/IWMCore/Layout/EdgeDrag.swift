import CoreGraphics

/// The edges of a window's frame.
public struct Edges: OptionSet, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let left = Edges(rawValue: 1 << 0)
    public static let right = Edges(rawValue: 1 << 1)
    public static let top = Edges(rawValue: 1 << 2)
    public static let bottom = Edges(rawValue: 1 << 3)
}

/// What a user drag did to a window's frame.
public enum DragKind: Equatable, Sendable {
    /// No edge moved beyond the tolerance.
    case none
    /// The size stayed and the origin moved: a title-bar drag.
    case move
    /// The size changed; the edges that moved (a corner drag moves two).
    case resize(Edges)
}

/// What a drop changed in the tiles.
public enum DropResult: Equatable, Sendable {
    /// Nothing moved, or the window is in no active tile; nothing to write.
    case unchanged
    /// The window goes back to its slot.
    case snapBack
    /// The tile's ratio or weights changed.
    case resized
    /// The window left its tile and joined this Space's tile.
    case moved(SpaceKey)
    /// The window took the slot of this window of the same tile, which took the window's slot.
    case swapped(WindowID)
}

public enum EdgeDrag {
    /// Classifies the change from `old` to `new`; an edge counts as moved when it is over
    /// `tolerance` points away from where it was.
    public static func classify(old: CGRect, new: CGRect, tolerance: CGFloat = 2) -> DragKind {
        var edges: Edges = []
        if abs(new.minX - old.minX) > tolerance { edges.insert(.left) }
        if abs(new.maxX - old.maxX) > tolerance { edges.insert(.right) }
        if abs(new.minY - old.minY) > tolerance { edges.insert(.top) }
        if abs(new.maxY - old.maxY) > tolerance { edges.insert(.bottom) }
        guard !edges.isEmpty else { return .none }
        let resized = abs(new.width - old.width) > tolerance || abs(new.height - old.height) > tolerance
        return resized ? .resize(edges) : .move
    }
}
