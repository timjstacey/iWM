import Foundation

/// One problem in a config file, on its 1-based line (0 when the file could not be read).
public struct ConfigError: Error, Equatable, Sendable, CustomStringConvertible {
    public enum ValueType: Equatable, Sendable {
        case number, string, boolean, table, array
    }

    public enum Kind: Equatable, Sendable {
        case unknownKey(String)
        case unknownTable(String)
        case wrongType(key: String, expected: ValueType)
        case badBundleID(String)
        case unknownChord(String)
        case unknownAction(String)
        case reservedChord(KeyChord)
        case duplicateChord(KeyChord)
        case noModifier(KeyChord)
        case badColour(String)
        case unknownLayout(String)
        case unknownDragMode(String)
        case outOfRange(key: String, value: Double, range: ClosedRange<Double>)
        case syntax(TOMLError.Kind)
        case readFailed(String)
        case badModifiers(key: String, value: String)
        case modifiersNeedCtrlOrCmd(key: String)
        case modifiersClash(key: String)
    }

    public let line: Int
    public let kind: Kind

    public init(line: Int, kind: Kind) {
        self.line = line
        self.kind = kind
    }

    /// What is wrong, without the line.
    public var message: String {
        switch kind {
        case .unknownKey(let name): return "unknown key \"\(name)\""
        case .unknownTable(let name): return "unknown table \"\(name)\""
        case .wrongType(let key, let expected): return "\"\(key)\" must be a \(expected.name)"
        case .badBundleID(let value): return "\"\(value)\" is not a bundle ID like \"com.apple.TextEdit\""
        case .unknownChord(let name): return "unknown chord \"\(name)\""
        case .unknownAction(let name): return "unknown action \"\(name)\""
        case .reservedChord(let chord): return "\(chord) is reserved for switching Spaces"
        case .duplicateChord(let chord): return "\(chord) is bound twice in one table"
        case .noModifier(let chord): return "\(chord) needs ctrl or cmd in [bindings] (other keys type characters); bare keys are for [resize-bindings]"
        case .unknownLayout(let value): return "layout \"\(value)\" is not \"master-stack\", \"master-deck\" or \"deck\""
        case .unknownDragMode(let value): return "borders.during-drag \"\(value)\" is not \"hide\", \"neighbours\" or \"follow\""
        case .badColour(let value): return "colour \"\(value)\" is not #rrggbb"
        case .outOfRange(let key, let value, let range):
            return "\"\(key)\" is \(Self.number(value)), must be \(Self.number(range.lowerBound)) to \(Self.number(range.upperBound))"
        case .syntax(let kind): return kind.message
        case .readFailed(let message): return "cannot read the file: \(message)"
        case .badModifiers(let key, let value):
            return "\"\(key)\" is \"\(value)\"; use modifier names joined by \"+\": ctrl, opt, shift, cmd, meh, hyper"
        case .modifiersNeedCtrlOrCmd(let key): return "\"\(key)\" needs ctrl or cmd (other keys type characters)"
        case .modifiersClash(let key): return "\"\(key)\" is the same as the other of mod1 and mod2"
        }
    }

    /// `line 12: unknown action "focus-lft"`; just the message when there is no line.
    public var description: String {
        line > 0 ? "line \(line): \(message)" : message
    }

    private static func number(_ value: Double) -> String {
        Int(exactly: value).map(String.init) ?? String(value)
    }
}

extension ConfigError.ValueType {
    fileprivate var name: String {
        switch self {
        case .number: return "number"
        case .string: return "string"
        case .boolean: return "boolean"
        case .table: return "table"
        case .array: return "array"
        }
    }
}

extension TOMLError.Kind {
    fileprivate var message: String {
        switch self {
        case .expectedEquals: return "expected \"=\" after the key"
        case .expectedKey: return "expected a key"
        case .expectedValue: return "expected a value after \"=\""
        case .invalidValue: return "value is not a string, number or true/false"
        case .unterminatedString: return "string is not closed"
        case .unterminatedArray: return "array is not closed"
        case .invalidArray: return "array elements must be quoted strings separated by commas"
        case .invalidEscape: return "invalid escape in string"
        case .trailingContent: return "unexpected text after the value"
        case .invalidTableHeader: return "invalid table header"
        case .duplicateKey(let key): return "key \"\(key)\" is set twice"
        case .duplicateTable(let name): return "table \"\(name)\" appears twice"
        case .numberOutOfRange: return "number is out of range"
        case .unsupported(let feature): return "\(feature.name) is not supported"
        }
    }
}

