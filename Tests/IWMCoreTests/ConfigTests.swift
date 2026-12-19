import Testing
import IWMCore

private let meh = Modifiers.meh
private let hyper = Modifiers.hyper

private func chord(_ key: UInt16, _ modifiers: Modifiers = meh) -> KeyChord { KeyChord(key, modifiers) }

private let actionNames: [(Action, String)] = [
    (.focus(.left), "focus-left"), (.focus(.down), "focus-down"),
    (.focus(.up), "focus-up"), (.focus(.right), "focus-right"),
    (.focusNext, "focus-next"), (.focusPrevious, "focus-previous"),
    (.moveNext, "move-next"), (.movePrevious, "move-previous"),
    (.move(.left), "move-left"), (.move(.down), "move-down"),
    (.move(.up), "move-up"), (.move(.right), "move-right"),
    (.resize(.left), "resize-left"), (.resize(.down), "resize-down"),
    (.resize(.up), "resize-up"), (.resize(.right), "resize-right"),
    (.toggleFullScreen, "toggle-fullscreen"), (.toggleFloat, "toggle-float"),
    (.toggleResizeMode, "toggle-resize-mode"), (.exitResizeMode, "exit-resize-mode"),
]

@Suite struct KeyCodeTests {
    @Test func letterAndArrowCodes() {
        #expect(KeyCode.h == 0x04)
        #expect(KeyCode.l == 0x25)
        #expect(KeyCode.f == 0x03)
        #expect(KeyCode.leftArrow == 123)
        #expect(KeyCode.rightArrow == 124)
    }

    @Test func theNewKeyCodes() {
        #expect(KeyCode.j == 0x26)
        #expect(KeyCode.k == 0x28)
        #expect(KeyCode.r == 0x0F)
        #expect(KeyCode.t == 0x11)
        #expect(KeyCode.escape == 0x35)
    }

    @Test func digitCodesAreKeysOneToNineInOrder() {
        #expect(KeyCode.digits == [18, 19, 20, 21, 23, 22, 26, 28, 25])
    }

    @Test func mehIsControlOptionShiftAndHyperAddsCommand() {
        #expect(Modifiers.meh == [.control, .option, .shift])
        #expect(Modifiers.hyper == Modifiers.meh.union(.command))
    }
}

@Suite struct ActionNameTests {
    @Test(arguments: actionNames)
    func anActionHasItsStableName(action: Action, name: String) {
        #expect(action.name == name)
    }

    @Test(arguments: actionNames)
    func aNameGivesBackItsAction(action: Action, name: String) {
        #expect(Action(name: name) == action)
    }

    @Test(arguments: ["", "focus", "focus-sideways", "Focus-Left", "toggle-maximize", "move_left"])
    func anUnknownNameGivesNil(name: String) {
        #expect(Action(name: name) == nil)
    }
}

@Suite struct KeyChordNameTests {
    @Test(arguments: [
        (KeyCode.h, Modifiers.meh, "meh+h"),
        (KeyCode.j, Modifiers.hyper, "hyper+j"),
        (KeyCode.escape, Modifiers([]), "escape"),
        (KeyCode.escape, Modifiers.meh, "meh+escape"),
        (UInt16(0x07), Modifiers([.control, .option]), "ctrl+opt+x"),
        (UInt16(0x07), Modifiers([.control, .option, .command]), "ctrl+opt+cmd+x"),
        (UInt16(0x07), Modifiers([.control, .option, .shift, .command]), "hyper+x"),
        (KeyCode.digits[0], Modifiers([.command]), "cmd+1"),
        (KeyCode.digits[8], Modifiers([.shift, .command]), "shift+cmd+9"),
        (KeyCode.leftArrow, Modifiers.meh, "meh+left"),
        (KeyCode.rightArrow, Modifiers.hyper, "hyper+right"),
        (KeyCode.h, Modifiers([.control]), "ctrl+h"),
    ])
    func aChordHasALowerCaseName(key: UInt16, modifiers: Modifiers, name: String) {
        #expect(KeyChord(key, modifiers).name == name)
    }

