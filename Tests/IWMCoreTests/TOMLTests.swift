import Testing
import IWMCore

private struct Row: Equatable {
    let key: String
    let value: TOMLValue
    let line: Int
}

private func rows(_ entries: [TOMLEntry]) -> [Row] {
    entries.map { Row(key: $0.key, value: $0.value, line: $0.line) }
}

private func document(_ text: String) throws -> TOMLDocument {
    switch TOML.parse(text) {
    case .success(let document): return document
    case .failure(let error): throw error
    }
}

private func failure(_ text: String) -> TOMLError? {
    guard case .failure(let error) = TOML.parse(text) else { return nil }
    return error
}

private func value(_ text: String) throws -> TOMLValue {
    let entries = try document(text).root
    return try #require(entries.first).value
}

@Suite struct TOMLValueTests {
    @Test func emptyTextIsAnEmptyDocument() throws {
        let doc = try document("")
        #expect(doc.root.isEmpty)
        #expect(doc.tables.isEmpty)
    }

    @Test func commentsAndBlankLinesAreIgnored() throws {
        let doc = try document("# top\n\n   # indented\na = 1 # after\n\n[t] # header\nb = 2\n")
        #expect(rows(doc.root) == [Row(key: "a", value: .integer(1), line: 4)])
        #expect(doc.tables.map(\.name) == ["t"])
        #expect(rows(doc.tables[0].entries) == [Row(key: "b", value: .integer(2), line: 7)])
    }

    @Test func aHashInsideAStringIsNotAComment() throws {
        #expect(try value(#"a = "x # y""#) == .string("x # y"))
        #expect(try value("a = 'x # y'") == .string("x # y"))
    }

