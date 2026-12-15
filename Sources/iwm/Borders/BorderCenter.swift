import AppKit
import IWMCore

/// Owns one border panel per bordered window and applies the plan's colours to them. Frames come
/// from the window's real bounds, never from write targets: a window that keeps a minimum size ends
/// elsewhere.
@MainActor final class BorderCenter {
    private struct Border {
        let panel: BorderPanel
        var colour: Colour
    }

    private let skyLight: SkyLight?
    /// Ring thickness of every panel; a change rebuilds them.
    private var width: CGFloat
    /// The Registry's AX frame, for when SkyLight cannot read the bounds.
    private let fallbackFrame: (WindowID) -> CGRect?
    private var borders: [WindowID: Border] = [:]
    private var isReorderScheduled = false
    private var unplaceable: Set<WindowID> = []
    /// The window macOS has focused. No border is left over it: a window with a child of its own above
    /// it (VS Code's Open panel, drawn by a separate service) takes our panel above the whole group.
    var focused: WindowID? {
        didSet { if focused != oldValue { keepBelowFocused() } }
    }

    private static let fallbackRadius: CGFloat = 10

    init(skyLight: SkyLight?, width: CGFloat, fallbackFrame: @escaping (WindowID) -> CGRect?) {
        self.skyLight = skyLight
        self.width = width
        self.fallbackFrame = fallbackFrame
    }

    /// True while the window has a panel.
    func shows(_ wid: WindowID) -> Bool {
        borders[wid] != nil
    }

    /// Makes the panels match the plan: new windows get a panel, changed colours are recoloured, and
    /// windows no longer in the map lose theirs. A changed `width` removes every panel first: they are
    /// created again at the windows' real frames.
    /// The panels of `allSpaces` windows (assigned to All Desktops) join every Space.
    func apply(_ colours: [WindowID: Colour], width: CGFloat, allSpaces: Set<WindowID> = []) {
        if width != self.width {
            removeAll()
            self.width = width
        }
        for wid in borders.keys.sorted() where colours[wid] == nil { remove(wid) }
        unplaceable.formIntersection(colours.keys)
        for (wid, colour) in colours.sorted(by: { $0.key < $1.key }) {
            guard var border = borders[wid] else { create(wid, colour, joinsAllSpaces: allSpaces.contains(wid)); continue }
            border.panel.setJoinsAllSpaces(allSpaces.contains(wid))
            guard border.colour != colour else { continue }
            border.panel.setColour(colour)
            border.colour = colour
            borders[wid] = border
        }
    }

    /// Moves the window's panel to the window's real frame.
    func place(_ wid: WindowID) {
        guard let border = borders[wid], let frame = frame(of: wid) else { return }
        border.panel.place(around: frame)
    }

    /// A window's order changed (SkyLight 808). Ordering our own panels raises 808 too, so those
    /// are ignored; the rest coalesce into one `reorderAll` per main-queue turn.
    func windowReordered(_ wid: WindowID) {
        guard !borders.isEmpty, !isOwnPanel(wid), !isReorderScheduled else { return }
        isReorderScheduled = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.isReorderScheduled = false
                self.reorderAll()
            }
        }
    }

    /// Puts every visible panel directly above its window again.
    func reorderAll() {
        for (wid, border) in borders where border.panel.isVisible { border.panel.orderAbove(wid) }
        keepBelowFocused()
    }

    /// Every other window's border that overlaps the focused window goes just below it.
    private func keepBelowFocused() {
        guard let focused, let target = frame(of: focused) else { return }
        for (wid, border) in borders where wid != focused && border.panel.isVisible {
            guard let frame = frame(of: wid), frame.insetBy(dx: -width, dy: -width).intersects(target)
            else { continue }
            border.panel.order(.below, relativeTo: Int(focused.raw))
        }
    }

    func removeAll() {
        for wid in borders.keys { remove(wid) }
        unplaceable.removeAll()
    }

    private func create(_ wid: WindowID, _ colour: Colour, joinsAllSpaces: Bool) {
        guard let frame = frame(of: wid) else {
            if unplaceable.insert(wid).inserted { log("border \(wid.raw): no bounds, not drawn") }
            return
        }
        let radius = skyLight?.cornerRadius(of: wid.raw) ?? Self.fallbackRadius
        let panel = BorderPanel(radius: radius, colour: colour, width: width)
        panel.setJoinsAllSpaces(joinsAllSpaces)
        panel.place(around: frame)
        panel.orderAbove(wid)
        keepBelowFocused()
        borders[wid] = Border(panel: panel, colour: colour)
    }

    private func remove(_ wid: WindowID) {
        borders.removeValue(forKey: wid)?.panel.orderOut(nil)
    }

    private func frame(of wid: WindowID) -> CGRect? {
        skyLight?.bounds(of: wid.raw) ?? fallbackFrame(wid)
    }

    private func isOwnPanel(_ wid: WindowID) -> Bool {
        borders.values.contains { UInt32($0.panel.windowNumber) == wid.raw }
    }
}
