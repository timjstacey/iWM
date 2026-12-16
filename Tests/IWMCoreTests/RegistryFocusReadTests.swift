import Testing
import IWMCore

/// App A (pid 100) with focused window 10, activated.
private func registryWithAFocused() -> Registry {
    var r = registry()
    addWindow(&r, 10, pid: 100)
    applyAll(&r, [.appActivated(pid: 100), .focused(10)])
    return r
}

/// Registry from `registryWithAFocused` after app B (pid 200) launched and activated, with window 20 described.
private func registryWithBLaunched() -> Registry {
    var r = registryWithAFocused()
    applyAll(&r, [.appLaunched(pid: 200, bundleID: nil, name: nil), .appActivated(pid: 200)])
    addWindow(&r, 20, pid: 200)
    return r
}

@Suite struct RegistryFocusReadTests {
    @Test func newFrontAppWindowWhileFocusIsAnotherAppsNeedsARead() {
        #expect(registryWithBLaunched().needsFocusRead(20))
    }

    @Test func noReadNeededOnceTheWindowIsFocused() {
        var r = registryWithBLaunched()
        _ = r.apply(.focused(20))
        #expect(!r.needsFocusRead(20))
    }

    @Test func otherAppsWindowAppearingWhileBIsFrontNeedsNoRead() {
        var r = registryWithBLaunched()
        _ = r.apply(.focused(20))
        addWindow(&r, 11, pid: 100)
        #expect(!r.needsFocusRead(11))
    }

    @Test func frontAppWindowWithNothingFocusedNeedsARead() {
        var r = registry()
        addWindow(&r, 10, pid: 100)
        _ = r.apply(.appActivated(pid: 100))
        #expect(r.focused == nil)
        #expect(r.needsFocusRead(10))
    }

    @Test func unknownWindowNeedsNoRead() {
        #expect(!registryWithBLaunched().needsFocusRead(999))
    }

    @Test func noFrontAppNeedsNoRead() {
        var r = registry()
        addWindow(&r, 10, pid: 100)
        #expect(r.frontApp == nil)
        #expect(!r.needsFocusRead(10))
    }

    @Test func secondWindowOfTheAppAlreadyFocusedNeedsNoRead() {
        var r = registryWithAFocused()
        addWindow(&r, 11, pid: 100)
        #expect(!r.needsFocusRead(11))
    }

    @Test func theFocusedWindowItselfNeedsNoRead() {
        #expect(!registryWithAFocused().needsFocusRead(10))
    }
}
