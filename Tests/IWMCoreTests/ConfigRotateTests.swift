import Testing
import IWMCore

private let n: UInt16 = 0x2D
private let p: UInt16 = 0x23

private func loaded(_ text: String) -> Config? {
    guard case .success(let config) = Config.load(text: text) else { return nil }
    return config
}

@Suite struct ConfigRotateTests {
    @Test func theDefaultsBindHyperNAndPToMoveNextAndPrevious() {
        let bindings = Config.default.bindings
        #expect(bindings.contains(Binding(KeyChord(n, .hyper), .moveNext)))
        #expect(bindings.contains(Binding(KeyChord(p, .hyper), .movePrevious)))
    }

    @Test func theBindingsSitDirectlyAfterFocusNextAndPreviousAndBeforeSendToDesktop() throws {
        let bindings = Config.default.bindings
        let at = try #require(bindings.firstIndex { $0.action == .focusPrevious })
        #expect(bindings[at - 1].action == .focusNext)
        #expect(bindings[at + 1].action == .moveNext)
        #expect(bindings[at + 2].action == .movePrevious)
        #expect(bindings[at + 3].action == .sendToDesktop(1))
    }

    @Test func theyAreNotInTheResizeTable() {
        let actions = Config.default.resizeBindings.map(\.action)
        #expect(!actions.contains(.moveNext))
        #expect(!actions.contains(.movePrevious))
    }

    @Test(arguments: [false, true])
    func theyAreActiveInBothModes(resizeMode: Bool) {
        let active = Config.default.activeBindings(resizeMode: resizeMode)
        #expect(active[KeyChord(n, .hyper)] == .moveNext)
        #expect(active[KeyChord(p, .hyper)] == .movePrevious)
    }

    @Test func theyFollowACustomMod2() {
        let ctrlCmd: Modifiers = [.control, .command]
        let config = loaded("mod2 = \"ctrl+cmd\"")
        #expect(config?.bindings.contains(Binding(KeyChord(n, ctrlCmd), .moveNext)) == true)
        #expect(config?.bindings.contains(Binding(KeyChord(p, ctrlCmd), .movePrevious)) == true)
    }

    @Test func aBindingsTableCanBindThem() {
        let config = loaded("[bindings]\n\"meh+n\" = \"move-next\"\n\"meh+p\" = \"move-previous\"\n")
        #expect(config?.bindings == [
            Binding(KeyChord(n, .meh), .moveNext), Binding(KeyChord(p, .meh), .movePrevious),
        ])
    }
}
