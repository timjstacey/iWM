import CoreGraphics

/// Startup order of a strip's windows: left to right by frame (then top to bottom, then window
/// ID); windows without a frame last, by window ID.
public func adoptionOrder(_ windows: [WindowID: CGRect?]) -> [WindowID] {
    func key(_ window: WindowID) -> (Int, CGFloat, CGFloat, UInt32) {
        guard let frame = windows[window] ?? nil else { return (1, 0, 0, window.raw) }
        return (0, frame.minX, frame.minY, window.raw)
    }
    return windows.keys.sorted { key($0) < key($1) }
}

/// Where parked windows go when iWM lets go of them (pause, quit): each side cascades from its
/// top corner inside the gap, 24 pt further inwards and down per window, in window order.
public func restoreOrigins(_ parked: [WindowID: ParkedWindow], viewport: Viewport) -> [WindowID: CGPoint] {
    let step: CGFloat = 24, area = viewport.frame, g = viewport.gap
    var origins: [WindowID: CGPoint] = [:]
    for side in [Side.left, .right] {
        let windows = parked.filter { $0.value.side == side }.keys.sorted()
        for (index, window) in windows.enumerated() {
            let offset = CGFloat(index) * step
            let x = side == .left ? area.minX + g + offset : area.maxX - g - parked[window]!.size.width - offset
            origins[window] = CGPoint(x: x, y: area.minY + g + offset)
        }
    }
    return origins
}
