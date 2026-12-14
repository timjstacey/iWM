import Testing
import IWMCore

private func modeOn(for window: WindowID) -> ResizeMode {
    var mode = ResizeMode()
    mode.toggle(focused: window)
    return mode
}

@Suite struct ResizeModeTests {
    @Test func startsOff() {
        let mode = ResizeMode()
        #expect(!mode.isOn)
        #expect(mode.window == nil)
    }

    @Test func toggleWhenOffTurnsOnForTheFocusedWindow() {
        var mode = ResizeMode()
        let changed = mode.toggle(focused: 4)
        #expect(changed)
        #expect(mode.isOn)
        #expect(mode.window == 4)
    }

    @Test func toggleWhenOffWithNoFocusedWindowStaysOff() {
        var mode = ResizeMode()
        let changed = mode.toggle(focused: nil)
        #expect(!changed)
        #expect(!mode.isOn)
    }

    @Test(arguments: [4 as WindowID?, 9, nil])
    func toggleWhenOnTurnsOffWhateverIsFocused(focused: WindowID?) {
        var mode = modeOn(for: 4)
        let changed = mode.toggle(focused: focused)
        #expect(changed)
        #expect(!mode.isOn)
        #expect(mode.window == nil)
    }

    @Test func exitTurnsOff() {
        var mode = modeOn(for: 4)
        let changed = mode.exit()
        #expect(changed)
        #expect(!mode.isOn)
    }

    @Test func exitWhenOffChangesNothing() {
        var mode = ResizeMode()
        let changed = mode.exit()
        #expect(!changed)
        #expect(mode == ResizeMode())
    }

    @Test(arguments: [9 as WindowID?, nil])
    func focusChangingToAnotherWindowOrNoneTurnsOff(target: WindowID?) {
        var mode = modeOn(for: 4)
        let changed = mode.focusChanged(to: target)
        #expect(changed)
        #expect(!mode.isOn)
    }

    @Test func focusChangingToTheSameWindowChangesNothing() {
        var mode = modeOn(for: 4)
        let changed = mode.focusChanged(to: 4)
        #expect(!changed)
        #expect(mode.window == 4)
    }

    @Test func focusChangingWhenOffChangesNothing() {
        var mode = ResizeMode()
        let changed = mode.focusChanged(to: 4)
        #expect(!changed)
        #expect(!mode.isOn)
    }

    @Test func theModesWindowLeavingTurnsOff() {
        var mode = modeOn(for: 4)
        let changed = mode.windowLeft(4)
        #expect(changed)
        #expect(!mode.isOn)
    }

    @Test func anotherWindowLeavingChangesNothing() {
        var mode = modeOn(for: 4)
        let changed = mode.windowLeft(9)
        #expect(!changed)
        #expect(mode.window == 4)
    }

    @Test func aWindowLeavingWhenOffChangesNothing() {
        var mode = ResizeMode()
        let changed = mode.windowLeft(4)
        #expect(!changed)
        #expect(!mode.isOn)
    }

    @Test func escapeIsBoundOnlyWhileTheModeIsOn() {
        let escape = KeyChord(KeyCode.escape, [])
        let on = modeOn(for: 4), off = ResizeMode()
        #expect(Config.default.activeBindings(resizeMode: on.isOn)[escape] == .exitResizeMode)
        #expect(Config.default.activeBindings(resizeMode: off.isOn)[escape] == nil)
    }
}
