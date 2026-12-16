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

private func colour(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Colour { Colour(r: r, g: g, b: b) }

@Suite struct ConfigCentreFloatingTests {
    @Test func centringIsOnByDefault() {
        #expect(Config.default.centreFloating == true)
    }

    @Test(arguments: [("centre-floating = false", false), ("centre-floating = true", true)])
    func theSwitchIsRead(text: String, expected: Bool) throws {
        #expect(try good(text).centreFloating == expected)
    }

    @Test func aMissingKeyKeepsTheDefault() throws {
        #expect(try good("gap = 3").centreFloating == true)
    }
}

@Suite struct ConfigDefaultsTests {
    @Test func defaultGapIsTen() {
        #expect(Config.default.gap == 10)
    }

    @Test func defaultBorderWidthIsTwo() {
        #expect(Config.default.borders.width == 2)
    }

    @Test func defaultColoursAreUnchanged() {
        let borders = Config.default.borders
        #expect(borders.active == colour(0xfa, 0xb3, 0x87))
        #expect(borders.inactive == colour(0x18, 0x18, 0x25))
        #expect(borders.resize == colour(0xf3, 0x8b, 0xa8))
    }

    @Test func anEmptyDocumentIsTheDefaults() throws {
        #expect(try good("") == Config.default)
        guard case .success(let document) = TOML.parse("") else {
            Issue.record("empty text did not parse")
            return
        }
        guard case .success(let config) = Config.load(from: document) else {
            Issue.record("empty document did not load")
            return
        }
        #expect(config == Config.default)
    }
}

@Suite struct ConfigLoadValueTests {
    @Test(arguments: [("gap = 24", 24.0), ("gap = 12.5", 12.5), ("gap = 0", 0), ("gap = 64", 64)])
    func theGapIsRead(text: String, gap: Double) throws {
        var expected = Config.default
        expected.gap = CGFloat(gap)
        #expect(try good(text) == expected)
    }

    @Test(arguments: [("width = 3", 3.0), ("width = 2.5", 2.5), ("width = 1", 1), ("width = 16", 16)])
    func theBorderWidthIsRead(text: String, width: Double) throws {
        var expected = Config.default
        expected.borders.width = CGFloat(width)
        #expect(try good("[borders]\n" + text) == expected)
    }

    @Test func theActiveColourAloneChanges() throws {
        var expected = Config.default
        expected.borders.active = colour(1, 2, 3)
        #expect(try good("[borders]\nactive = \"#010203\"") == expected)
    }

    @Test func theInactiveColourAloneChanges() throws {
        var expected = Config.default
        expected.borders.inactive = colour(1, 2, 3)
        #expect(try good("[borders]\ninactive = \"#010203\"") == expected)
    }

    @Test func theResizeColourAloneChanges() throws {
        var expected = Config.default
        expected.borders.resize = colour(1, 2, 3)
        #expect(try good("[borders]\nresize = \"#010203\"") == expected)
    }

    @Test(arguments: ["#A6E3A1", "#a6e3a1", "#A6e3A1"])
    func aColourIsAcceptedInEitherCase(text: String) throws {
        let config = try good("[borders]\nactive = \"\(text)\"")
        #expect(config.borders.active == colour(0xa6, 0xe3, 0xa1))
    }

    @Test func aGapOfAnIntegerAndABordersTableTogether() throws {
        let config = try good("gap = 3\n[borders]\nwidth = 2\n")
        #expect(config.gap == 3)
        #expect(config.borders.width == 2)
    }
}

@Suite struct ConfigLoadBindingTests {
    @Test func aBindingsTableReplacesTheWholeMainTableInFileOrder() throws {
        let config = try good("""
            [bindings]
            "hyper+j" = "focus-left"
            "cmd+escape" = "toggle-float"
            "ctrl+opt+x" = "move-up"
            """)
        #expect(config.bindings == [
            Binding(chord(KeyCode.j, .hyper), .focus(.left)),
            Binding(chord(KeyCode.escape, .command), .toggleFloat),
            Binding(chord(0x07, [.control, .option]), .move(.up)),
        ])
    }

    @Test func aBindingsTableLeavesTheResizeTableAlone() throws {
        let config = try good("[bindings]\n\"meh+y\" = \"focus-left\"\n")
        #expect(config.resizeBindings == Config.default.resizeBindings)
    }

    @Test func aResizeBindingsTableReplacesTheWholeResizeTableInFileOrder() throws {
        let config = try good("[resize-bindings]\n\"meh+k\" = \"resize-up\"\n\"escape\" = \"exit-resize-mode\"\n")
        #expect(config.resizeBindings == [
            Binding(chord(KeyCode.k), .resize(.up)), Binding(chord(KeyCode.escape, []), .exitResizeMode),
        ])
        #expect(config.bindings == Config.default.bindings)
    }

    @Test func anEmptyBindingsTableGivesAnEmptyTable() throws {
        let config = try good("[bindings]\n")
        #expect(config.bindings.isEmpty)
        #expect(config.resizeBindings == Config.default.resizeBindings)
    }

    @Test func theSameChordInBothTablesIsFine() throws {
        let config = try good("[bindings]\n\"meh+h\" = \"focus-left\"\n[resize-bindings]\n\"meh+h\" = \"resize-left\"\n")
        #expect(config.bindings.count == 1)
        #expect(config.resizeBindings.count == 1)
    }
}