    @Test(arguments: [
        ("meh+h", KeyCode.h, Modifiers.meh),
        ("MEH+H", KeyCode.h, Modifiers.meh),
        ("Hyper+J", KeyCode.j, Modifiers.hyper),
        ("hyper+j", KeyCode.j, Modifiers.hyper),
        ("escape", KeyCode.escape, Modifiers([])),
        ("Escape", KeyCode.escape, Modifiers([])),
        ("ctrl+opt+shift+h", KeyCode.h, Modifiers.meh),
        ("Ctrl+Opt+Shift+Cmd+J", KeyCode.j, Modifiers.hyper),
        ("ctrl+opt+x", UInt16(0x07), Modifiers([.control, .option])),
        ("cmd+1", KeyCode.digits[0], Modifiers([.command])),
        ("meh+Left", KeyCode.leftArrow, Modifiers.meh),
        ("meh+right", KeyCode.rightArrow, Modifiers.meh),
    ])
    func aNameGivesBackItsChord(name: String, key: UInt16, modifiers: Modifiers) {
        #expect(KeyChord(name: name) == KeyChord(key, modifiers))
    }

    @Test(arguments: ["", "meh", "meh+", "meh+?", "bogus+h", "meh+hh", "+h", "meh+f13"])
    func anUnknownNameGivesNil(name: String) {
        #expect(KeyChord(name: name) == nil)
    }

    @Test(arguments: Array("abcdefghijklmnopqrstuvwxyz123456789"))
    func everyLetterAndDigitKeyRoundTrips(character: Character) {
        let parsed = KeyChord(name: "meh+\(character)")
        #expect(parsed?.name == "meh+\(character)")
    }

    @Test(arguments: ["left", "right", "escape"])
    func theNamedKeysRoundTrip(key: String) {
        #expect(KeyChord(name: "hyper+\(key)")?.name == "hyper+\(key)")
    }
}

@Suite struct ColourTests {
    @Test(arguments: [
        (UInt8(0xfa), UInt8(0xb3), UInt8(0x87), "#fab387"),
        (UInt8(0x18), UInt8(0x18), UInt8(0x25), "#181825"),
        (UInt8(0xf3), UInt8(0x8b), UInt8(0xa8), "#f38ba8"),
        (UInt8(0), UInt8(0), UInt8(0), "#000000"),
        (UInt8(255), UInt8(255), UInt8(255), "#ffffff"),
    ])
    func aColourHasALowerCaseHexForm(r: UInt8, g: UInt8, b: UInt8, hex: String) {
        #expect(Colour(r: r, g: g, b: b).hex == hex)
    }

    @Test func hexGivesBackTheBytes() {
        #expect(Colour(hex: "#fab387") == Colour(r: 0xfa, g: 0xb3, b: 0x87))
    }

    @Test func hexIsReadCaseInsensitively() {
        #expect(Colour(hex: "#FAB387") == Colour(r: 0xfa, g: 0xb3, b: 0x87))
    }

    @Test(arguments: ["", "#", "#fab38", "#fab3871", "#gggggg", "#12345z"])
    func badHexGivesNil(hex: String) {
        #expect(Colour(hex: hex) == nil)
    }
}

@Suite struct DefaultConfigTests {
    @Test func theMainTableIsFocusCycleMoveFullScreenLayoutFloatAndResizeMode() {
        var expected: Set<Binding> = [
            Binding(chord(KeyCode.h), .focus(.left)), Binding(chord(KeyCode.j), .focus(.down)),
            Binding(chord(KeyCode.k), .focus(.up)), Binding(chord(KeyCode.l), .focus(.right)),
            Binding(chord(KeyCode.h, hyper), .move(.left)), Binding(chord(KeyCode.j, hyper), .move(.down)),
            Binding(chord(KeyCode.k, hyper), .move(.up)), Binding(chord(KeyCode.l, hyper), .move(.right)),
            Binding(chord(KeyCode.f), .toggleFullScreen), Binding(chord(KeyCode.t), .toggleFloat),
            Binding(chord(KeyCode.r), .toggleResizeMode), Binding(chord(KeyCode.d), .toggleLayout),
            Binding(chord(0x2D), .focusNext), Binding(chord(0x23), .focusPrevious),
            Binding(chord(0x2D, hyper), .moveNext), Binding(chord(0x23, hyper), .movePrevious),
        ]
        for (index, digit) in KeyCode.digits.enumerated() {
            expected.insert(Binding(chord(digit, hyper), .sendToDesktop(index + 1)))
        }
        #expect(Set(Config.default.bindings) == expected)
        #expect(Config.default.bindings.count == 25)
    }

