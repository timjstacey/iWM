import Foundation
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

private let defaults: Set<String> = ["com.apple.systempreferences", "com.apple.calculator"]

@Suite struct ConfigFloatingAppsValueTests {
    @Test func theDefaultIsSystemSettingsAndCalculator() {
        #expect(Config.default.floatingApps == defaults)
    }

    @Test func theDefaultIsTheKnownFloatingApps() {
        #expect(Config.default.floatingApps == Admission.knownFloatingApps)
    }

    @Test func aMissingKeyKeepsTheDefault() throws {
        #expect(try good("gap = 3").floatingApps == defaults)
    }

    @Test func theKeyReplacesTheDefault() throws {
        #expect(try good(#"floating-apps = ["com.apple.TextEdit"]"#).floatingApps == ["com.apple.TextEdit"])
    }

    @Test func anEmptyArrayEmptiesTheList() throws {
        #expect(try good("floating-apps = []").floatingApps.isEmpty)
    }

    @Test func idsAreKeptAsWritten() throws {
        let config = try good(#"floating-apps = ["com.Apple.TextEdit", "org.example.Foo"]"#)
        #expect(config.floatingApps == ["com.Apple.TextEdit", "org.example.Foo"])
    }

    @Test func aRepeatedIDIsOneEntry() throws {
        #expect(try good(#"floating-apps = ["com.x.y", "com.x.y"]"#).floatingApps == ["com.x.y"])
    }

    @Test func aMultiLineArrayWithCommentsIsRead() throws {
        let text = "floating-apps = [\n  # editors\n  \"com.apple.TextEdit\",\n\n  \"com.x.y\", # last\n]\ngap = 3\n"
        let config = try good(text)
        #expect(config.floatingApps == ["com.apple.TextEdit", "com.x.y"])
        #expect(config.gap == 3)
    }

    @Test func theKeyDoesNotChangeTheOtherDefaults() throws {
        var expected = Config.default
        expected.floatingApps = ["com.x.y"]
        #expect(try good(#"floating-apps = ["com.x.y"]"#) == expected)
    }

    @Test(arguments: ["com.apple.TextEdit", "a.b", "com.foo-bar.app_2", "com.1password.x", "org.mozilla.firefox", "a.b.c.d.e"])
    func aBundleIDIsAccepted(id: String) throws {
        #expect(try good("floating-apps = [\"\(id)\"]").floatingApps == [id])
    }
}

@Suite struct ConfigFloatingAppsErrorTests {
    @Test(arguments: [
        (#"floating-apps = "com.x.y""#, 1),
        ("floating-apps = 3", 1),
        ("floating-apps = true", 1),
        ("gap = 3\n[floating-apps]", 2),
    ])
    func aWrongTypeIsRejected(text: String, line: Int) {
        let found = errors(text)
        #expect(found.map(\.line) == [line])
        #expect(found.map(\.kind) == [.wrongType(key: "floating-apps", expected: .array)])
    }

    @Test(arguments: [
        #"floating-apps = [""]"#,
        #"floating-apps = ["Calculator"]"#,
        #"floating-apps = ["com..apple"]"#,
        #"floating-apps = [".com.apple"]"#,
        #"floating-apps = ["com.apple."]"#,
        #"floating-apps = ["com apple.x"]"#,
        #"floating-apps = ["com.apple.*"]"#,
        #"floating-apps = ["com.apple/x"]"#,
        #"floating-apps = [" com.apple.x"]"#,
    ])
    func aBadBundleIDIsRejected(text: String) {
        #expect(errors(text).map(\.line) == [1])
    }

    @Test func aBadBundleIDIsNamedInTheMessage() {
        #expect(errors(#"floating-apps = ["Calculator"]"#).first?.message.contains("Calculator") == true)
    }

    @Test func aBadElementIsReportedOnItsOwnLine() {
        let text = "floating-apps = [\n  \"com.x.y\",\n  \"Calculator\",\n  \"com.z.w\",\n]"
        #expect(errors(text).map(\.line) == [3])
    }

    @Test func everyBadElementIsReported() {
        let text = "floating-apps = [\n  \"one\",\n  \"com.x.y\",\n  \"\",\n]"
        #expect(errors(text).map(\.line) == [2, 4])
    }

    @Test func aBadListRejectsTheWholeFile() {
        guard case .failure = Config.load(text: "gap = 3\nfloating-apps = [\"nope\"]") else {
            Issue.record("a bad bundle ID did not reject the file")
            return
        }
    }

    @Test func aNonStringElementIsASyntaxErrorOnItsLine() {
        let found = errors("floating-apps = [\n\"com.x.y\",\n3,\n]")
        #expect(found.map(\.line) == [3])
    }

    @Test func aBadListIsReportedAlongsideOtherErrorsInLineOrder() {
        let found = errors("gap = \"x\"\nfloating-apps = [\"nope\"]\ncentre-floating = 1")
        #expect(found.map(\.line) == [1, 2, 3])
    }
}
