import CoreGraphics
import Testing
import IWMCore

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

@Suite struct ConfigMasterDeckLayoutTests {
    @Test func masterDeckIsReadAsTheLayout() throws {
        #expect(try good("layout = \"master-deck\"").layout == .masterDeck)
    }

    @Test func theUnknownLayoutMessageNamesAllThreeLayouts() throws {
        let message = try #require(errors("layout = \"tabbed\"").first?.message)
        #expect(message.contains("\"master-stack\""))
        #expect(message.contains("\"master-deck\""))
        #expect(message.contains("\"deck\""))
    }
}

@Suite struct ConfigMasterDeckTableTests {
    @Test func theDefaultOffsetIsThirtyPointsDown() {
        #expect(Config.default.masterDeckOffset == CGSize(width: 0, height: 30))
    }

    @Test(arguments: [("offset-x = 24", 24.0, 30.0), ("offset-y = 28", 0.0, 28.0), ("offset-x = 12.5\noffset-y = 64", 12.5, 64.0),
                      ("offset-x = 0\noffset-y = 0", 0.0, 0.0)])
    func theOffsetsAreRead(text: String, x: Double, y: Double) throws {
        #expect(try good("[master-deck]\n" + text).masterDeckOffset == CGSize(width: x, height: y))
    }

    @Test func theOffsetsDoNotTouchTheOtherSettings() throws {
        var expected = Config.default
        expected.masterDeckOffset = CGSize(width: 3, height: 4)
        #expect(try good("[master-deck]\noffset-x = 3\noffset-y = 4") == expected)
    }

    @Test(arguments: [("offset-x", 65.0), ("offset-x", -1.0), ("offset-y", 65.0), ("offset-y", -1.0)])
    func anOffsetOutOfRangeIsReportedOnItsLine(name: String, value: Double) {
        let text = "[master-deck]\n\(name) = \(Int(value))"
        #expect(kinds(text) == [.outOfRange(key: "master-deck.\(name)", value: value, range: 0...64)])
        #expect(lines(text) == [2])
    }

    @Test(arguments: ["offset-x", "offset-y"])
    func aNonNumberIsWrongType(name: String) {
        let text = "[master-deck]\n\(name) = \"big\""
        #expect(kinds(text) == [.wrongType(key: "master-deck.\(name)", expected: .number)])
        #expect(lines(text) == [2])
    }

    @Test func anUnknownKeyIsAnErrorOnItsLine() {
        #expect(kinds("[master-deck]\n\nspread = 1") == [.unknownKey("master-deck.spread")])
        #expect(lines("[master-deck]\n\nspread = 1") == [3])
    }

    @Test func aMasterDeckKeyAtTheRootIsWrongType() {
        #expect(kinds("master-deck = 1") == [.wrongType(key: "master-deck", expected: .table)])
    }
}

@Suite struct ConfigStackLimitTests {
    @Test func theDefaultIsNever() {
        #expect(Config.default.stackLimit == 0)
    }

    @Test(arguments: [0, 3, 99])
    func aWholeNumberIsRead(limit: Int) throws {
        #expect(try good("stack-limit = \(limit)").stackLimit == limit)
    }

    @Test func theLimitDoesNotTouchTheOtherSettings() throws {
        var expected = Config.default
        expected.stackLimit = 4
        #expect(try good("stack-limit = 4") == expected)
    }

    @Test(arguments: [("100", 100.0), ("-1", -1.0), ("2.5", 2.5)])
    func aValueThatIsNotAWholeNumberFromZeroTo99IsOutOfRange(text: String, value: Double) {
        let file = "gap = 1\nstack-limit = \(text)"
        #expect(kinds(file) == [.outOfRange(key: "stack-limit", value: value, range: 0...99)])
        #expect(lines(file) == [2])
    }

    @Test(arguments: ["stack-limit = \"3\"", "[stack-limit]"])
    func aNonNumberIsWrongType(text: String) {
        #expect(kinds(text) == [.wrongType(key: "stack-limit", expected: .number)])
    }
}
