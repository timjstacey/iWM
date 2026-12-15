import CoreGraphics

/// Desktop numbers as macOS's "Switch to Desktop N" counts them.
public enum Desktops {
    /// The Space of Desktop `number` (1-based): Spaces of every display in the given order, display
    /// after display, skipping full-screen Spaces.
    public static func space(number: Int, in displays: [DisplaySpaces]) -> SpaceKey? {
        let desktops = displays.flatMap { display in
            display.spaces.filter { !display.fullScreen.contains($0) }.map { SpaceKey(display: display.display, space: $0) }
        }
        guard number >= 1, number <= desktops.count else { return nil }
        return desktops[number - 1]
    }

    /// Where the title-bar carry grabs a window: 5 pt below the centre of its close button.
    public static func grabPoint(closeButton: CGRect) -> CGPoint {
        CGPoint(x: closeButton.midX, y: closeButton.maxY + 5)
    }
}
