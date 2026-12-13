import Testing
import IWMCore

private let meh = Modifiers.meh
private let hyper = Modifiers.hyper

private func digitChords(_ modifiers: Modifiers) -> Set<KeyChord> {
    Set(KeyCode.digits.map { KeyChord($0, modifiers) })
}

@Suite struct ModifiersTests {
    @Test func mehIsControlOptionShift() {
        #expect(Modifiers.meh == [.control, .option, .shift])
    }

    @Test func hyperIsMehPlusCommand() {
        #expect(Modifiers.hyper == Modifiers.meh.union(.command))
    }

    @Test func mehExcludesCommand() {
        #expect(!Modifiers.meh.contains(.command))
    }
}

@Suite struct KeyCodeTests {
    @Test func letterAndArrowCodes() {
        #expect(KeyCode.h == 0x04)
        #expect(KeyCode.l == 0x25)
        #expect(KeyCode.f == 0x03)
        #expect(KeyCode.leftArrow == 123)
        #expect(KeyCode.rightArrow == 124)
    }

    @Test func digitCodesAreKeysOneToNineInOrder() {
        #expect(KeyCode.digits == [18, 19, 20, 21, 23, 22, 26, 28, 25])
    }
}

@Suite struct ChordNameTests {
    @Test func fHasAName() {
        #expect(KeyChord(KeyCode.f, meh).description == "Meh+F")
    }
}

@Suite struct DefaultBindingsTests {
    @Test func defaultsAreTheV1Table() {
        let expected: Set<Binding> = [
            Binding(KeyChord(KeyCode.h, meh), .focusColumnLeft),
            Binding(KeyChord(KeyCode.l, meh), .focusColumnRight),
            Binding(KeyChord(KeyCode.h, hyper), .moveColumnLeft),
            Binding(KeyChord(KeyCode.l, hyper), .moveColumnRight),
            Binding(KeyChord(KeyCode.f, meh), .toggleMaximizeColumn),
        ]
        #expect(Set(Bindings.defaults) == expected)
        #expect(Bindings.defaults.count == 5)
    }

    @Test func defaultsHaveNoProblems() {
        #expect(Bindings.problems(in: Bindings.defaults).isEmpty)
    }

    @Test func reservedIsMehDigitsAndMehLeftRightArrows() {
        let expected = digitChords(meh).union([
            KeyChord(KeyCode.leftArrow, meh),
            KeyChord(KeyCode.rightArrow, meh),
        ])
        #expect(Bindings.reserved == expected)
        #expect(Bindings.reserved.count == 11)
    }
}

@Suite struct BindingProblemTests {
    @Test func emptyListHasNoProblems() {
        #expect(Bindings.problems(in: []).isEmpty)
    }

    @Test(arguments: [
        KeyChord(KeyCode.digits[0], meh),
        KeyChord(KeyCode.rightArrow, meh),
    ])
    func reservedChordIsReported(chord: KeyChord) {
        let problems = Bindings.problems(in: [Binding(chord, .focusColumnLeft)])
        #expect(problems == [.reserved(chord)])
    }

    @Test func hyperDigitIsNotReserved() {
        let binding = Binding(KeyChord(KeyCode.digits[0], hyper), .moveColumnLeft)
        #expect(Bindings.problems(in: [binding]).isEmpty)
    }

    @Test func plainMehHIsFine() {
        let binding = Binding(KeyChord(KeyCode.h, meh), .focusColumnLeft)
        #expect(Bindings.problems(in: [binding]).isEmpty)
    }

    @Test func sharedChordWithDifferentActionsIsOneDuplicate() {
        let chord = KeyChord(KeyCode.h, meh)
        let problems = Bindings.problems(in: [
            Binding(chord, .focusColumnLeft),
            Binding(chord, .moveColumnLeft),
        ])
        #expect(problems == [.duplicate(chord)])
    }

    @Test func chordBoundThreeTimesIsStillOneDuplicate() {
        let chord = KeyChord(KeyCode.h, hyper)
        let problems = Bindings.problems(in: [
            Binding(chord, .focusColumnLeft),
            Binding(chord, .moveColumnLeft),
            Binding(chord, .focusColumnLeft),
        ])
        #expect(problems == [.duplicate(chord)])
    }

    @Test func reservedAndDuplicateAreBothReported() {
        let reserved = KeyChord(KeyCode.leftArrow, meh)
        let dup = KeyChord(KeyCode.h, meh)
        let problems = Bindings.problems(in: [
            Binding(reserved, .focusColumnLeft),
            Binding(dup, .focusColumnLeft),
            Binding(dup, .moveColumnLeft),
        ])
        #expect(Set(problems) == [.reserved(reserved), .duplicate(dup)])
        #expect(problems.count == 2)
    }

    @Test func reservedChordBoundTwiceReportsReservedAndDuplicate() {
        let chord = KeyChord(KeyCode.digits[2], meh)
        let problems = Bindings.problems(in: [
            Binding(chord, .focusColumnLeft),
            Binding(chord, .moveColumnLeft),
        ])
        #expect(Set(problems) == [.reserved(chord), .duplicate(chord)])
        #expect(problems.count == 2)
    }
}