extension TOMLFeature {
    fileprivate var name: String {
        switch self {
        case .inlineTable: return "inline tables"
        case .arrayOfTables: return "arrays of tables"
        case .dottedKey: return "dotted keys"
        case .multilineString: return "multi-line strings"
        case .datetime: return "dates and times"
        case .specialFloat: return "inf and nan"
        case .radixInteger: return "hex, octal and binary numbers"
        }
    }
}

/// Every problem in one config file, sorted by line.
public struct ConfigErrors: Error, Equatable, Sendable {
    public let errors: [ConfigError]
}

extension Config {
    private static let gapRange: ClosedRange<Double> = 0...64
    private static let widthRange: ClosedRange<Double> = 1...16
    private static let durationRange: ClosedRange<Double> = 50...500
    private static let stackLimitRange: ClosedRange<Double> = 0...99

    /// Reads a config file's text on top of the defaults.
    public static func load(text: String) -> Result<Config, ConfigErrors> {
        switch TOML.parse(text) {
        case .success(let document): return load(from: document)
        case .failure(let error):
            return .failure(ConfigErrors(errors: [ConfigError(line: error.line, kind: .syntax(error.kind))]))
        }
    }

    /// The defaults with whatever the document sets. Any error rejects the whole document.
    public static func load(from document: TOMLDocument) -> Result<Config, ConfigErrors> {
        var loader = ConfigLoader()
        loader.read(document)
        guard loader.errors.isEmpty else {
            let sorted = loader.errors.enumerated().sorted { ($0.element.line, $0.offset) < ($1.element.line, $1.offset) }
            return .failure(ConfigErrors(errors: sorted.map(\.element)))
        }
        return .success(loader.config)
    }

    fileprivate static func range(of key: String) -> ClosedRange<Double> {
        if key == "animation.duration-ms" { return durationRange }
        if key == "stack-limit" { return stackLimitRange }
        return key == "gap" || key.hasPrefix("deck.") || key.hasPrefix("master-deck.") ? gapRange : widthRange
    }
}

private struct ConfigLoader {
    var config = Config.default
    var errors: [ConfigError] = []
    /// The lines of the mod1 and mod2 entries that were read without error.
    private var modLines: [String: Int] = [:]

    mutating func read(_ document: TOMLDocument) {
        for entry in document.root { readRoot(entry) }
        checkModsDiffer()
        (config.bindings, config.resizeBindings) = Config.defaultBindings(mod1: config.mod1, mod2: config.mod2)
        for table in document.tables { readTable(table) }
    }

    private mutating func fail(_ line: Int, _ kind: ConfigError.Kind) {
        errors.append(ConfigError(line: line, kind: kind))
    }

    private mutating func readRoot(_ entry: TOMLEntry) {
        switch entry.key {
        case "gap": if let gap = number(entry, key: "gap") { config.gap = CGFloat(gap) }
        case "layout": if let layout = layoutKind(entry) { config.layout = layout }
        case "stack-limit": if let limit = wholeNumber(entry, key: "stack-limit") { config.stackLimit = limit }
        case "centre-floating": if let centre = bool(entry, key: "centre-floating") { config.centreFloating = centre }
        case "live-resize": if let live = bool(entry, key: "live-resize") { config.liveResize = live }
        case "floating-apps": if let apps = bundleIDs(entry) { config.floatingApps = apps }
        case "mod1": if let mods = modifiers(entry, key: "mod1") { config.mod1 = mods }
        case "mod2": if let mods = modifiers(entry, key: "mod2") { config.mod2 = mods }
        case "borders", "deck", "master-deck", "animation", "bindings", "resize-bindings": fail(entry.line, .wrongType(key: entry.key, expected: .table))
        default: fail(entry.line, .unknownKey(entry.key))
        }
    }

    private mutating func readTable(_ table: TOMLTable) {
        switch table.name {
        case "borders": readBorders(table.entries)
        case "deck": readOffsets(table.entries, table: table.name, into: \.deckOffset)
        case "master-deck": readOffsets(table.entries, table: table.name, into: \.masterDeckOffset)
        case "animation": readAnimation(table.entries)
        case "bindings": if let bindings = bindings(table, .main) { config.bindings = bindings }
        case "resize-bindings": if let bindings = bindings(table, .resize) { config.resizeBindings = bindings }
        case "layout": fail(table.line, .wrongType(key: "layout", expected: .string))
        case "gap": fail(table.line, .wrongType(key: "gap", expected: .number))
        case "stack-limit": fail(table.line, .wrongType(key: "stack-limit", expected: .number))
        case "centre-floating": fail(table.line, .wrongType(key: "centre-floating", expected: .boolean))
        case "live-resize": fail(table.line, .wrongType(key: "live-resize", expected: .boolean))
        case "floating-apps": fail(table.line, .wrongType(key: "floating-apps", expected: .array))
        default: fail(table.line, .unknownTable(table.name))
        }
    }