@Suite struct ConfigLoadErrorTests {
    @Test func anUnknownRootKeyIsReported() {
        #expect(kinds("\ngap = 5\ncolour = 1") == [.unknownKey("colour")])
        #expect(lines("\ngap = 5\ncolour = 1") == [3])
    }

    @Test func anUnknownBordersKeyIsQualified() {
        #expect(kinds("[borders]\n\ncolour = 1") == [.unknownKey("borders.colour")])
        #expect(lines("[borders]\n\ncolour = 1") == [3])
    }

    @Test func anUnknownTableIsReportedOnceAtItsHeader() {
        let text = "gap = 1\n[colours]\nx = 1\ny = 2\n"
        #expect(kinds(text) == [.unknownTable("colours")])
        #expect(lines(text) == [2])
    }

    @Test(arguments: [
        ("gap = \"10\"", 1, ConfigError.Kind.wrongType(key: "gap", expected: .number)),
        ("centre-floating = 1", 1, .wrongType(key: "centre-floating", expected: .boolean)),
        ("centre-floating = \"true\"", 1, .wrongType(key: "centre-floating", expected: .boolean)),
        ("[borders]\nwidth = true", 2, .wrongType(key: "borders.width", expected: .number)),
        ("[borders]\nactive = 3", 2, .wrongType(key: "borders.active", expected: .string)),
        ("borders = 1", 1, .wrongType(key: "borders", expected: .table)),
        ("[bindings]\n\n\"meh+h\" = 1", 3, .wrongType(key: "bindings.meh+h", expected: .string)),
    ])
    func aWrongTypeIsReported(text: String, line: Int, kind: ConfigError.Kind) {
        #expect(kinds(text) == [kind])
        #expect(lines(text) == [line])
    }

    @Test(arguments: [
        ("[bindings]\n\"meh+ö\" = \"focus-left\"", ConfigError.Kind.unknownChord("meh+ö")),
        ("[bindings]\n\"meh+h\" = \"focus-lft\"", .unknownAction("focus-lft")),
        ("[resize-bindings]\n\"meh+ö\" = \"resize-left\"", .unknownChord("meh+ö")),
        ("[resize-bindings]\n\"meh+h\" = \"resize-lft\"", .unknownAction("resize-lft")),
        ("[bindings]\n\"meh+1\" = \"focus-left\"", .reservedChord(KeyChord(KeyCode.digits[0], .meh))),
        ("[resize-bindings]\n\"meh+left\" = \"resize-left\"", .reservedChord(KeyChord(KeyCode.leftArrow, .meh))),
    ])
    func aBadBindingIsReportedOnItsLine(text: String, kind: ConfigError.Kind) {
        #expect(kinds(text) == [kind])
        #expect(lines(text) == [2])
    }

    @Test func twoSpellingsOfOneChordAreADuplicateOnTheSecondLine() {
        let text = "[bindings]\n\"meh+h\" = \"focus-left\"\n\"ctrl+opt+shift+h\" = \"focus-right\"\n"
        #expect(kinds(text) == [.duplicateChord(chord(KeyCode.h))])
        #expect(lines(text) == [3])
    }

