import AppKit
import IWMCore

/// One window's border: a click-through panel with a ring just outside the window's frame.
/// Technique and numbers from research/15-borders.
@MainActor final class BorderPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    private let ring = CALayer()
    private let radius: CGFloat
    private let width: CGFloat

    init(radius: CGFloat, colour: Colour, width: CGFloat) {
        self.radius = radius
        self.width = width
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .normal
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        collectionBehavior = [.ignoresCycle, .transient]
        let view = NSView()
        view.wantsLayer = true
        contentView = view
        ring.borderWidth = width
        ring.borderColor = Self.cgColour(colour)
        view.layer?.addSublayer(ring)
    }

    /// The ring just outside `frame` (top-left global coordinates), where it sits on the window's shadow.
    func place(around frame: CGRect) {
        let target = Self.cocoa(frame).insetBy(dx: -width, dy: -width)
        if target != self.frame { setFrame(target, display: false) }
        withoutAnimation {
            ring.frame = CGRect(origin: .zero, size: target.size)
            ring.cornerRadius = radius + width
        }
    }

    func setColour(_ colour: Colour) {
        withoutAnimation { ring.borderColor = Self.cgColour(colour) }
    }

    /// A panel of a window on All Desktops is on every Space, so it follows Space switches.
    func setJoinsAllSpaces(_ joins: Bool) {
        let behaviour: NSWindow.CollectionBehavior = joins ? [.ignoresCycle, .transient, .canJoinAllSpaces] : [.ignoresCycle, .transient]
        if collectionBehavior != behaviour { collectionBehavior = behaviour }
    }

    /// Directly above the window, so a raised window never covers its own border.
    func orderAbove(_ wid: WindowID) {
        order(.above, relativeTo: Int(wid.raw))
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    private static func cgColour(_ colour: Colour) -> CGColor {
        NSColor(
            srgbRed: CGFloat(colour.r) / 255, green: CGFloat(colour.g) / 255, blue: CGFloat(colour.b) / 255, alpha: 1
        ).cgColor
    }

    /// Top-left global coordinates to Cocoa's bottom-left ones, by the primary screen's height.
    private static func cocoa(_ rect: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }
}