    // MARK: Layout

    /// The entry's layout name.
    private mutating func layoutKind(_ entry: TOMLEntry) -> LayoutKind? {
        guard case .string(let text) = entry.value else {
            fail(entry.line, .wrongType(key: "layout", expected: .string))
            return nil
        }
        switch text {
        case "master-stack": return .masterStack
        case "master-deck": return .masterDeck
        case "deck": return .deck
        default:
            fail(entry.line, .unknownLayout(text))
            return nil
        }
    }

    /// A deck table's `offset-x` and `offset-y`.
    private mutating func readOffsets(_ entries: [TOMLEntry], table: String, into offset: WritableKeyPath<Config, CGSize>) {
        for entry in entries {
            let key = "\(table).\(entry.key)"
            switch entry.key {
            case "offset-x": if let x = number(entry, key: key) { config[keyPath: offset].width = CGFloat(x) }
            case "offset-y": if let y = number(entry, key: key) { config[keyPath: offset].height = CGFloat(y) }
            default: fail(entry.line, .unknownKey(key))
            }
        }
    }

    private mutating func readAnimation(_ entries: [TOMLEntry]) {
        for entry in entries {
            let key = "animation.\(entry.key)"
            switch entry.key {
            case "enabled": if let enabled = bool(entry, key: key) { config.animation.enabled = enabled }
            case "duration-ms": if let duration = wholeNumber(entry, key: key) { config.animation.durationMs = duration }
            default: fail(entry.line, .unknownKey(key))
            }
        }
    }

    /// The entry's number in the key's range, which must have no fraction.
    private mutating func wholeNumber(_ entry: TOMLEntry, key: String) -> Int? {
        guard let value = number(entry, key: key) else { return nil }
        guard let whole = Int(exactly: value) else {
            fail(entry.line, .outOfRange(key: key, value: value, range: Config.range(of: key)))
            return nil
        }
        return whole
    }

    // MARK: Floating apps

    /// The entry's bundle IDs; nil when it is not an array or any element is not a bundle ID.
    private mutating func bundleIDs(_ entry: TOMLEntry) -> Set<String>? {
        guard case .array(let elements) = entry.value else {
            fail(entry.line, .wrongType(key: "floating-apps", expected: .array))
            return nil
        }
        var ids: Set<String> = []
        let before = errors.count
        for (element, line) in zip(elements, entry.elementLines) {
            guard case .string(let id) = element, Self.isBundleID(id) else {
                if case .string(let id) = element { fail(line, .badBundleID(id)) }
                continue
            }
            ids.insert(id)
        }
        return errors.count == before ? ids : nil
    }

