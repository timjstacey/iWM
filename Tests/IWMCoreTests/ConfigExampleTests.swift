import Foundation
import Testing
import IWMCore

private func exampleText() throws -> String {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent("config.example.toml"), encoding: .utf8)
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

/// The example's chords with mod1/mod2 written as the meh/hyper it sets them to, so they compare
/// with `KeyChord.name`.
private func pairs(_ table: TOMLTable) -> [String] {
    table.entries.compactMap { entry in
        guard case .string(let action) = entry.value else { return nil }
        let parts = entry.key.split(separator: "+").map { part in
            part == "mod1" ? "meh" : part == "mod2" ? "hyper" : String(part)
        }
        return "\(parts.joined(separator: "+"))=\(action)"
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

    @Test func theExampleSetsTheModsTheGapAndCentringAtTheRoot() throws {
        #expect(try exampleDocument().root.map(\.key).sorted() == ["centre-floating", "gap", "mod1", "mod2"])
    }

    @Test func theExampleSetsTheModsToMehAndHyper() throws {
        let values = try exampleDocument().root.filter { $0.key.hasPrefix("mod") }.map { "\($0.key)=\($0.value)" }
        #expect(values == ["mod1=string(\"meh\")", "mod2=string(\"hyper\")"])
    }

    @Test(arguments: ["bindings", "resize-bindings"])
    func theExampleWritesChordsWithModNamesNotMehOrHyper(name: String) throws {
        let modifiers = try table(name).entries.map { $0.key.split(separator: "+").dropLast().joined(separator: "+") }
        #expect(!modifiers.contains { $0.contains("meh") || $0.contains("hyper") })
        #expect(modifiers.contains { $0.contains("mod1") })
    }

    @Test func theExampleMainTableUsesMod2() throws {
        #expect(try table("bindings").entries.contains { $0.key.hasPrefix("mod2+") })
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
