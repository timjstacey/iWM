import Testing
import IWMCore

private let goodText = "gap = 24\n[borders]\nwidth = 2\n"
private let otherGoodText = "gap = 30\n"
private let badText = "gap = -1\n"

private func config(_ text: String) -> Config {
    guard case .success(let config) = Config.load(text: text) else { return .default }
    return config
}

private func store(loading text: String) -> ConfigStore {
    var store = ConfigStore()
    store.load(text: text)
    return store
}

@Suite struct ConfigStoreTests {
    @Test func aNewStoreHoldsTheDefaults() {
        let store = ConfigStore()
        #expect(store.config == Config.default)
        #expect(store.errors.isEmpty)
        #expect(store.source == .defaults)
    }

    @Test func noFileOnANewStoreChangesNothing() {
        var store = ConfigStore()
        #expect(store.load(text: nil) == false)
        #expect(store.config == Config.default)
        #expect(store.source == .defaults)
        #expect(store.errors.isEmpty)
    }

    @Test func aGoodTextBecomesTheConfig() {
        var store = ConfigStore()
        #expect(store.load(text: goodText) == true)
        #expect(store.config == config(goodText))
        #expect(store.config != Config.default)
        #expect(store.source == .file)
        #expect(store.errors.isEmpty)
    }

    @Test func aBadTextAfterAGoodOneKeepsTheGoodConfig() {
        var store = store(loading: goodText)
        #expect(store.load(text: badText) == false)
        #expect(store.config == config(goodText))
        #expect(store.source == .file)
        #expect(store.errors.map(\.line) == [1])
    }

    @Test func aBadFirstTextKeepsTheDefaults() {
        var store = ConfigStore()
        #expect(store.load(text: badText) == false)
        #expect(store.config == Config.default)
        #expect(store.source == .defaults)
        #expect(store.errors.count == 1)
    }

    @Test func aGoodTextAfterErrorsClearsThem() {
        var store = store(loading: badText)
        #expect(store.load(text: goodText) == true)
        #expect(store.errors.isEmpty)
        #expect(store.config == config(goodText))
    }

    @Test func aMissingFileAfterErrorsClearsThem() {
        var store = store(loading: badText)
        store.load(text: nil)
        #expect(store.errors.isEmpty)
    }

    @Test func aReadFailureIsOneLineZeroError() {
        var store = ConfigStore()
        #expect(store.readFailed("not UTF-8") == false)
        #expect(store.errors.map(\.line) == [0])
        #expect(store.errors.map(\.kind) == [.readFailed("not UTF-8")])
        #expect(store.config == Config.default)
    }

    @Test func aReadFailureKeepsTheLastGoodConfig() {
        var store = store(loading: goodText)
        #expect(store.readFailed("denied") == false)
        #expect(store.config == config(goodText))
        #expect(store.source == .file)
    }

    @Test func aDeletedFileAfterAGoodOneGoesBackToTheDefaults() {
        var store = store(loading: goodText)
        #expect(store.load(text: nil) == true)
        #expect(store.config == Config.default)
        #expect(store.source == .defaults)
        #expect(store.errors.isEmpty)
    }

    @Test func theSameGoodTextTwiceChangesNothingTheSecondTime() {
        var store = ConfigStore()
        #expect(store.load(text: goodText) == true)
        #expect(store.load(text: goodText) == false)
    }

    @Test func aDifferentGoodTextIsAChange() {
        var store = store(loading: goodText)
        #expect(store.load(text: otherGoodText) == true)
        #expect(store.config == config(otherGoodText))
    }

    @Test func aFileEqualToTheDefaultsIsNoChangeButTheSourceIsFile() {
        var store = ConfigStore()
        #expect(store.load(text: "gap = 10\n") == false)
        #expect(store.config == Config.default)
        #expect(store.source == .file)
    }
}
