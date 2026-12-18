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

@Suite struct ConfigAnimationTests {
    @Test func defaultsAreOffFrameAndOneTwentyMilliseconds() {
        #expect(Config.default.animation == AnimationConfig(enabled: false, durationMs: 120))
    }

    @Test func theTableIsRead() {
        let config = good("[animation]\nenabled = true\nduration-ms = 200")
        #expect(config?.animation == AnimationConfig(enabled: true, durationMs: 200))
    }

    @Test(arguments: [50, 500])
    func theDurationLimitsAreAccepted(ms: Int) {
        #expect(good("[animation]\nduration-ms = \(ms)")?.animation.durationMs == ms)
    }

    @Test(arguments: ["49", "501"])
    func aDurationOutOfRangeIsRejected(text: String) {
        let found = kinds("[animation]\nduration-ms = \(text)")
        #expect(found.count == 1)
        guard case .outOfRange(let key, _, let range)? = found.first else { Issue.record("not outOfRange: \(found)"); return }
        #expect(key == "animation.duration-ms" && range == 50...500)
    }

    @Test func aFractionalDurationIsRejected() {
        #expect(kinds("[animation]\nduration-ms = 120.5") == [.outOfRange(key: "animation.duration-ms", value: 120.5, range: 50...500)])
    }

    @Test func wrongTypesAreRejected() {
        #expect(kinds("[animation]\nenabled = 1") == [.wrongType(key: "animation.enabled", expected: .boolean)])
        #expect(kinds("[animation]\nduration-ms = \"fast\"") == [.wrongType(key: "animation.duration-ms", expected: .number)])
    }

    @Test func theRemovedModeKeyIsRejectedAsUnknown() {
        #expect(kinds("[animation]\nmode = \"frame\"") == [.unknownKey("animation.mode")])
    }

    @Test func anUnknownKeyIsRejected() {
        #expect(kinds("[animation]\nspeed = 1") == [.unknownKey("animation.speed")])
    }

    @Test func aRootLevelAnimationIsAWrongType() {
        #expect(kinds("animation = true") == [.wrongType(key: "animation", expected: .table)])
    }
}
