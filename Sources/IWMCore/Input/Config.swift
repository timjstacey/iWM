import Foundation
import CoreGraphics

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

/// What a border does while a mouse button is down and its window moves.
public enum BorderDragMode: Equatable, Sendable {
    /// Every border that moves hides until the drop.
    case hide
    /// Windows that follow a live-resize edge keep their borders; the dragged window's hides.
    case neighbours
    /// Every border follows, the dragged window's trailing slightly behind it.
    case follow
}

/// Focus border colours.
public struct BorderTheme: Equatable, Sendable {
    public var active: Colour
    public var inactive: Colour
    /// The active border while resize mode is on.
    public var resize: Colour
    /// Ring thickness in points.
    public var width: CGFloat
    /// What borders do while a window is dragged.
    public var duringDrag: BorderDragMode

    public init(active: Colour, inactive: Colour, resize: Colour, width: CGFloat, duringDrag: BorderDragMode = .follow) {
        self.active = active
        self.inactive = inactive
        self.resize = resize
        self.width = width
        self.duringDrag = duringDrag
    }
}

/// Optional animation of tile writes.
public struct AnimationConfig: Equatable, Sendable {
    /// Animate tile writes; never while Reduce Motion is on.
    public var enabled: Bool
    /// Milliseconds from start to final frame.
    public var durationMs: Int

    public init(enabled: Bool = false, durationMs: Int = 120) {
        self.enabled = enabled
        self.durationMs = durationMs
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

/// The binding tables, the border theme, the gap and the two named modifiers.
public struct Config: Equatable, Sendable {
    public var bindings: [Binding]
    /// Laid over `bindings` while resize mode is on.
    public var resizeBindings: [Binding]
    public var borders: BorderTheme
    /// Points between windows and at the visible frame's edges.
    public var gap: CGFloat
    /// The layout of a Space iWM sees for the first time.
    public var layout: LayoutKind
    /// Points each window of the full deck behind the front one is shifted up and left.
    public var deckOffset: CGSize
    /// As `deckOffset`, for the deck of the master-deck layout.
    public var masterDeckOffset: CGSize
    /// The most stack windows before master-stack becomes master-deck; 0 is no limit.
    public var stackLimit: Int
    /// Centre a window on its display when it first floats.
    public var centreFloating: Bool
    /// Neighbouring windows follow a shared edge while the user drags it.
    public var liveResize: Bool
    /// Optional animation of tile writes.
    public var animation: AnimationConfig
    /// Bundle IDs of the apps whose windows always float, as written in the config.
    public var floatingApps: Set<String>
    /// The modifiers behind the `mod1` chord name and the default focus, resize and Space chords.
    public var mod1: Modifiers
    /// The modifiers behind the `mod2` chord name and the default move and send-to-desktop chords.
    public var mod2: Modifiers

    public init(
        bindings: [Binding], resizeBindings: [Binding], borders: BorderTheme, gap: CGFloat,
        layout: LayoutKind = .masterStack, deckOffset: CGSize = .zero, centreFloating: Bool = true, liveResize: Bool = true, animation: AnimationConfig = AnimationConfig(), floatingApps: Set<String> = Admission.knownFloatingApps,
        mod1: Modifiers = .meh, mod2: Modifiers = .hyper,
        masterDeckOffset: CGSize = CGSize(width: 0, height: 30), stackLimit: Int = 0
    ) {
        self.bindings = bindings
        self.resizeBindings = resizeBindings
        self.borders = borders
        self.gap = gap
        self.layout = layout
        self.deckOffset = deckOffset
        self.masterDeckOffset = masterDeckOffset
        self.stackLimit = stackLimit
        self.centreFloating = centreFloating
        self.liveResize = liveResize
        self.animation = animation
        self.floatingApps = floatingApps
        self.mod1 = mod1
        self.mod2 = mod2
    }

    /// The default binding tables on the given modifiers.
    static func defaultBindings(mod1: Modifiers, mod2: Modifiers) -> (main: [Binding], resize: [Binding]) {
        func chord(_ key: UInt16, _ modifiers: Modifiers) -> KeyChord { KeyChord(key, modifiers) }
        let main = [
            Binding(chord(KeyCode.h, mod1), .focus(.left)), Binding(chord(KeyCode.j, mod1), .focus(.down)),
            Binding(chord(KeyCode.k, mod1), .focus(.up)), Binding(chord(KeyCode.l, mod1), .focus(.right)),
            Binding(chord(KeyCode.h, mod2), .move(.left)), Binding(chord(KeyCode.j, mod2), .move(.down)),
            Binding(chord(KeyCode.k, mod2), .move(.up)), Binding(chord(KeyCode.l, mod2), .move(.right)),
            Binding(chord(KeyCode.f, mod1), .toggleFullScreen), Binding(chord(KeyCode.d, mod1), .cycleLayout),
            Binding(chord(KeyCode.t, mod1), .toggleFloat), Binding(chord(KeyCode.r, mod1), .toggleResizeMode),
            Binding(chord(KeyCode.n, mod1), .focusNext), Binding(chord(KeyCode.p, mod1), .focusPrevious),
            Binding(chord(KeyCode.n, mod2), .moveNext), Binding(chord(KeyCode.p, mod2), .movePrevious),
        ] + (1...9).map { Binding(chord(KeyCode.digits[$0 - 1], mod2), .sendToDesktop($0)) }
        let resize = [
            Binding(chord(KeyCode.h, mod1), .resize(.left)), Binding(chord(KeyCode.j, mod1), .resize(.down)),
            Binding(chord(KeyCode.k, mod1), .resize(.up)), Binding(chord(KeyCode.l, mod1), .resize(.right)),
            Binding(chord(KeyCode.r, mod1), .toggleResizeMode), Binding(chord(KeyCode.escape, []), .exitResizeMode),
        ]
        return (main, resize)
    }

    public static let `default` = defaultConfig(mod1: .meh, mod2: .hyper)

    /// The defaults with `mod1` and `mod2` set: the binding tables move with them.
    public static func defaultConfig(mod1: Modifiers, mod2: Modifiers) -> Config {
        let tables = defaultBindings(mod1: mod1, mod2: mod2)
        return Config(
            bindings: tables.main, resizeBindings: tables.resize,
            borders: BorderTheme(
                active: Colour(r: 0xfa, g: 0xb3, b: 0x87), inactive: Colour(r: 0x18, g: 0x18, b: 0x25),
                resize: Colour(r: 0xf3, g: 0x8b, b: 0xa8), width: 2),
            gap: 10, mod1: mod1, mod2: mod2)
    }

    /// The chords in force: the main table, with the resize table laid over it in resize mode.
    public func activeBindings(resizeMode: Bool) -> [KeyChord: Action] {
        let tables = resizeMode ? bindings + resizeBindings : bindings
        return Dictionary(tables.map { ($0.chord, $0.action) }) { _, later in later }
    }

    /// Reserved and duplicate chords, each table checked on its own, in order of first appearance
    /// (main table first).
    public var problems: [BindingProblem] {
        Bindings.problems(in: bindings, table: .main, mod1: mod1)
            + Bindings.problems(in: resizeBindings, table: .resize, mod1: mod1)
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
