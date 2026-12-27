import Foundation
import Testing
import IWMCore

private func exampleDocument() throws -> TOMLDocument {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let text = try String(contentsOf: root.appendingPathComponent("config.example.toml"), encoding: .utf8)
    switch TOML.parse(text) {
    case .success(let document): return document
    case .failure(let error): throw error
    }
}

private func table(_ name: String) throws -> TOMLTable {
    try #require(try exampleDocument().tables.first { $0.name == name })
}

@Suite struct ConfigExampleDeckTests {
    @Test func theExampleSetsTheLayoutAtTheRootToMasterStack() throws {
        let entry = try #require(try exampleDocument().root.first { $0.key == "layout" })
        #expect("\(entry.value)" == "string(\"master-stack\")")
    }

    @Test func theExampleHasADeckTableWithBothOffsets() throws {
        #expect(try table("deck").entries.map(\.key).sorted() == ["offset-x", "offset-y"])
    }

    @Test func theExampleBindsModOneDToCycleLayout() throws {
        let entry = try #require(try table("bindings").entries.first { $0.key == "mod1+d" })
        #expect("\(entry.value)" == "string(\"cycle-layout\")")
    }

    @Test func theExampleLoadsToTheDeckDefaults() throws {
        let text = try String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("config.example.toml"), encoding: .utf8)
        guard case .success(let config) = Config.load(text: text) else {
            Issue.record("the example did not load")
            return
        }
        #expect(config.layout == .masterStack)
        #expect(config.deckOffset == .zero)
    }

    @Test func theExampleHasAMasterDeckTableWithItsDefaultOffsets() throws {
        let entries = try table("master-deck").entries.map { "\($0.key)=\($0.value)" }
        #expect(entries.sorted() == ["offset-x=integer(0)", "offset-y=integer(30)"])
    }

    @Test func theExampleSetsTheStackLimitAtTheRootToNever() throws {
        let entry = try #require(try exampleDocument().root.first { $0.key == "stack-limit" })
        #expect("\(entry.value)" == "integer(0)")
    }

    @Test(arguments: ["\"master-deck\"", "cycle-layout"])
    func theExampleDocumentsTheNewNamesInItsComments(name: String) throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("config.example.toml"), encoding: .utf8)
        let comments = text.split(separator: "\n").filter { $0.hasPrefix("#") }
        #expect(comments.contains { $0.contains(name) })
    }
}