    @Test(arguments: ["#zzzzzz", "fab387", "#fab38", "#fab3877"])
    func aBadColourIsReported(value: String) {
        let text = "[borders]\nresize = \"\(value)\""
        #expect(kinds(text) == [.badColour(value)])
        #expect(lines(text) == [2])
    }

    @Test(arguments: [-1.0, 65.0])
    func aGapOutOfRangeIsReported(gap: Double) {
        let text = "gap = \(Int(gap))"
        #expect(kinds(text) == [.outOfRange(key: "gap", value: gap, range: 0...64)])
        #expect(lines(text) == [1])
    }

    @Test(arguments: [0.5, 17.0])
    func aBorderWidthOutOfRangeIsReported(width: Double) {
        let text = "[borders]\nwidth = \(width)"
        #expect(kinds(text) == [.outOfRange(key: "borders.width", value: width, range: 1...16)])
        #expect(lines(text) == [2])
    }

    @Test(arguments: [("\"escape\"", KeyCode.escape), ("\"h\"", KeyCode.h)])
    func aMainBindingWithoutAModifierIsReported(name: String, key: UInt16) {
        let text = "[bindings]\n\(name) = \"focus-left\""
        #expect(kinds(text) == [.noModifier(KeyChord(key, []))])
        #expect(lines(text) == [2])
    }

    @Test(arguments: [
        ("\"shift+h\"", Modifiers.shift), ("\"opt+h\"", Modifiers.option), ("\"shift+opt+h\"", Modifiers([.shift, .option])),
    ])
    func aMainBindingThatTypesACharacterIsReported(name: String, modifiers: Modifiers) {
        let text = "[bindings]\n\(name) = \"focus-left\""
        #expect(kinds(text) == [.noModifier(KeyChord(KeyCode.h, modifiers))])
        #expect(lines(text) == [2])
    }

    @Test(arguments: ["\"ctrl+h\"", "\"cmd+h\"", "\"ctrl+shift+h\"", "\"opt+cmd+h\""])
    func aMainBindingWithControlOrCommandIsFine(name: String) throws {
        let config = try good("[bindings]\n\(name) = \"focus-left\"")
        #expect(config.bindings.count == 1)
    }

    @Test func aResizeBindingWithoutAModifierIsFine() throws {
        let config = try good("[resize-bindings]\n\"h\" = \"resize-left\"\n\"escape\" = \"exit-resize-mode\"\n")
        #expect(config.resizeBindings == [
            Binding(chord(KeyCode.h, []), .resize(.left)), Binding(chord(KeyCode.escape, []), .exitResizeMode),
        ])
    }

    @Test(arguments: ["gap = 1e300", "gap = 9223372036854775807", "gap = -1e300", "[borders]\nwidth = 1e19"])
    func aHugeNumberIsOutOfRangeAndDescribable(text: String) {
        let found = errors(text)
        #expect(found.count == 1)
        guard case .outOfRange = found.first?.kind else {
            Issue.record("expected outOfRange, got \(found)")
            return
        }
        #expect(!(found.first?.description.isEmpty ?? true))
    }

    @Test func everyErrorIsCollectedAndSortedByLine() {
        let text = """
            gap = 99
            [bindings]
            "meh+h" = "focus-lft"
            [borders]
            active = "#zzzzzz"
            """
        #expect(lines(text) == [1, 3, 5])
        #expect(kinds(text) == [
            .outOfRange(key: "gap", value: 99, range: 0...64), .unknownAction("focus-lft"), .badColour("#zzzzzz"),
        ])
    }

    @Test func anyErrorRejectsTheWholeFile() {
        let text = "gap = 20\n[borders]\nwidth = 2\nactive = \"nope\"\n"
        guard case .failure = Config.load(text: text) else {
            Issue.record("expected a failure")
            return
        }
    }

    @Test func aTOMLErrorIsOneSyntaxError() {
        let text = "gap = 1\nwidth = foo\n"
        #expect(kinds(text) == [.syntax(.invalidValue)])
        #expect(lines(text) == [2])
    }
}
