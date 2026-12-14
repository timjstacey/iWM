import CoreGraphics

/// Startup order of a tile's windows, by frame: landscape left to right, then top to bottom;
/// portrait top to bottom, then left to right; then window ID. Windows without a frame last,
/// by window ID.
public func adoptionOrder(_ windows: [WindowID: CGRect?], orientation: Orientation) -> [WindowID] {
    func key(_ window: WindowID) -> (Int, CGFloat, CGFloat, UInt32) {
        guard let frame = windows[window] ?? nil else { return (1, 0, 0, window.raw) }
        switch orientation {
        case .landscape: return (0, frame.minX, frame.minY, window.raw)
        case .portrait: return (0, frame.minY, frame.minX, window.raw)
        }
    }
    return windows.keys.sorted { key($0) < key($1) }
}
