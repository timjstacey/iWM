import CoreGraphics

/// Startup order of a tile's windows: left to right by frame (then top to bottom, then window
/// ID); windows without a frame last, by window ID.
public func adoptionOrder(_ windows: [WindowID: CGRect?]) -> [WindowID] {
    func key(_ window: WindowID) -> (Int, CGFloat, CGFloat, UInt32) {
        guard let frame = windows[window] ?? nil else { return (1, 0, 0, window.raw) }
        return (0, frame.minX, frame.minY, window.raw)
    }
    return windows.keys.sorted { key($0) < key($1) }
}