    @Test func theResizeTableIsResizeKeysModeToggleAndEscape() {
        let expected: Set<Binding> = [
            Binding(chord(KeyCode.h), .resize(.left)), Binding(chord(KeyCode.j), .resize(.down)),
            Binding(chord(KeyCode.k), .resize(.up)), Binding(chord(KeyCode.l), .resize(.right)),
            Binding(chord(KeyCode.r), .toggleResizeMode),
            Binding(chord(KeyCode.escape, []), .exitResizeMode),
        ]
        #expect(Set(Config.default.resizeBindings) == expected)
        #expect(Config.default.resizeBindings.count == 6)
    }

    @Test func theBorderThemeIsPeachSurfaceAndRed() {
        let borders = Config.default.borders
        #expect(borders.active.hex == "#fab387")
        #expect(borders.inactive.hex == "#181825")
        #expect(borders.resize.hex == "#f38ba8")
    }

    @Test func theDefaultsHaveNoProblems() {
        #expect(Config.default.problems.isEmpty)
    }

    @Test func reservedIsMehDigitsAndMehLeftRightArrows() {
        let expected = Set(KeyCode.digits.map { chord($0) }).union([chord(KeyCode.leftArrow), chord(KeyCode.rightArrow)])
        #expect(Bindings.reserved == expected)
        #expect(Bindings.reserved.count == 11)
    }
}

@Suite struct ActiveBindingsTests {
    @Test func outsideResizeModeItIsTheMainTable() {
        let active = Config.default.activeBindings(resizeMode: false)
        #expect(active.count == 25)
        #expect(active[chord(KeyCode.h)] == .focus(.left))
        #expect(active[chord(KeyCode.escape, [])] == nil)
    }

    @Test(arguments: [
        (KeyCode.h, Action.resize(.left)), (KeyCode.j, .resize(.down)),
        (KeyCode.k, .resize(.up)), (KeyCode.l, .resize(.right)),
    ])
    func inResizeModeTheResizeTableOverridesTheMainOne(key: UInt16, action: Action) {
        #expect(Config.default.activeBindings(resizeMode: true)[chord(key)] == action)
    }

    @Test func inResizeModeEscapeExitsAndTheModeKeyStillToggles() {
        let active = Config.default.activeBindings(resizeMode: true)
        #expect(active[chord(KeyCode.escape, [])] == .exitResizeMode)
        #expect(active[chord(KeyCode.r)] == .toggleResizeMode)
    }

    @Test func inResizeModeMainChordsTheTableDoesNotMentionStayBound() {
        let active = Config.default.activeBindings(resizeMode: true)
        #expect(active[chord(KeyCode.h, hyper)] == .move(.left))
        #expect(active[chord(KeyCode.f)] == .toggleFullScreen)
        #expect(active[chord(KeyCode.t)] == .toggleFloat)
    }

    @Test func aCustomTableIsLaidOverTheMainOne() {
        var config = Config.default
        config.bindings = [Binding(chord(KeyCode.h), .focus(.left)), Binding(chord(KeyCode.f), .toggleFullScreen)]
        config.resizeBindings = [Binding(chord(KeyCode.h), .resize(.right))]
        let active = config.activeBindings(resizeMode: true)
        #expect(active == [chord(KeyCode.h): .resize(.right), chord(KeyCode.f): .toggleFullScreen])
    }
}

@Suite struct ConfigProblemTests {
    private func config(main: [Binding], resize: [Binding] = []) -> Config {
        var config = Config.default
        config.bindings = main
        config.resizeBindings = resize
        return config
    }

    @Test func emptyTablesHaveNoProblems() {
        #expect(config(main: []).problems.isEmpty)
    }

    @Test(arguments: [KeyCode.digits[0], KeyCode.rightArrow, KeyCode.leftArrow, KeyCode.digits[8]])
    func aReservedChordInTheMainTableIsReported(key: UInt16) {
        let problems = config(main: [Binding(chord(key), .focus(.left))]).problems
        #expect(problems == [.reserved(chord(key), .main)])
    }

    @Test func aReservedChordInTheResizeTableIsTaggedResize() {
        let problems = config(main: [], resize: [Binding(chord(KeyCode.digits[2]), .resize(.left))]).problems
        #expect(problems == [.reserved(chord(KeyCode.digits[2]), .resize)])
    }

