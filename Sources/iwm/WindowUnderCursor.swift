import AppKit
import IWMCore

/// Finds the window under the cursor from the on-screen window list: bounds, layer and owner only,
/// so no Screen Recording permission is needed.
enum WindowUnderCursor {
    /// The normal-layer windows containing the cursor that are not iWM's own, frontmost first;
    /// empty over nothing, the desktop or a non-window surface.
    static func candidates() -> [WindowID] {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return [] }
        let mouse = NSEvent.mouseLocation
        let point = CGPoint(x: mouse.x, y: primaryHeight - mouse.y)
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let ownPid = ProcessInfo.processInfo.processIdentifier
        return list.filter { isCandidate($0, at: point, ownPid: ownPid) }
            .compactMap { ($0[kCGWindowNumber as String] as? UInt32).map { WindowID($0) } }
    }

    /// Whether the window-list entry is a layer-0 window of another app that contains `point`.
    private static func isCandidate(
        _ entry: [String: Any], at point: CGPoint, ownPid: Int32
    ) -> Bool {
        guard entry[kCGWindowLayer as String] as? Int == 0,
              entry[kCGWindowOwnerPID as String] as? Int32 != ownPid,
              entry[kCGWindowNumber as String] is UInt32,
              let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds) else { return false }
        return frame.contains(point)
    }
}
