import Foundation

/// A value of the TOML subset iWM reads.
public enum TOMLValue: Equatable, Sendable {
    case string(String)
    case integer(Int)
    case float(Double)
    case boolean(Bool)
    /// Strings only.
    case array([TOMLValue])
}

/// One `key = value` entry. `line` is its first line.
public struct TOMLEntry: Equatable, Sendable {
    public let key: String
    public let value: TOMLValue
    public let line: Int
    /// For an array, the line of each element.
    public let elementLines: [Int]

    init(key: String, value: TOMLValue, line: Int, elementLines: [Int] = []) {
        self.key = key
        self.value = value
        self.line = line
        self.elementLines = elementLines
    }
}

/// A `[table]` header and the entries under it, in file order.
public struct TOMLTable: Equatable, Sendable {
    public let name: String
    public let line: Int
    public internal(set) var entries: [TOMLEntry]
}

/// The root entries (before the first header) and the tables, in file order.
public struct TOMLDocument: Equatable, Sendable {
    public internal(set) var root: [TOMLEntry] = []
    public internal(set) var tables: [TOMLTable] = []
}

/// Valid TOML that the subset does not read.
public enum TOMLFeature: Hashable, Sendable {
    case inlineTable, arrayOfTables, dottedKey, multilineString, datetime, specialFloat, radixInteger
}

/// The first error of a parse, with its 1-based line.
public struct TOMLError: Error, Equatable, Sendable {
    public enum Kind: Error, Equatable, Sendable {
        case expectedEquals
        case expectedKey
        case expectedValue
        /// Not a string, number or boolean.
        case invalidValue
        case unterminatedString
        /// No closing `]`.
        case unterminatedArray
        /// A non-string element, a nested array, or a missing or doubled comma.
        case invalidArray
        case invalidEscape
        /// Anything but a comment after a value or header.
        case trailingContent
        case invalidTableHeader
        case duplicateKey(String)
        case duplicateTable(String)
        case numberOutOfRange
        case unsupported(TOMLFeature)
    }

    public let line: Int
    public let kind: Kind
}

/// A small line-based reader for the TOML subset the config file uses: comments, one level of
/// `[table]`, `key = value` with string, integer, float and boolean values, and arrays of strings.
public enum TOML {
    public static func parse(_ text: String) -> Result<TOMLDocument, TOMLError> {
        var document = TOMLDocument()
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var index = 0
        while index < lines.count {
            do {
                var scanner = LineScanner(Array(lines[index]))
                try read(&scanner, lines: lines, index: &index, into: &document)
            } catch let error as TOMLError {
                return .failure(error)
            } catch let kind as TOMLError.Kind {
                return .failure(TOMLError(line: index + 1, kind: kind))
            } catch {
                return .failure(TOMLError(line: index + 1, kind: .invalidValue))
            }
            index += 1
        }
        return .success(document)
    }

    /// Reads the entry or header that starts on line `index`; a multi-line array leaves `index` on its last line.
    private static func read(
        _ scanner: inout LineScanner, lines: [Substring], index: inout Int, into document: inout TOMLDocument
    ) throws {
        let line = index + 1
        scanner.skipSpaces()
        guard let first = scanner.peek, first != "#" else { return }
        if first == "[" {
            let name = try scanner.tableName()
            guard !document.tables.contains(where: { $0.name == name }) else { throw TOMLError.Kind.duplicateTable(name) }
            document.tables.append(TOMLTable(name: name, line: line, entries: []))
            return
        }
        let key = try scanner.key()
        let entry = try entry(key: key, line: line, scanner: &scanner, lines: lines, index: &index)
        guard let last = document.tables.indices.last else {
            try append(entry, to: &document.root)
            return
        }
        try append(entry, to: &document.tables[last].entries)
    }

    private static func entry(
        key: String, line: Int, scanner: inout LineScanner, lines: [Substring], index: inout Int
    ) throws -> TOMLEntry {
        guard try scanner.valueStart() == "[" else {
            return TOMLEntry(key: key, value: try scanner.value(), line: line)
        }
        let array = try readArray(&scanner, lines: lines, index: &index)
        return TOMLEntry(key: key, value: .array(array.elements), line: line, elementLines: array.lines)
    }