    @Test(arguments: [
        (#"a = "plain""#, TOMLValue.string("plain")),
        (#"a = "q\"q""#, .string("q\"q")),
        (#"a = "b\\b""#, .string("b\\b")),
        (#"a = "n\nn""#, .string("n\nn")),
        (#"a = "t\tt""#, .string("t\tt")),
        (#"a = "\u00e9""#, .string("\u{e9}")),
        (#"a = ''"#, .string("")),
        (#"a = """#, .string("")),
        (#"a = 'C:\x'"#, .string("C:\\x")),
        ("a = 0", .integer(0)),
        ("a = 42", .integer(42)),
        ("a = -7", .integer(-7)),
        ("a = +3", .integer(3)),
        ("a = 1_000", .integer(1000)),
        ("a = 3.5", .float(3.5)),
        ("a = -0.5", .float(-0.5)),
        ("a = 1e3", .float(1000)),
        ("a = 2.5E-1", .float(0.25)),
        ("a = true", .boolean(true)),
        ("a = false", .boolean(false)),
        ("a=5", .integer(5)),
        ("a   =   5", .integer(5)),
    ])
    func aValueIsRead(text: String, expected: TOMLValue) throws {
        #expect(try value(text) == expected)
    }

    @Test(arguments: [
        ("abc = 1", "abc"), ("A_b-9 = 1", "A_b-9"), (#""meh+h" = 1"#, "meh+h"), ("'meh+h' = 1", "meh+h"),
    ])
    func aKeyIsRead(text: String, key: String) throws {
        let entries = try document(text).root
        #expect(entries.map(\.key) == [key])
    }

    @Test(arguments: [("[t]", "t"), ("[resize-bindings]", "resize-bindings"), (#"["my table"]"#, "my table")])
    func aTableNameIsRead(text: String, name: String) throws {
        #expect(try document(text).tables.map(\.name) == [name])
    }

    @Test func rootEntriesAreThoseBeforeTheFirstHeader() throws {
        let doc = try document("a = 1\nb = 2\n[t]\nc = 3\n")
        #expect(doc.root.map(\.key) == ["a", "b"])
        #expect(doc.tables[0].entries.map(\.key) == ["c"])
    }

    @Test func entryAndTableOrderIsKept() throws {
        let doc = try document("[z]\nb = 1\na = 2\nc = 3\n[a]\nq = 1\n")
        #expect(doc.tables.map(\.name) == ["z", "a"])
        #expect(doc.tables[0].entries.map(\.key) == ["b", "a", "c"])
    }

    @Test func aTableWithNoEntriesIsKept() throws {
        let doc = try document("[empty]\n[other]\nk = 1\n")
        #expect(doc.tables.map(\.name) == ["empty", "other"])
        #expect(doc.tables[0].entries.isEmpty)
    }

    @Test func linesAreOneBased() throws {
        let doc = try document("\na = 1\n\n[t]\nb = 2\n")
        #expect(doc.root.map(\.line) == [2])
        #expect(doc.tables.map(\.line) == [4])
        #expect(doc.tables[0].entries.map(\.line) == [5])
    }

    @Test func linesAreCorrectWithCRLFLineEndings() throws {
        let doc = try document("a = 1\r\nb = 2\r\n[t]\r\nc = 3\r\n")
        #expect(rows(doc.root) == [Row(key: "a", value: .integer(1), line: 1), Row(key: "b", value: .integer(2), line: 2)])
        #expect(doc.tables.map(\.line) == [3])
        #expect(rows(doc.tables[0].entries) == [Row(key: "c", value: .integer(3), line: 4)])
    }

    @Test func theSameKeyInTwoTablesIsFine() throws {
        let doc = try document("[a]\nk = 1\n[b]\nk = 2\n")
        #expect(doc.tables.count == 2)
    }
}

@Suite struct TOMLErrorTests {
    @Test(arguments: [
        ("key value", 1, TOMLError.Kind.expectedEquals),
        ("= 3", 1, .expectedKey),
        ("key =", 1, .expectedValue),
        ("key = foo", 1, .invalidValue),
        ("key = 007", 1, .invalidValue),
        (#"key = "abc"#, 1, .unterminatedString),
        ("key = 'abc", 1, .unterminatedString),
        (#"key = "a\qb""#, 1, .invalidEscape),
        ("key = 3 4", 1, .trailingContent),
        ("[t] x", 1, .trailingContent),
        (#"key = "a" "b""#, 1, .trailingContent),
        ("[t", 1, .invalidTableHeader),
        ("[]", 1, .invalidTableHeader),
        ("[a.b]", 1, .unsupported(.dottedKey)),
        ("key = 99999999999999999999", 1, .numberOutOfRange),
        ("k = {a = 1}", 1, .unsupported(.inlineTable)),
        ("[[t]]", 1, .unsupported(.arrayOfTables)),
        ("a.b = 1", 1, .unsupported(.dottedKey)),
        (#"k = """x""""#, 1, .unsupported(.multilineString)),
        ("k = '''x'''", 1, .unsupported(.multilineString)),
        ("k = 1979-05-27", 1, .unsupported(.datetime)),
        ("k = inf", 1, .unsupported(.specialFloat)),
        ("k = nan", 1, .unsupported(.specialFloat)),
        ("k = -inf", 1, .unsupported(.specialFloat)),
        ("k = 0x10", 1, .unsupported(.radixInteger)),
        ("k = 0o7", 1, .unsupported(.radixInteger)),
        ("k = 0b1", 1, .unsupported(.radixInteger)),
    ])
    func aBadFileIsRejectedWithItsKind(text: String, line: Int, kind: TOMLError.Kind) {
        #expect(failure(text)?.kind == kind)
        #expect(failure(text)?.line == line)
    }

    @Test(arguments: [
        ("ok = 1\n\nkey value", 3, TOMLError.Kind.expectedEquals),
        ("a = 1\n[t]\nb = foo", 3, .invalidValue),
        ("a = 1\r\nb = 2\r\nc = {a = 1}", 3, .unsupported(.inlineTable)),
        ("k = 1\nk = 2", 2, .duplicateKey("k")),
        ("[t]\nk = 1\n\nk = 2", 4, .duplicateKey("k")),
        ("[t]\nx = 1\n[u]\n[t]", 4, .duplicateTable("t")),
    ])
    func theErrorNamesItsLine(text: String, line: Int, kind: TOMLError.Kind) {
        #expect(failure(text)?.line == line)
        #expect(failure(text)?.kind == kind)
    }

    @Test func theFirstErrorInTheFileIsReported() {
        let error = failure("a = 1\nb = foo\nc = 2\nd = [1]\ne\n")
        #expect(error?.line == 2)
        #expect(error?.kind == .invalidValue)
    }
}

// Arrays of strings (issue 14). The error kinds are not pinned, only that the parse fails and on which line.
@Suite struct TOMLArrayTests {
    @Test(arguments: [
        ("a = []", TOMLValue.array([])),
        ("a = [ ]", .array([])),
        (#"a = ["x"]"#, .array([.string("x")])),
        (#"a = ["x", "y"]"#, .array([.string("x"), .string("y")])),
        (#"a = [ "x" ,'y' ]"#, .array([.string("x"), .string("y")])),
        (#"a = ["x",]"#, .array([.string("x")])),
        (#"a = ["x"] # after"#, .array([.string("x")])),
        (##"a = ["x, y", "#z"]"##, .array([.string("x, y"), .string("#z")])),
        ("a = [\n]", .array([])),
        ("a = [\n  \"x\",\n  \"y\",\n]", .array([.string("x"), .string("y")])),
        ("a = [\n  \"x\",\n  \"y\"]", .array([.string("x"), .string("y")])),
        ("a = [\"x\",\n\"y\"\n]", .array([.string("x"), .string("y")])),
        ("a = [\n  # first\n  \"x\", # why\n\n  # between\n  \"y\",\n  # last\n]", .array([.string("x"), .string("y")])),
        ("a = [\r\n  \"x\",\r\n]", .array([.string("x")])),
    ])
    func anArrayIsRead(text: String, expected: TOMLValue) throws {
        #expect(try value(text) == expected)
    }

    @Test func theEntryOfAMultiLineArrayIsOnItsFirstLine() throws {
        let doc = try document("a = [\n\"x\",\n\"y\",\n]\nb = 2\n")
        #expect(rows(doc.root) == [
            Row(key: "a", value: .array([.string("x"), .string("y")]), line: 1),
            Row(key: "b", value: .integer(2), line: 5),
        ])
    }

    @Test func anArrayInATableIsRead() throws {
        let doc = try document("[t]\nk = [\n\"x\",\n]\nj = 1\n")
        #expect(rows(doc.tables[0].entries) == [
            Row(key: "k", value: .array([.string("x")]), line: 2),
            Row(key: "j", value: .integer(1), line: 5),
        ])
    }

    @Test func twoArraysAreRead() throws {
        let doc = try document("a = [\"x\"]\nb = [\"y\"]\n")
        #expect(doc.root.map(\.value) == [.array([.string("x")]), .array([.string("y")])])
    }

    @Test func aDuplicateKeyAfterAMultiLineArrayNamesItsLine() {
        #expect(failure("a = [\n\"x\",\n]\na = 1")?.line == 4)
        #expect(failure("a = [\n\"x\",\n]\na = 1")?.kind == .duplicateKey("a"))
    }

    @Test func aBadValueAfterAMultiLineArrayNamesItsLine() {
        #expect(failure("a = [\n\"x\",\n]\n\nb = foo")?.line == 5)
    }

    @Test(arguments: [
        ("a = [1]", 1),
        ("a = [1.5]", 1),
        ("a = [true]", 1),
        (#"a = ["x", 2]"#, 1),
        ("a = [\n\"x\",\n2,\n]", 3),
        ("a = [\n\"x\",\n  {b = 1},\n]", 3),
        ("a = [[\"x\"]]", 1),
        ("a = [\n\"x\",\n[\"y\"],\n]", 3),
        (#"a = ["x" "y"]"#, 1),
        ("a = [\n\"x\"\n\"y\"\n]", 3),
        (#"a = [,]"#, 1),
        (#"a = ["x",,]"#, 1),
        (#"a = ["x"] y"#, 1),
        ("a = [\n\"x\",\n] y", 3),
        (#"a = ["x]"#, 1),
        ("ok = 1\na = [\"x\" 3]", 2),
    ])
    func aBadArrayIsRejectedOnItsLine(text: String, line: Int) {
        #expect(failure(text)?.line == line)
    }

    @Test(arguments: [
        #"a = ["x""#,
        #"a = ["x","#,
        "a = [\n\"x\",\n",
        "a = [",
    ])
    func anUnterminatedArrayIsRejectedOnTheLineItStarts(text: String) {
        #expect(failure(text)?.line == 1)
    }

    @Test func anUnterminatedArrayAfterOtherLinesNamesItsStartLine() {
        #expect(failure("x = 1\ny = 2\na = [\n\"x\",\n")?.line == 3)
    }
}
