import Foundation
import Testing
import IWMCore

private let ctrlOpt: Modifiers = [.control, .option]
private let ctrlCmd: Modifiers = [.control, .command]

private struct LoadFailure: Error {}

private func good(_ text: String) throws -> Config {
    switch Config.load(text: text) {
    case .success(let config): return config
    case .failure(let failure): throw failure.errors.first ?? LoadFailure()
    }
}

private func errors(_ text: String) -> [ConfigError] {
    guard case .failure(let failure) = Config.load(text: text) else { return [] }
    return failure.errors
}

/// The default config with chords of one modifier set swapped for another.
private func defaults(replacing old: Modifiers, with new: Modifiers) -> Config {
    func swap(_ bindings: [Binding]) -> [Binding] {
        bindings.map { $0.chord.modifiers == old ? Binding(KeyChord($0.chord.key, new), $0.action) : $0 }
    }
    var config = Config.default
    config.bindings = swap(config.bindings)
    config.resizeBindings = swap(config.resizeBindings)
    if config.mod1 == old { config.mod1 = new }
    if config.mod2 == old { config.mod2 = new }
    return config
}

/// Error lines for a text, empty when the only complaint is that mod1/mod2 are unknown keys.
private func modErrorLines(_ text: String) -> [Int] {
    errors(text).filter { error in
        guard case .unknownKey(let key) = error.kind else { return true }
        return key != "mod1" && key != "mod2"
    }.map(\.line)
}

private func chords(_ bindings: [Binding]) -> [KeyChord: Action] {
    Dictionary(uniqueKeysWithValues: bindings.map { ($0.chord, $0.action) })
}

@Suite struct ConfigModDefaultsTests {
    @Test func explicitDefaultsEqualTheDefaultConfig() throws {
        #expect(try good("mod1 = \"meh\"\nmod2 = \"hyper\"") == Config.default)
    }

    @Test func mod1AloneMovesTheMehDefaults() throws {
        #expect(try good("mod1 = \"ctrl+opt\"") == defaults(replacing: .meh, with: ctrlOpt))
    }

    @Test func mod1AloneLeavesFocusLeftOnCtrlOptH() throws {
        let config = try good("mod1 = \"ctrl+opt\"")
        #expect(chords(config.bindings)[KeyChord(KeyCode.h, ctrlOpt)] == .focus(.left))
    }

    @Test func mod1AloneMovesTheResizeTable() throws {
        let config = try good("mod1 = \"ctrl+opt\"")
        #expect(chords(config.resizeBindings)[KeyChord(KeyCode.h, ctrlOpt)] == .resize(.left))
    }

    @Test func mod1AloneKeepsMoveOnHyper() throws {
        let config = try good("mod1 = \"ctrl+opt\"")
        #expect(chords(config.bindings)[KeyChord(KeyCode.h, .hyper)] == .move(.left))
    }

    @Test func mod2AloneMovesTheHyperDefaults() throws {
        #expect(try good("mod2 = \"ctrl+cmd\"") == defaults(replacing: .hyper, with: ctrlCmd))
    }

    @Test func mod2AloneMovesSendToDesktop() throws {
        let config = try good("mod2 = \"ctrl+cmd\"")
        #expect(chords(config.bindings)[KeyChord(KeyCode.digits[2], ctrlCmd)] == .sendToDesktop(3))
    }

    @Test func mod2AloneKeepsFocusOnMeh() throws {
        let config = try good("mod2 = \"ctrl+cmd\"")
        #expect(chords(config.bindings)[KeyChord(KeyCode.h, .meh)] == .focus(.left))
    }

    @Test func theLoadedConfigCarriesTheMods() throws {
        let config = try good("mod1 = \"ctrl+opt\"\nmod2 = \"ctrl+cmd\"")
        #expect(config.mod1 == ctrlOpt)
        #expect(config.mod2 == ctrlCmd)
    }

    @Test func configsThatDifferOnlyInModsAreNotEqual() throws {
        let text = "[bindings]\n\"meh+h\" = \"focus-left\"\n[resize-bindings]\n\"escape\" = \"exit-resize-mode\""
        #expect(try good("mod1 = \"ctrl+opt\"\n" + text) != good(text))
    }

    @Test func gapStillReadsAlongsideTheModKeys() throws {
        let config = try good("mod1 = \"meh\"\nmod2 = \"hyper\"\ngap = 20")
        #expect(config.gap == 20)
    }
}

