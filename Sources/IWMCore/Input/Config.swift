import Foundation

/// An sRGB colour, one byte per channel.
public struct Colour: Hashable, Sendable {
    public let r: UInt8
    public let g: UInt8
    public let b: UInt8

    public init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// Reads `#rrggbb`, in either case.
    public init?(hex: String) {
        let digits = hex.dropFirst()
        guard hex.hasPrefix("#"), digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16)
        else { return nil }
        self.init(r: UInt8(value >> 16), g: UInt8((value >> 8) & 0xFF), b: UInt8(value & 0xFF))
    }

    /// `#rrggbb`, lower case.
    public var hex: String {
        String(format: "#%02x%02x%02x", r, g, b)
    }
}

/// Focus border colours.
public struct BorderTheme: Equatable, Sendable {
    public var active: Colour
    public var inactive: Colour
    /// The active border while resize mode is on.
    public var resize: Colour
    /// Ring thickness in points.
    public var width: CGFloat

    public init(active: Colour, inactive: Colour, resize: Colour, width: CGFloat) {
        self.active = active
        self.inactive = inactive
        self.resize = resize
        self.width = width
    }
}

/// The two binding tables of a `Config`.
public enum BindingTable: Hashable, Sendable {
    case main, resize
}

/// Why a binding table is not acceptable.
public enum BindingProblem: Hashable, Sendable {
    case reserved(KeyChord, BindingTable)
    case duplicate(KeyChord, BindingTable)
}

/// The binding tables, the border theme and the gap.
public struct Config: Equatable, Sendable {
    public var bindings: [Binding]
    /// Laid over `bindings` while resize mode is on.
    public var resizeBindings: [Binding]
    public var borders: BorderTheme
    /// Points between windows and at the visible frame's edges.
    public var gap: CGFloat

    public init(bindings: [Binding], resizeBindings: [Binding], borders: BorderTheme, gap: CGFloat) {
        self.bindings = bindings
        self.resizeBindings = resizeBindings
        self.borders = borders
        self.gap = gap
    }

    private static func chord(_ key: UInt16, _ modifiers: Modifiers = .meh) -> KeyChord { KeyChord(key, modifiers) }

    public static let `default` = Config(
        bindings: [
            Binding(chord(KeyCode.h), .focus(.left)), Binding(chord(KeyCode.j), .focus(.down)),
            Binding(chord(KeyCode.k), .focus(.up)), Binding(chord(KeyCode.l), .focus(.right)),
            Binding(chord(KeyCode.h, .hyper), .move(.left)), Binding(chord(KeyCode.j, .hyper), .move(.down)),
            Binding(chord(KeyCode.k, .hyper), .move(.up)), Binding(chord(KeyCode.l, .hyper), .move(.right)),
            Binding(chord(KeyCode.f), .toggleFullScreen), Binding(chord(KeyCode.t), .toggleFloat),
            Binding(chord(KeyCode.r), .toggleResizeMode),
        ] + (1...9).map { Binding(chord(KeyCode.digits[$0 - 1], .hyper), .sendToDesktop($0)) },
        resizeBindings: [
            Binding(chord(KeyCode.h), .resize(.left)), Binding(chord(KeyCode.j), .resize(.down)),
            Binding(chord(KeyCode.k), .resize(.up)), Binding(chord(KeyCode.l), .resize(.right)),
            Binding(chord(KeyCode.r), .toggleResizeMode), Binding(chord(KeyCode.escape, []), .exitResizeMode),
        ],
        borders: BorderTheme(
            active: Colour(r: 0xfa, g: 0xb3, b: 0x87), inactive: Colour(r: 0x18, g: 0x18, b: 0x25),
            resize: Colour(r: 0xf3, g: 0x8b, b: 0xa8), width: 4),
        gap: 10)

    /// The chords in force: the main table, with the resize table laid over it in resize mode.
    public func activeBindings(resizeMode: Bool) -> [KeyChord: Action] {
        let tables = resizeMode ? bindings + resizeBindings : bindings
        return Dictionary(tables.map { ($0.chord, $0.action) }) { _, later in later }
    }

    /// Reserved and duplicate chords, each table checked on its own, in order of first appearance
    /// (main table first).
    public var problems: [BindingProblem] {
        Bindings.problems(in: bindings, table: .main) + Bindings.problems(in: resizeBindings, table: .resize)
    }
}

extension BindingProblem {
    /// The table the problem was found in.
    public var table: BindingTable {
        switch self {
        case .reserved(_, let table), .duplicate(_, let table): return table
        }
    }
}