    /// The elements of the array that opens at the scanner, which may run over several lines.
    private static func readArray(
        _ scanner: inout LineScanner, lines: [Substring], index: inout Int
    ) throws -> (elements: [TOMLValue], lines: [Int]) {
        let startLine = index + 1
        var found: (elements: [TOMLValue], lines: [Int]) = ([], [])
        var needsComma = false
        scanner.skipOne()
        while true {
            scanner.skipSpaces()
            guard scanner.peek != nil, scanner.peek != "#" else {
                index += 1
                guard index < lines.count else { throw TOMLError(line: startLine, kind: .unterminatedArray) }
                scanner = LineScanner(Array(lines[index]))
                continue
            }
            do {
                switch try scanner.arrayItem(needsComma: needsComma) {
                case .comma: needsComma = false
                case .element(let value):
                    found.elements.append(value)
                    found.lines.append(index + 1)
                    needsComma = true
                case .close:
                    try scanner.finish()
                    return found
                }
            } catch let kind as TOMLError.Kind {
                throw TOMLError(line: index + 1, kind: kind)
            }
        }
    }

    private static func append(_ entry: TOMLEntry, to entries: inout [TOMLEntry]) throws {
        guard !entries.contains(where: { $0.key == entry.key }) else {
            throw TOMLError(line: entry.line, kind: .duplicateKey(entry.key))
        }
        entries.append(entry)
    }
}

/// A cursor over one line.
private struct LineScanner {
    private let characters: [Character]
    private var index = 0

    init(_ characters: [Character]) { self.characters = characters }

    var peek: Character? { index < characters.count ? characters[index] : nil }

    private func peek(at offset: Int) -> Character? {
        index + offset < characters.count ? characters[index + offset] : nil
    }

    mutating func skipSpaces() {
        while let character = peek, character == " " || character == "\t" { index += 1 }
    }

    mutating func skipOne() { index += 1 }

    /// Nothing but a comment may follow.
    mutating func finish() throws {
        skipSpaces()
        guard let character = peek, character != "#" else { return }
        throw TOMLError.Kind.trailingContent
    }

    // MARK: Headers and keys

    /// `[name]`, with the name bare or quoted.
    mutating func tableName() throws -> String {
        index += 1
        if peek == "[" { throw TOMLError.Kind.unsupported(.arrayOfTables) }
        skipSpaces()
        let name = try keyText(onMissing: .invalidTableHeader)
        skipSpaces()
        if peek == "." { throw TOMLError.Kind.unsupported(.dottedKey) }
        guard peek == "]" else { throw TOMLError.Kind.invalidTableHeader }
        index += 1
        try finish()
        return name
    }

    mutating func key() throws -> String {
        let key = try keyText(onMissing: .expectedKey)
        skipSpaces()
        if peek == "." { throw TOMLError.Kind.unsupported(.dottedKey) }
        return key
    }

    private mutating func keyText(onMissing missing: TOMLError.Kind) throws -> String {
        if let quote = peek, quote == "\"" || quote == "'" { return try quoted() }
        let start = index
        while let character = peek, Self.isBareKey(character) { index += 1 }
        guard index > start else { throw missing }
        return String(characters[start..<index])
    }