    /// Two or more parts of letters, digits, "-" and "_", separated by single dots.
    private static func isBundleID(_ id: String) -> Bool {
        let parts = id.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count >= 2 && parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        }
    }

    // MARK: Modifiers

    /// The entry's modifier list, which must include ctrl or cmd.
    private mutating func modifiers(_ entry: TOMLEntry, key: String) -> Modifiers? {
        guard case .string(let text) = entry.value else {
            fail(entry.line, .wrongType(key: key, expected: .string))
            return nil
        }
        var modifiers: Modifiers = []
        for part in text.lowercased().split(separator: "+", omittingEmptySubsequences: false) {
            guard let parsed = KeyChord.modifiers(named: String(part)) else {
                fail(entry.line, .badModifiers(key: key, value: text))
                return nil
            }
            modifiers.formUnion(parsed)
        }
        guard !modifiers.isDisjoint(with: [.control, .command]) else {
            fail(entry.line, .modifiersNeedCtrlOrCmd(key: key))
            return nil
        }
        modLines[key] = entry.line
        return modifiers
    }

    /// mod1 and mod2 must differ: the clash is on the later of the two lines set in the file.
    private mutating func checkModsDiffer() {
        guard config.mod1 == config.mod2, let last = modLines.max(by: { $0.value < $1.value }) else { return }
        fail(last.value, .modifiersClash(key: last.key))
    }

    // MARK: Numbers and colours

    /// The entry's true or false.
    private mutating func bool(_ entry: TOMLEntry, key: String) -> Bool? {
        guard case .boolean(let value) = entry.value else {
            fail(entry.line, .wrongType(key: key, expected: .boolean))
            return nil
        }
        return value
    }

    /// The entry's number (an integer counts), checked against the key's range.
    private mutating func number(_ entry: TOMLEntry, key: String) -> Double? {
        let value: Double
        switch entry.value {
        case .integer(let integer): value = Double(integer)
        case .float(let float): value = float
        default:
            fail(entry.line, .wrongType(key: key, expected: .number))
            return nil
        }
        let range = Config.range(of: key)
        guard range.contains(value) else {
            fail(entry.line, .outOfRange(key: key, value: value, range: range))
            return nil
        }
        return value
    }

    private mutating func colour(_ entry: TOMLEntry, key: String) -> Colour? {
        guard case .string(let text) = entry.value else {
            fail(entry.line, .wrongType(key: key, expected: .string))
            return nil
        }
        guard let colour = Colour(hex: text) else {
            fail(entry.line, .badColour(text))
            return nil
        }
        return colour
    }

    /// The entry's border mode during a drag.
    private mutating func dragMode(_ entry: TOMLEntry) -> BorderDragMode? {
        guard case .string(let text) = entry.value else {
            fail(entry.line, .wrongType(key: "borders.during-drag", expected: .string))
            return nil
        }
        switch text {
        case "hide": return .hide
        case "neighbours": return .neighbours
        case "follow": return .follow
        default:
            fail(entry.line, .unknownDragMode(text))
            return nil
        }
    }

    private mutating func readBorders(_ entries: [TOMLEntry]) {
        for entry in entries {
            let key = "borders.\(entry.key)"
            switch entry.key {
            case "width": if let width = number(entry, key: key) { config.borders.width = CGFloat(width) }
            case "active": if let colour = colour(entry, key: key) { config.borders.active = colour }
            case "inactive": if let colour = colour(entry, key: key) { config.borders.inactive = colour }
            case "resize": if let colour = colour(entry, key: key) { config.borders.resize = colour }
            case "during-drag": if let mode = dragMode(entry) { config.borders.duringDrag = mode }
            default: fail(entry.line, .unknownKey(key))
            }
        }
    }

    // MARK: Bindings

    /// The table's bindings in file order, or nil when any entry or the table as a whole is wrong.
    private mutating func bindings(_ table: TOMLTable, _ kind: BindingTable) -> [Binding]? {
        var read: [(binding: Binding, line: Int)] = []
        let before = errors.count
        for entry in table.entries {
            guard let binding = binding(entry, in: table.name, kind: kind) else { continue }
            read.append((binding, entry.line))
        }
        for problem in Bindings.problems(in: read.map(\.binding), table: kind, mod1: config.mod1) {
            fail(line(of: problem, in: read.map { ($0.binding.chord, $0.line) }), problemKind(problem))
        }
        return errors.count == before ? read.map(\.binding) : nil
    }

    private mutating func binding(_ entry: TOMLEntry, in table: String, kind: BindingTable) -> Binding? {
        let chord = KeyChord(name: entry.key, mod1: config.mod1, mod2: config.mod2)
        if chord == nil { fail(entry.line, .unknownChord(entry.key)) }
        guard case .string(let name) = entry.value else {
            fail(entry.line, .wrongType(key: "\(table).\(entry.key)", expected: .string))
            return nil
        }
        let action = Action(name: name)
        if action == nil { fail(entry.line, .unknownAction(name)) }
        guard let chord, let action else { return nil }
        if kind == .main, chord.modifiers.isDisjoint(with: [.control, .command]) {
            fail(entry.line, .noModifier(chord))
            return nil
        }
        return Binding(chord, action)
    }

    private func problemKind(_ problem: BindingProblem) -> ConfigError.Kind {
        switch problem {
        case .reserved(let chord, _): return .reservedChord(chord)
        case .duplicate(let chord, _): return .duplicateChord(chord)
        }
    }

    /// A reserved chord is reported on its first line, a duplicate on its second.
    private func line(of problem: BindingProblem, in chords: [(KeyChord, Int)]) -> Int {
        let occurrence: Int
        let chord: KeyChord
        switch problem {
        case .reserved(let found, _): (chord, occurrence) = (found, 0)
        case .duplicate(let found, _): (chord, occurrence) = (found, 1)
        }
        return chords.filter { $0.0 == chord }.dropFirst(occurrence).first?.1 ?? 0
    }
}
