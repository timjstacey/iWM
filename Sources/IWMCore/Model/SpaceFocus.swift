/// Who gets focus after a Space switch.
public enum SpaceFocus {
    /// The arriving Space's tile window, unless the tile has none or macOS already focused a window on
    /// that Space (or on All Desktops). A focused window on an unknown Space does not count.
    public static func target(
        tileFocused: WindowID?, macFocused: WindowID?, macFocusedSpace: UInt64?, macFocusedOnAllSpaces: Bool,
        activeSpace: UInt64
    ) -> WindowID? {
        guard let tileFocused else { return nil }
        guard macFocused != nil else { return tileFocused }
        if macFocusedOnAllSpaces || macFocusedSpace == activeSpace { return nil }
        return tileFocused
    }
}