@Suite struct ConfigModNamesInChordsTests {
    @Test func mod1AndMod2NamesResolveInTheBindingsTable() throws {
        let config = try good("mod1 = \"ctrl+opt\"\nmod2 = \"ctrl+cmd\"\n[bindings]\n\"mod1+h\" = \"focus-left\"\n\"mod2+j\" = \"move-down\"")
        #expect(config.bindings == [
            Binding(KeyChord(KeyCode.h, ctrlOpt), .focus(.left)),
            Binding(KeyChord(KeyCode.j, ctrlCmd), .move(.down)),
        ])
    }

    @Test func modNamesResolveInTheResizeTable() throws {
        let config = try good("mod1 = \"ctrl+opt\"\n[resize-bindings]\n\"mod1+h\" = \"resize-left\"")
        #expect(config.resizeBindings == [Binding(KeyChord(KeyCode.h, ctrlOpt), .resize(.left))])
    }

    @Test func modNamesUseTheDefaultsWhenTheKeysAreAbsent() throws {
        let config = try good("[bindings]\n\"mod1+h\" = \"focus-left\"\n\"mod2+j\" = \"move-down\"")
        #expect(config.bindings == [
            Binding(KeyChord(KeyCode.h, .meh), .focus(.left)),
            Binding(KeyChord(KeyCode.j, .hyper), .move(.down)),
        ])
    }

    @Test func modNameCombinesWithOtherNamesByUnion() throws {
        let config = try good("mod1 = \"ctrl+opt\"\n[bindings]\n\"mod1+cmd+x\" = \"toggle-float\"")
        #expect(config.bindings == [Binding(KeyChord(0x07, [.control, .option, .command]), .toggleFloat)])
    }

    @Test func existingNamesStayValidWhenModsAreChanged() throws {
        let config = try good("mod1 = \"ctrl+opt\"\n[bindings]\n\"meh+h\" = \"focus-left\"")
        #expect(config.bindings == [Binding(KeyChord(KeyCode.h, .meh), .focus(.left))])
    }

    @Test func aShiftOnlyChordIsStillRejectedNextToModNames() {
        let text = "mod1 = \"ctrl+opt\"\n[bindings]\n\"mod1+h\" = \"focus-left\"\n\"shift+h\" = \"focus-left\""
        #expect(errors(text).map(\.line) == [4])
    }
}

@Suite struct ConfigModValidationTests {
    @Test(arguments: ["mod1", "mod2"])
    func aNonStringModIsWrongType(key: String) {
        #expect(errors("\(key) = 5") == [ConfigError(line: 1, kind: .wrongType(key: key, expected: .string))])
    }

    @Test(arguments: ["bogus", "", "meh+h", "ctrl+bogus", "mod1", "mod2", "ctrl+mod2"])
    func badMod1ValuesAreRejectedOnTheirLine(value: String) {
        #expect(modErrorLines("gap = 5\nmod1 = \"\(value)\"") == [2])
    }

    @Test(arguments: ["bogus", "", "meh+h", "mod1", "mod2"])
    func badMod2ValuesAreRejectedOnTheirLine(value: String) {
        #expect(modErrorLines("mod2 = \"\(value)\"") == [1])
    }

    @Test(arguments: ["mod1", "mod2"])
    func aModWithoutCtrlOrCmdIsRejected(key: String) {
        #expect(modErrorLines("\(key) = \"opt+shift\"") == [1])
    }

    @Test(arguments: [("ctrl", "cmd"), ("cmd", "ctrl"), ("ctrl+opt+shift+cmd", "ctrl+opt"), ("CTRL+Opt", "Cmd+shift")])
    func modsWithCtrlOrCmdAreAccepted(mod1: String, mod2: String) throws {
        _ = try good("mod1 = \"\(mod1)\"\nmod2 = \"\(mod2)\"")
    }

    @Test func equalModSetsAreRejectedOnTheSecondKey() {
        #expect(modErrorLines("mod1 = \"ctrl+opt\"\nmod2 = \"opt+ctrl\"") == [2])
    }

    @Test func equalModSetsViaDifferentNamesAreRejected() {
        #expect(!modErrorLines("mod1 = \"meh\"\nmod2 = \"ctrl+opt+shift\"").isEmpty)
    }

    @Test func defaultMod2EqualToANewMod1IsRejected() {
        #expect(!modErrorLines("mod1 = \"hyper\"").isEmpty)
    }

    @Test func defaultMod1EqualToANewMod2IsRejected() {
        #expect(!modErrorLines("mod2 = \"meh\"").isEmpty)
    }

    @Test func aFileWithABadModIsRejectedAsAWhole() {
        #expect(!modErrorLines("mod1 = \"bogus\"\ngap = 20").isEmpty)
    }
}

@Suite struct ConfigModReservedTests {
    @Test func reservedDigitFollowsMod1() {
        let text = "mod1 = \"ctrl+opt\"\n[bindings]\n\"ctrl+opt+1\" = \"focus-left\""
        #expect(errors(text) == [ConfigError(line: 3, kind: .reservedChord(KeyChord(KeyCode.digits[0], ctrlOpt)))])
    }

    @Test func reservedArrowFollowsMod1ThroughTheModName() {
        let text = "mod1 = \"ctrl+opt\"\n[resize-bindings]\n\"mod1+left\" = \"resize-left\""
        #expect(errors(text) == [ConfigError(line: 3, kind: .reservedChord(KeyChord(KeyCode.leftArrow, ctrlOpt)))])
    }

    @Test func mehDigitIsNoLongerReservedWhenMod1Differs() throws {
        let config = try good("mod1 = \"ctrl+opt\"\n[bindings]\n\"meh+1\" = \"focus-left\"")
        #expect(config.bindings == [Binding(KeyChord(KeyCode.digits[0], .meh), .focus(.left))])
    }

    @Test func mod1DigitIsReservedUnderTheDefaultMod1() {
        let text = "[bindings]\n\"mod1+1\" = \"focus-left\""
        #expect(errors(text) == [ConfigError(line: 2, kind: .reservedChord(KeyChord(KeyCode.digits[0], .meh)))])
    }

    @Test func mod2DigitIsNotReserved() throws {
        _ = try good("[bindings]\n\"mod2+1\" = \"send-to-desktop-1\"")
    }
}
