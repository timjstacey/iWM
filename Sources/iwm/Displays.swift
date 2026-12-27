import AppKit
import IWMCore

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// The display UUID, as SkyLight and the Registry name displays.
    var displayUUID: String? {
        guard let id = displayID, let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

/// A display as the Controller lays out on it, in global top-left coordinates.
struct DisplayInfo: Equatable {
    let uuid: String
    let geom: DisplayGeom
    /// The visible frame: menu bar and Dock excluded.
    let viewport: Viewport

    /// The current displays, primary first. The menu bar is taken out of every display, not only
    /// the main one (`visibleFrame` leaves it in on the others). `gap` and the offsets are the config's.
    @MainActor static func current(gap: CGFloat, deckOffset: CGSize, masterDeckOffset: CGSize) -> [DisplayInfo] {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return [] }
        let bars = menuBars()
        return NSScreen.screens.compactMap { screen in
            guard let uuid = screen.displayUUID else { return nil }
            let full = topLeftRect(screen.frame, primaryHeight: primaryHeight)
            let visible = excludingMenuBars(
                topLeftRect(screen.visibleFrame, primaryHeight: primaryHeight), display: full, menuBars: bars)
            return DisplayInfo(
                uuid: uuid,
                geom: DisplayGeom(frame: full, topInset: visible.minY - full.minY),
                viewport: Viewport(frame: visible, gap: gap, deckOffset: deckOffset, masterDeckOffset: masterDeckOffset))
        }
    }

    /// True when both lists have the same displays with the same geometry and visible frames; the gap
    /// and deck offsets are not compared, so a change of those alone is not a change of the display set.
    static func sameGeometry(_ a: [DisplayInfo], _ b: [DisplayInfo]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { $0.uuid == $1.uuid && $0.geom == $1.geom && $0.viewport.frame == $1.viewport.frame }
    }

    /// WindowServer's on-screen "Menubar" windows, in global top-left coordinates.
    private static func menuBars() -> [CGRect] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowOwnerName as String] as? String == "Window Server",
                info[kCGWindowName as String] as? String == "Menubar",
                let bounds = info[kCGWindowBounds as String] as? NSDictionary
            else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }
    }
}
