import Testing
import IWMCore

private func good(_ text: String) -> Config? {
    guard case .success(let config) = Config.load(text: text) else { return nil }
    return config
}

private func errors(_ text: String) -> [ConfigError] {
    guard case .failure(let failure) = Config.load(text: text) else { return [] }
    return failure.errors
}

@Suite struct ConfigBorderDragTests {
    @Test func theDefaultFollowsDuringDrag() {
        #expect(Config.default.borders.duringDrag == .follow)
    }

    @Test(arguments: [("hide", BorderDragMode.hide), ("neighbours", .neighbours), ("follow", .follow)])
    func theModeIsRead(name: String, expected: BorderDragMode) {
        #expect(good("[borders]\nduring-drag = \"\(name)\"")?.borders.duringDrag == expected)
    }

    @Test func aMissingKeyKeepsTheDefault() {
        #expect(good("[borders]\nwidth = 3")?.borders.duringDrag == .follow)
    }

    @Test func anUnknownModeIsOneError() {
        #expect(errors("[borders]\nduring-drag = \"trail\"").map(\.kind) == [.unknownDragMode("trail")])
    }

    @Test func theUnknownModeMessageNamesTheChoices() {
        let message = errors("[borders]\nduring-drag = \"trail\"").first?.message
        #expect(message?.contains(#"borders.during-drag "trail" is not "hide", "neighbours" or "follow""#) == true)
    }

    @Test(arguments: ["true", "1"])
    func aNonStringIsAWrongTypeError(value: String) {
        let kinds = errors("[borders]\nduring-drag = \(value)").map(\.kind)
        #expect(kinds == [.wrongType(key: "borders.during-drag", expected: .string)])
    }
}
