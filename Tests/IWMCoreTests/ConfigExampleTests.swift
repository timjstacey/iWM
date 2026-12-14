import Foundation
import Testing
import IWMCore

private func exampleText() throws -> String {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent("docs/config.example.toml"), encoding: .utf8)
}

private func exampleDocument() throws -> TOMLDocument {
    switch TOML.parse(try exampleText()) {
    case .success(let document): return document
    case .failure(let error): throw error
    }
}

private func table(_ name: String) throws -> TOMLTable {
    try #require(try exampleDocument().tables.first { $0.name == name })
}

private func pairs(_ bindings: [Binding]) -> [String] {
    bindings.map { "\($0.chord.name)=\($0.action.name)" }.sorted()
}

private func pairs(_ table: TOMLTable) -> [String] {
    table.entries.compactMap { entry in
        guard case .string(let action) = entry.value else { return nil }
        return "\(entry.key)=\(action)"
    }.sorted()
}

@Suite struct ConfigExampleTests {
    @Test func theExampleLoadsToExactlyTheDefaults() throws {
        guard case .success(let config) = Config.load(text: try exampleText()) else {
            Issue.record("the example did not load")
            return
        }
        #expect(config == Config.default)
    }

    @Test func theExampleSetsTheGapAtTheRoot() throws {
        #expect(try exampleDocument().root.map(\.key) == ["gap"])
    }

    @Test func theExampleSetsEveryBordersKey() throws {
        #expect(try table("borders").entries.map(\.key).sorted() == ["active", "inactive", "resize", "width"])
    }

    @Test func theExampleListsEveryDefaultMainBinding() throws {
        #expect(try pairs(table("bindings")) == pairs(Config.default.bindings))
    }

    @Test func theExampleListsEveryDefaultResizeBinding() throws {
        #expect(try pairs(table("resize-bindings")) == pairs(Config.default.resizeBindings))
    }
}
