import Foundation
import Testing
import IWMCore

private func hyperDigit(_ n: Int) -> KeyChord { KeyChord(KeyCode.digits[n - 1], .hyper) }

@Suite struct SendToDesktopActionTests {
    @Test(arguments: 1...9)
    func theNameIsSendToDesktopN(n: Int) {
        #expect(Action.sendToDesktop(n).name == "send-to-desktop-\(n)")
    }

    @Test(arguments: 1...9)
    func theNameParsesBack(n: Int) {
        #expect(Action(name: "send-to-desktop-\(n)") == .sendToDesktop(n))
    }

    @Test(arguments: ["send-to-desktop-0", "send-to-desktop-10", "send-to-desktop-", "send-to-desktop-x"])
    func badNamesAreRejected(name: String) {
        #expect(Action(name: name) == nil)
    }

    @Test(arguments: 1...9)
    func hyperDigitIsBoundByDefault(n: Int) {
        let binding = Config.default.bindings.first { $0.chord == hyperDigit(n) }
        #expect(binding?.action == .sendToDesktop(n))
    }

    @Test func theDefaultsStillHaveNoProblems() {
        #expect(Config.default.problems.isEmpty)
    }

    @Test(arguments: 1...9)
    func theExampleConfigListsEachSendBinding(n: Int) throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("docs/config.example.toml"), encoding: .utf8)
        #expect(text.contains("send-to-desktop-\(n)"))
    }
}
