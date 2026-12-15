import CoreGraphics
import Foundation
import IWMCore

/// Sends a window to another Desktop with the user's own trick, in public CGEvents: hold the title
/// bar, press mod1+N (the user's macOS "Switch to Desktop N" shortcut), let go. No drag events are needed. The window is grabbed with no modifier flags
/// (the user's Hyper may still be held, and a Cmd-drag would move the window without carrying it).
enum SpaceSend {
    /// The topmost on-screen window whose bounds contain `point`, front to back, skipping fully
    /// transparent windows and iWM's own (border panels, the HUD).
    static func topWindow(at point: CGPoint) -> (wid: UInt32, owner: String)? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        let ownPid = ProcessInfo.processInfo.processIdentifier
        for entry in (list as? [[String: Any]]) ?? [] {
            guard (entry[kCGWindowAlpha as String] as? Double) != 0, (entry[kCGWindowOwnerPID as String] as? Int32) != ownPid,
                let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                let rect = CGRect(dictionaryRepresentation: bounds), rect.contains(point),
                let wid = entry[kCGWindowNumber as String] as? UInt32
            else { continue }
            return (wid, entry[kCGWindowOwnerName as String] as? String ?? "?")
        }
        return nil
    }

    private static let pause = Duration.milliseconds(100)
    private static let carryWait = Duration.milliseconds(300)
    private static let carryPoll = Duration.milliseconds(10)
    private static let settle = Duration.milliseconds(600)

    /// Runs the whole gesture and returns whether the window was carried
    /// (`isCarried` turned true within 300 ms of the key). The cursor ends where it started.
    static func send(_ number: Int, modifiers: Modifiers, grabPoint: CGPoint, isCarried: @MainActor @Sendable () -> Bool) async -> Bool {
        let saved = CGEvent(source: nil)?.location
        CGWarpMouseCursorPosition(grabPoint)
        try? await Task.sleep(for: pause)
        post(mouse: .leftMouseDown, at: grabPoint)
        try? await Task.sleep(for: pause)
        postKey(KeyCode.digits[number - 1], flags: flags(modifiers))
        let carried = await waitForCarry(isCarried)
        try? await Task.sleep(for: settle)
        post(mouse: .leftMouseUp, at: grabPoint)
        if let saved { CGWarpMouseCursorPosition(saved) }
        return carried
    }

    private static func waitForCarry(_ isCarried: @MainActor @Sendable () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + carryWait
        while ContinuousClock.now < deadline {
            if await isCarried() { return true }
            try? await Task.sleep(for: carryPoll)
        }
        return await isCarried()
    }

    private static func post(mouse type: CGEventType, at point: CGPoint) {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
        event?.flags = []
        event?.post(tap: .cghidEventTap)
    }

    private static func flags(_ modifiers: Modifiers) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        return flags
    }

    private static func postKey(_ code: UInt16, flags: CGEventFlags) {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: isDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }
}