    private static func isBareKey(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber || character == "_" || character == "-")
    }

    // MARK: Values

    /// `=`, then the first character of the value.
    mutating func valueStart() throws -> Character {
        guard peek == "=" else { throw TOMLError.Kind.expectedEquals }
        index += 1
        skipSpaces()
        guard let first = peek, first != "#" else { throw TOMLError.Kind.expectedValue }
        return first
    }

    /// A scalar value, then the end of the line.
    mutating func value() throws -> TOMLValue {
        let value = try value(startingWith: characters[index])
        try finish()
        return value
    }

    enum ArrayItem { case element(TOMLValue), comma, close }

    /// The next token inside an array: a string, a comma or the closing bracket.
    mutating func arrayItem(needsComma: Bool) throws -> ArrayItem {
        let first = characters[index]
        if first == "]" {
            index += 1
            return .close
        }
        if first == "," {
            guard needsComma else { throw TOMLError.Kind.invalidArray }
            index += 1
            return .comma
        }
        guard !needsComma else { throw TOMLError.Kind.invalidArray }
        if first == "{" { throw TOMLError.Kind.unsupported(.inlineTable) }
        guard first == "\"" || first == "'" else { throw TOMLError.Kind.invalidArray }
        return .element(try value(startingWith: first))
    }

    private mutating func value(startingWith first: Character) throws -> TOMLValue {
        if first == "\"" || first == "'" {
            if peek(at: 1) == first, peek(at: 2) == first { throw TOMLError.Kind.unsupported(.multilineString) }
            return .string(try quoted())
        }
        if first == "{" { throw TOMLError.Kind.unsupported(.inlineTable) }
        let start = index
        while let character = peek, character != " ", character != "\t", character != "#" { index += 1 }
        return try Self.scalar(String(characters[start..<index]))
    }

    /// A basic (`"…"`, with escapes) or literal (`'…'`) string.
    private mutating func quoted() throws -> String {
        let quote = characters[index]
        index += 1
        var result = ""
        while let character = peek {
            index += 1
            if character == quote { return result }
            guard character == "\\", quote == "\"" else {
                result.append(character)
                continue
            }
            result.append(try escape())
        }
        throw TOMLError.Kind.unterminatedString
    }

    private mutating func escape() throws -> Character {
        guard let character = peek else { throw TOMLError.Kind.unterminatedString }
        index += 1
        switch character {
        case "\"": return "\""
        case "\\": return "\\"
        case "n": return "\n"
        case "t": return "\t"
        case "u": return try unicodeEscape()
        default: throw TOMLError.Kind.invalidEscape
        }
    }

    private mutating func unicodeEscape() throws -> Character {
        let digits = characters[index...].prefix(4)
        guard digits.count == 4, let code = UInt32(String(digits), radix: 16), let scalar = Unicode.Scalar(code) else {
            throw TOMLError.Kind.invalidEscape
        }
        index += 4
        return Character(scalar)
    }

    // MARK: Scalars

    private static func scalar(_ token: String) throws -> TOMLValue {
        if token == "true" { return .boolean(true) }
        if token == "false" { return .boolean(false) }
        if let feature = unsupportedFeature(token) { throw TOMLError.Kind.unsupported(feature) }
        if isInteger(token) { return try integer(token) }
        if isFloat(token) { return try float(token) }
        throw TOMLError.Kind.invalidValue
    }

    private static func unsupportedFeature(_ token: String) -> TOMLFeature? {
        let unsigned = token.drop { $0 == "+" || $0 == "-" }
        if unsigned == "inf" || unsigned == "nan" { return .specialFloat }
        if ["0x", "0o", "0b"].contains(where: { token.hasPrefix($0) }) { return .radixInteger }
        let digits = Array(token.prefix(5))
        let isDate = digits.count == 5 && digits[0...3].allSatisfy(\.isASCIIDigit) && digits[4] == "-"
        let isTime = digits.count >= 3 && digits[0...1].allSatisfy(\.isASCIIDigit) && digits[2] == ":"
        return isDate || isTime ? .datetime : nil
    }

    /// Digits with single underscores between digits and no leading zero, after an optional sign.
    private static func isDigits(_ text: Substring, allowLeadingZeros: Bool = false) -> Bool {
        let characters = Array(text)
        guard let first = characters.first, first.isASCIIDigit, characters.last?.isASCIIDigit == true else { return false }
        if first == "0", characters.count > 1, !allowLeadingZeros { return false }
        for (index, character) in characters.enumerated() {
            if character.isASCIIDigit { continue }
            guard character == "_", characters[index - 1].isASCIIDigit, characters[index + 1].isASCIIDigit else { return false }
        }
        return true
    }

    private static func unsigned(_ token: String) -> Substring {
        token.first == "+" || token.first == "-" ? token.dropFirst() : Substring(token)
    }

    private static func isInteger(_ token: String) -> Bool {
        isDigits(unsigned(token))
    }

    private static func integer(_ token: String) throws -> TOMLValue {
        guard let value = Int(token.replacingOccurrences(of: "_", with: "")) else { throw TOMLError.Kind.numberOutOfRange }
        return .integer(value)
    }

    /// Integer part, then a fraction and/or an exponent.
    private static func isFloat(_ token: String) -> Bool {
        let body = unsigned(token)
        let mantissaEnd = body.firstIndex { $0 == "e" || $0 == "E" } ?? body.endIndex
        let mantissa = body[..<mantissaEnd]
        let exponent = body[mantissaEnd...].dropFirst()
        let parts = mantissa.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, isDigits(parts[0]) else { return false }
        if parts.count == 2, !isDigits(parts[1], allowLeadingZeros: true) { return false }
        if mantissaEnd == body.endIndex { return parts.count == 2 }
        return isDigits(unsigned(String(exponent)), allowLeadingZeros: true)
    }

    private static func float(_ token: String) throws -> TOMLValue {
        guard let value = Double(token.replacingOccurrences(of: "_", with: "")), value.isFinite else {
            throw TOMLError.Kind.numberOutOfRange
        }
        return .float(value)
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
