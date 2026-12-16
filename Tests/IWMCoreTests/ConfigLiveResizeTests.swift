import Testing
import IWMCore

private func good(_ text: String) -> Config? {
    guard case .success(let config) = Config.load(text: text) else { return nil }
    return config
}

private func kinds(_ text: String) -> [ConfigError.Kind] {
    guard case .failure(let failure) = Config.load(text: text) else { return [] }
    return failure.errors.map(\.kind)
}

@Suite struct ConfigLiveResizeTests {
    @Test func liveResizeIsOnByDefault() {
        #expect(Config.default.liveResize == true)
    }

    @Test(arguments: [("live-resize = false", false), ("live-resize = true", true)])
    func theSwitchIsRead(text: String, expected: Bool) {
        #expect(good(text)?.liveResize == expected)
    }

    @Test func aMissingKeyKeepsTheDefault() {
        #expect(good("gap = 3")?.liveResize == true)
    }

    @Test(arguments: ["live-resize = 1", "live-resize = \"false\""])
    func aNonBooleanIsAWrongTypeError(text: String) {
        #expect(kinds(text) == [.wrongType(key: "live-resize", expected: .boolean)])
    }
}
