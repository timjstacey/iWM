import CoreGraphics
import Foundation
import Testing
import IWMCore

private func chord(_ key: UInt16, _ modifiers: Modifiers = .meh) -> KeyChord { KeyChord(key, modifiers) }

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

private func lines(_ text: String) -> [Int] { errors(text).map(\.line) }
private func kinds(_ text: String) -> [ConfigError.Kind] { errors(text).map(\.kind) }

@Suite struct CycleLayoutActionTests {
    @Test func theActionIsNamedCycleLayout() {
        #expect(Action.cycleLayout.name == "cycle-layout")
    }

    @Test func theNameRoundTrips() {
        #expect(Action(name: "cycle-layout") == .cycleLayout)
    }

    @Test func theOldNameToggleLayoutIsStillAccepted() {
        #expect(Action(name: "toggle-layout") == .cycleLayout)
    }

    @Test func mod1DIsBoundToItByDefault() {
        #expect(Config.default.bindings.contains(Binding(chord(KeyCode.d), .cycleLayout)))
    }

    @Test func theDKeyCodeIsTheAnsiD() {
        #expect(KeyCode.d == 0x02)
    }

    @Test func theChordNamedMod1DIsMehD() {
        #expect(KeyChord(name: "mod1+d", mod1: .meh, mod2: .hyper) == chord(KeyCode.d))
    }

    @Test(arguments: ["cycle-layout", "toggle-layout"])
    func aConfigCanBindItElsewhere(name: String) throws {
        let config = try good("[bindings]\n\"mod2+d\" = \"\(name)\"\n")
        #expect(config.bindings == [Binding(chord(KeyCode.d, .hyper), .cycleLayout)])
    }
}

@Suite struct ConfigLayoutKeyTests {
    @Test func theDefaultLayoutIsMasterStack() {
        #expect(Config.default.layout == .masterStack)
    }

    @Test func theDefaultDeckOffsetIsZero() {
        #expect(Config.default.deckOffset == .zero)
    }

    @Test func deckIsRead() throws {
        #expect(try good("layout = \"deck\"").layout == .deck)
    }

    @Test func masterStackIsRead() throws {
        #expect(try good("layout = \"master-stack\"").layout == .masterStack)
    }

    @Test func aMissingKeyKeepsMasterStack() throws {
        #expect(try good("gap = 3").layout == .masterStack)
    }

    @Test func anUnknownLayoutIsAnErrorOnItsLine() {
        #expect(lines("gap = 1\nlayout = \"tabbed\"") == [2])
    }

    @Test func aNonStringLayoutIsWrongType() {
        #expect(kinds("\nlayout = 3") == [.wrongType(key: "layout", expected: .string)])
        #expect(lines("\nlayout = 3") == [2])
    }

    @Test func aLayoutTableIsWrongType() {
        #expect(lines("[layout]\nx = 1") == [1])
    }

    @Test func aDeckKeyAtTheRootIsWrongType() {
        #expect(kinds("deck = 1") == [.wrongType(key: "deck", expected: .table)])
    }

    @Test func theLayoutDoesNotTouchTheOtherSettings() throws {
        var expected = Config.default
        expected.layout = .deck
        #expect(try good("layout = \"deck\"") == expected)
    }
}

@Suite struct ConfigDeckTableTests {
    @Test(arguments: [("offset-x = 24", 24.0, 0.0), ("offset-y = 28", 0.0, 28.0), ("offset-x = 12.5\noffset-y = 64", 12.5, 64.0),
                      ("offset-x = 0\noffset-y = 0", 0.0, 0.0)])
    func theOffsetsAreRead(text: String, x: Double, y: Double) throws {
        #expect(try good("[deck]\n" + text).deckOffset == CGSize(width: x, height: y))
    }

    @Test func theOffsetsDoNotTouchTheOtherSettings() throws {
        var expected = Config.default
        expected.deckOffset = CGSize(width: 3, height: 4)
        #expect(try good("[deck]\noffset-x = 3\noffset-y = 4") == expected)
    }

    @Test(arguments: [("offset-x", 65.0), ("offset-x", -1.0), ("offset-y", 65.0), ("offset-y", -1.0)])
    func anOffsetOutOfRangeIsReportedOnItsLine(name: String, value: Double) {
        let text = "[deck]\n\(name) = \(Int(value))"
        #expect(kinds(text) == [.outOfRange(key: "deck.\(name)", value: value, range: 0...64)])
        #expect(lines(text) == [2])
    }

    @Test(arguments: ["offset-x", "offset-y"])
    func aNonNumberIsWrongType(name: String) {
        let text = "[deck]\n\(name) = \"big\""
        #expect(kinds(text) == [.wrongType(key: "deck.\(name)", expected: .number)])
        #expect(lines(text) == [2])
    }

    @Test func anUnknownKeyIsAnErrorLikeInBorders() {
        #expect(kinds("[deck]\n\nspread = 1") == [.unknownKey("deck.spread")])
        #expect(lines("[deck]\n\nspread = 1") == [3])
    }
}
