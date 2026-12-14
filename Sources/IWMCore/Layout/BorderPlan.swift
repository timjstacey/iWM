/// Which windows get a border and in which colour.
public enum BorderPlan {
    /// A colour for every bordered window that is not hidden. The active window (the one macOS has
    /// focused, if bordered) gets the resize colour in resize mode, else the active colour; the
    /// rest get the inactive colour.
    public static func colours(
        bordered: Set<WindowID>, active: WindowID?, resizeMode: Bool, hidden: Set<WindowID>, theme: BorderTheme
    ) -> [WindowID: Colour] {
        var colours: [WindowID: Colour] = [:]
        for window in bordered.subtracting(hidden) {
            colours[window] = window == active ? (resizeMode ? theme.resize : theme.active) : theme.inactive
        }
        return colours
    }
}