    @Test func hyperDigitIsNotReserved() {
        #expect(config(main: [Binding(chord(KeyCode.digits[0], hyper), .move(.left))]).problems.isEmpty)
    }

    @Test func aSharedChordIsOneDuplicate() {
        let main = [Binding(chord(KeyCode.h), .focus(.left)), Binding(chord(KeyCode.h), .move(.left))]
        #expect(config(main: main).problems == [.duplicate(chord(KeyCode.h), .main)])
    }

    @Test func aChordBoundThreeTimesIsStillOneDuplicate() {
        let main = [Binding(chord(KeyCode.h), .focus(.left)), Binding(chord(KeyCode.h), .move(.left)),
                    Binding(chord(KeyCode.h), .toggleFloat)]
        #expect(config(main: main).problems == [.duplicate(chord(KeyCode.h), .main)])
    }

    @Test func aDuplicateInTheResizeTableIsTaggedResize() {
        let resize = [Binding(chord(KeyCode.h), .resize(.left)), Binding(chord(KeyCode.h), .resize(.right))]
        #expect(config(main: [], resize: resize).problems == [.duplicate(chord(KeyCode.h), .resize)])
    }

    @Test func theSameChordInBothTablesIsNotADuplicate() {
        let main = [Binding(chord(KeyCode.h), .focus(.left))]
        let resize = [Binding(chord(KeyCode.h), .resize(.left))]
        #expect(config(main: main, resize: resize).problems.isEmpty)
    }

    @Test func aReservedChordBoundTwiceIsReservedAndDuplicate() {
        let reserved = chord(KeyCode.digits[2])
        let main = [Binding(reserved, .focus(.left)), Binding(reserved, .move(.left))]
        let problems = config(main: main).problems
        #expect(Set(problems) == [.reserved(reserved, .main), .duplicate(reserved, .main)])
        #expect(problems.count == 2)
    }

    @Test func problemsComeInOrderOfFirstAppearanceMainTableFirst() {
        let left = chord(KeyCode.leftArrow), h = chord(KeyCode.h), one = chord(KeyCode.digits[0])
        let main = [Binding(left, .focus(.left)), Binding(h, .focus(.left)), Binding(h, .move(.left))]
        let resize = [Binding(one, .resize(.left))]
        #expect(config(main: main, resize: resize).problems == [
            .reserved(left, .main), .duplicate(h, .main), .reserved(one, .resize),
        ])
    }
}

@Suite struct BindingsProblemsTests {
    @Test func aReservedChordInAListIsTaggedWithTheTable() {
        let list = [Binding(chord(KeyCode.digits[0]), .focus(.left))]
        #expect(Bindings.problems(in: list, table: .main) == [.reserved(chord(KeyCode.digits[0]), .main)])
    }

    @Test func aDuplicateInAListIsTaggedWithTheGivenTable() {
        let list = [Binding(chord(KeyCode.h), .resize(.left)), Binding(chord(KeyCode.h), .resize(.right))]
        #expect(Bindings.problems(in: list, table: .resize) == [.duplicate(chord(KeyCode.h), .resize)])
    }

    @Test func anEmptyListHasNoProblems() {
        #expect(Bindings.problems(in: [], table: .main).isEmpty)
    }

    @Test func problemsComeInOrderOfFirstAppearance() {
        let left = chord(KeyCode.leftArrow), h = chord(KeyCode.h)
        let list = [Binding(h, .focus(.left)), Binding(left, .focus(.right)), Binding(h, .move(.left))]
        #expect(Bindings.problems(in: list, table: .main) == [.reserved(left, .main), .duplicate(h, .main)])
    }

    @Test func configProblemsAreTheTwoTablesChecked() {
        let one = chord(KeyCode.digits[0]), h = chord(KeyCode.h)
        var config = Config.default
        config.bindings = [Binding(one, .focus(.left)), Binding(h, .focus(.left)), Binding(h, .move(.left))]
        config.resizeBindings = [Binding(one, .resize(.left)), Binding(h, .resize(.up)), Binding(h, .resize(.down))]
        let expected = Bindings.problems(in: config.bindings, table: .main)
            + Bindings.problems(in: config.resizeBindings, table: .resize)
        #expect(expected.count == 4)
        #expect(config.problems == expected)
    }
}
