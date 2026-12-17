import Testing
import IWMCore

private func loaded(_ text: String) -> Config? {
    guard case .success(let config) = Config.load(text: text) else { return nil }
    return config
}

@Suite struct ConfigCycleTests {
    @Test func theNewActionsAreInTheMainTableUnderMehNAndP() {
        let bindings = Config.default.bindings
        #expect(bindings.contains(Binding(KeyChord(0x2D, .meh), .focusNext)))
        #expect(bindings.contains(Binding(KeyChord(0x23, .meh), .focusPrevious)))
    }

    @Test func theNewActionsAreNotInTheResizeTable() {
        let actions = Config.default.resizeBindings.map(\.action)
        #expect(!actions.contains(.focusNext))
        #expect(!actions.contains(.focusPrevious))
    }

    @Test(arguments: [false, true])
    func theNewActionsAreActiveInBothModes(resizeMode: Bool) {
        let active = Config.default.activeBindings(resizeMode: resizeMode)
        #expect(active[KeyChord(0x2D, .meh)] == .focusNext)
        #expect(active[KeyChord(0x23, .meh)] == .focusPrevious)
    }

    @Test func aBindingsTableCanBindTheNewActions() {
        let config = loaded("[bindings]\n\"hyper+n\" = \"focus-next\"\n\"hyper+p\" = \"focus-previous\"\n")
        #expect(config?.bindings == [
            Binding(KeyChord(0x2D, .hyper), .focusNext), Binding(KeyChord(0x23, .hyper), .focusPrevious),
        ])
    }
}
