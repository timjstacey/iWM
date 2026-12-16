import CoreGraphics

/// One observation from AX, SkyLight, NSWorkspace or the display system, as the Registry and Settle see it.
public enum WindowEvent: Equatable, Sendable {
    // Windows
    case appeared(WindowID, pid: Int32, space: UInt64?)     // AX created (Space read back); startup enumeration
    case joinedSpace(WindowID, pid: Int32?, space: UInt64)  // SkyLight 1325; pid looked up when the wid is new
    case leftSpace(WindowID, space: UInt64)                 // SkyLight 1326
    case gone(WindowID)                                     // AX destroyed (matched by element) or SkyLight 804
    case described(WindowID, WindowFacts)                   // AX attribute read
    case moved(WindowID, frame: CGRect?)                    // AX moved, SkyLight 806
    case resized(WindowID, frame: CGRect?)                  // AX resized, SkyLight 807
    case focused(WindowID)                                  // AX focused / main
    case titleChanged(WindowID, String)                     // AX title, debounced by the Tracker
    case minimised(WindowID)                                // AX minimized
    case restored(WindowID)                                 // AX deminimized
    case orderedOut(WindowID)                               // SkyLight 816
    case orderedIn(WindowID)                                // SkyLight 815
    case resizeRefused(WindowID)                            // FrameWriter: the first layout write missed
    case floatToggled(WindowID)                             // the user's float toggle
    // Apps
    case appLaunched(pid: Int32, bundleID: String?, name: String?)
    case appTerminated(pid: Int32)
    case appActivated(pid: Int32)
    case appHidden(pid: Int32)
    case appShown(pid: Int32)
    case floatingAppsChanged(Set<String>)                   // the config's floating-apps list changed
    // Spaces and displays
    case spacesRead([DisplaySpaces])                        // SLSCopyManagedDisplaySpaces
    case activeSpaceChanged(display: String, space: UInt64) // SkyLight 1329 with flag 1
    case transitionBegan(UInt32)                            // SkyLight 1327, id u32 @0
    case transitionEnded(UInt32)                            // SkyLight 1328
    case displayReconfigurationBegan                        // SkyLight 1512, 100, 101; CGDisplay callback with the begin flag
    case displayReconfigurationEnded                        // didChangeScreenParameters; CGDisplay callback without it
}

/// One display's Spaces as SLSCopyManagedDisplaySpaces reports them.
public struct DisplaySpaces: Equatable, Sendable {
    /// Display UUID.
    public var display: String
    public var current: UInt64
    /// Mission Control order.
    public var spaces: [UInt64]
    /// Spaces of type 4.
    public var fullScreen: Set<UInt64>

    public init(display: String, current: UInt64, spaces: [UInt64], fullScreen: Set<UInt64> = []) {
        self.display = display
        self.current = current
        self.spaces = spaces
        self.fullScreen = fullScreen
    }
}

/// What one AX read (plus the CGWindowList layer) says about a window.
public struct WindowFacts: Equatable, Sendable {
    /// "AXWindow"
    public var role: String?
    /// "AXStandardWindow", "AXFloatingWindow", "AXDialog", …
    public var subrole: String?
    public var hasZoomButton: Bool
    public var layer: Int
    public var isFullScreen: Bool
    public var isMinimised: Bool
    public var title: String?
    public var frame: CGRect?
    /// SkyLight puts the window on more than one Space (assigned to All Desktops).
    public var isOnAllSpaces: Bool

    /// The defaults describe a standard, manageable window.
    public init(
        role: String? = "AXWindow", subrole: String? = "AXStandardWindow", hasZoomButton: Bool = true,
        layer: Int = 0, isFullScreen: Bool = false, isMinimised: Bool = false, title: String? = nil,
        frame: CGRect? = nil, isOnAllSpaces: Bool = false
    ) {
        self.role = role
        self.subrole = subrole
        self.hasZoomButton = hasZoomButton
        self.layer = layer
        self.isFullScreen = isFullScreen
        self.isMinimised = isMinimised
        self.title = title
        self.frame = frame
        self.isOnAllSpaces = isOnAllSpaces
    }
}
