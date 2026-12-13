import AppKit

/// Non-activating, click-through panel that shows text without taking focus.
@MainActor final class HudPanel: NSPanel {
    private let label = NSTextField(wrappingLabelWithString: "")
    private let topFraction: CGFloat
    private let widthRange: ClosedRange<CGFloat>
    private let padding: CGFloat = 22
    private let baseFontSize: CGFloat
    private let monospaced: Bool

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(
        fontSize: CGFloat, topFraction: CGFloat, widthRange: ClosedRange<CGFloat>, alignment: NSTextAlignment,
        monospaced: Bool = false
    ) {
        self.topFraction = topFraction
        self.widthRange = widthRange
        self.baseFontSize = fontSize
        self.monospaced = monospaced
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .statusBar
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.state = .active
        background.blendingMode = .behindWindow
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true
        contentView = background

        label.font = font(size: fontSize)
        label.textColor = .white
        label.alignment = alignment
        label.drawsBackground = false
        background.addSubview(label)
    }

    private func font(size: CGFloat) -> NSFont {
        monospaced ? .monospacedSystemFont(ofSize: size, weight: .regular) : .systemFont(ofSize: size, weight: .semibold)
    }

    /// Like `show`, but shrinks the font (to 9 pt) and then cuts lines so the panel fits the HUD screen.
    func showFitted(_ text: String) {
        let limit = maxPanelHeight() - 2 * padding
        var size = baseFontSize
        while size > 9, textHeight(text, size: size) > limit { size -= 1 }
        label.font = font(size: size)
        show(truncated(text, toHeight: limit, size: size))
    }

    private func maxPanelHeight() -> CGFloat {
        guard let area = Self.hudScreen()?.visibleFrame else { return 600 }
        return area.height * (1 - topFraction) - 40
    }

    private func textHeight(_ text: String, size: CGFloat) -> CGFloat {
        label.font = font(size: size)
        label.stringValue = text
        let bounds = NSRect(x: 0, y: 0, width: widthRange.upperBound - 2 * padding, height: .greatestFiniteMagnitude)
        return ceil(label.cell?.cellSize(forBounds: bounds).height ?? 0)
    }

    private func truncated(_ text: String, toHeight limit: CGFloat, size: CGFloat) -> String {
        guard textHeight(text, size: size) > limit else { return text }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let lineHeight = max(textHeight("X", size: size), 1)
        let keep = max(1, Int(limit / lineHeight) - 1)
        guard keep < lines.count else { return text }
        let cut = "… \(lines.count - keep) more lines (full dump in the log)"
        return (lines.prefix(keep).map(String.init) + [cut]).joined(separator: "\n")
    }

    /// Sets the text, sizes the panel to fit and puts it on the HUD screen.
    func show(_ text: String) {
        label.stringValue = text
        let maxText = widthRange.upperBound - 2 * padding
        label.preferredMaxLayoutWidth = maxText
        let fit = label.cell?.cellSize(
            forBounds: NSRect(x: 0, y: 0, width: maxText, height: .greatestFiniteMagnitude)) ?? .zero
        let textWidth = max(ceil(fit.width), widthRange.lowerBound - 2 * padding)
        let textHeight = ceil(fit.height)
        let size = NSSize(width: textWidth + 2 * padding, height: textHeight + 2 * padding)
        label.frame = NSRect(x: padding, y: padding, width: textWidth, height: textHeight)
        setFrame(frame(for: size), display: true)
        orderFrontRegardless()
    }

    private func frame(for size: NSSize) -> NSRect {
        guard let area = Self.hudScreen()?.visibleFrame else { return NSRect(origin: .zero, size: size) }
        return NSRect(
            x: area.midX - size.width / 2, y: area.maxY - topFraction * area.height - size.height,
            width: size.width, height: size.height)
    }

    /// The built-in display, else the menu-bar display. Not `NSScreen.main`: that follows the key
    /// window, so with the lid closed the HUD would jump between displays.
    private static func hudScreen() -> NSScreen? {
        let builtIn = NSScreen.screens.first { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }
        return builtIn ?? NSScreen.screens.first
    }
}

/// A short-lived flash panel for hotkey presses and a persistent panel for check steps.
@MainActor final class Hud {
    private let flashPanel = HudPanel(fontSize: 28, topFraction: 0.18, widthRange: 0...800, alignment: .center)
    private let stepPanel = HudPanel(fontSize: 22, topFraction: 0.45, widthRange: 900...1000, alignment: .left)
    private let dumpPanel = HudPanel(
        fontSize: 13, topFraction: 0.03, widthRange: 600...1300, alignment: .left, monospaced: true)
    private var hideTask: Task<Void, Never>?

    func flash(_ text: String, seconds: Double = 1.5) {
        hideTask?.cancel()
        flashPanel.show(text)
        hideTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            flashPanel.orderOut(nil)
        }
    }

    func showStep(_ text: String) { stepPanel.show(text) }

    func hideStep() { stepPanel.orderOut(nil) }

    /// The state dump stays on screen until the next dump or `hideDump`.
    func showDump(_ text: String) { dumpPanel.showFitted(text) }

    func hideDump() { dumpPanel.orderOut(nil) }
}
