import Foundation

/// Modifier keys of a hotkey chord.
public struct Modifiers: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let control = Modifiers(rawValue: 1 << 0)
    public static let option = Modifiers(rawValue: 1 << 1)
    public static let shift = Modifiers(rawValue: 1 << 2)
    public static let command = Modifiers(rawValue: 1 << 3)

    public static let meh: Modifiers = [.control, .option, .shift]
    public static let hyper: Modifiers = meh.union(.command)
}

/// Virtual key codes (ANSI layout).
public enum KeyCode {
    public static let h: UInt16 = 0x04
    public static let j: UInt16 = 0x26
    public static let k: UInt16 = 0x28
    public static let l: UInt16 = 0x25
    public static let n: UInt16 = 0x2D
    public static let p: UInt16 = 0x23
    public static let d: UInt16 = 0x02
    public static let f: UInt16 = 0x03
    public static let r: UInt16 = 0x0F
    public static let t: UInt16 = 0x11
    public static let escape: UInt16 = 0x35
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    /// Keys 1 through 9, in order.
    public static let digits: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
}

/// Key names for config files: the letters, the digits 1 to 9 and the named keys (ANSI layout).
private let keyNames: [String: UInt16] = [
    "a": 0x00, "b": 0x0B, "c": 0x08, "d": KeyCode.d, "e": 0x0E, "f": KeyCode.f, "g": 0x05, "h": KeyCode.h,
    "i": 0x22, "j": KeyCode.j, "k": KeyCode.k, "l": KeyCode.l, "m": 0x2E, "n": KeyCode.n, "o": 0x1F, "p": KeyCode.p,
    "q": 0x0C, "r": KeyCode.r, "s": 0x01, "t": KeyCode.t, "u": 0x20, "v": 0x09, "w": 0x0D, "x": 0x07,
    "y": 0x10, "z": 0x06, "left": KeyCode.leftArrow, "right": KeyCode.rightArrow, "escape": KeyCode.escape,
].merging(zip(KeyCode.digits.indices.map { String($0 + 1) }, KeyCode.digits)) { first, _ in first }

/// Modifier names for config files, in the order they are written.
private let modifierNames: [(Modifiers, String)] = [
    (.control, "ctrl"), (.option, "opt"), (.shift, "shift"), (.command, "cmd"),
]

/// A key plus modifiers.
public struct KeyChord: Hashable, Sendable, CustomStringConvertible {
    public let key: UInt16
    public let modifiers: Modifiers

    public init(_ key: UInt16, _ modifiers: Modifiers) {
        self.key = key
        self.modifiers = modifiers
    }

    /// Parses a lower- or mixed-case name such as `meh+h`, `hyper+j`, `escape` or `ctrl+opt+x`.
    /// `mod1` and `mod2` stand for the given modifier sets.
    public init?(name: String, mod1: Modifiers = .meh, mod2: Modifiers = .hyper) {
        var parts = name.lowercased().split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        guard let key = parts.popLast().flatMap({ keyNames[$0] }) else { return nil }
        var modifiers: Modifiers = []
        for part in parts {
            guard let parsed = Self.modifiers(named: part, mod1: mod1, mod2: mod2) else { return nil }
            modifiers.formUnion(parsed)
        }
        self.init(key, modifiers)
    }

    /// The lower-case name `init(name:)` reads, such as `meh+h` or `ctrl+opt+x`.
    public var name: String {
        let keyText = keyNames.first { $0.value == key }?.key ?? "key\(key)"
        guard !modifiers.isEmpty else { return keyText }
        return modifierName(meh: "meh", hyper: "hyper", parts: modifierNames.map { $0.1 }) + "+" + keyText
    }

    public var description: String {
        modifierName(meh: "Meh", hyper: "Hyper", parts: ["Ctrl", "Opt", "Shift", "Cmd"]) + "+" + keyName
    }

    /// The modifiers a name stands for: meh, hyper, one key, or `mod1` / `mod2` when they are given.
    static func modifiers(named name: String, mod1: Modifiers? = nil, mod2: Modifiers? = nil) -> Modifiers? {
        if name == "mod1" { return mod1 }
        if name == "mod2" { return mod2 }
        if name == "meh" { return .meh }
        if name == "hyper" { return .hyper }
        return modifierNames.first { $0.1 == name }?.0
    }

    private func modifierName(meh: String, hyper: String, parts: [String]) -> String {
        if modifiers == .meh { return meh }
        if modifiers == .hyper { return hyper }
        return zip(modifierNames, parts).filter { modifiers.contains($0.0.0) }.map(\.1).joined(separator: "+")
    }

    private var keyName: String {
        if key == KeyCode.leftArrow { return "←" }
        if key == KeyCode.rightArrow { return "→" }
        if key == KeyCode.escape { return "Esc" }
        if let name = keyNames.first(where: { $0.value == key })?.key { return name.uppercased() }
        return "key\(key)"
    }
}

/// Things a hotkey can do.
public enum Action: Hashable, Sendable {
    case focus(Direction)
    /// The next window in the cycle: the ring (master, then stack), or the deck walk.
    case focusNext
    case focusPrevious
    case move(Direction)
    /// Every window one place round the master and stack (or deck); the full deck ignores it.
    case moveNext
    case movePrevious
    case resize(Direction)
    case toggleFullScreen
    /// Master/stack, then master-deck, then the deck.
    case cycleLayout
    case toggleFloat
    case toggleResizeMode
    case exitResizeMode
    /// Desktop 1 to 9.
    case sendToDesktop(Int)

    /// Every action, for name lookup.
    private static let all: [Action] =
        [Direction.allCases.map(focus), [focusNext, focusPrevious], Direction.allCases.map(move), [moveNext, movePrevious], Direction.allCases.map(resize),
         [toggleFullScreen, cycleLayout, toggleFloat, toggleResizeMode, exitResizeMode], (1...9).map(sendToDesktop)].flatMap { $0 }

    /// The stable name used in config files, such as `focus-left` or `toggle-fullscreen`.
    public var name: String {
        switch self {
        case .focus(let direction): return "focus-\(direction.rawValue)"
        case .focusNext: return "focus-next"
        case .focusPrevious: return "focus-previous"
        case .move(let direction): return "move-\(direction.rawValue)"
        case .moveNext: return "move-next"
        case .movePrevious: return "move-previous"
        case .resize(let direction): return "resize-\(direction.rawValue)"
        case .toggleFullScreen: return "toggle-fullscreen"
        case .cycleLayout: return "cycle-layout"
        case .toggleFloat: return "toggle-float"
        case .toggleResizeMode: return "toggle-resize-mode"
        case .exitResizeMode: return "exit-resize-mode"
        case .sendToDesktop(let number): return "send-to-desktop-\(number)"
        }
    }

    /// Older names still accepted in config files.
    private static let aliases: [String: Action] = ["toggle-layout": .cycleLayout]

    /// The action with this exact name or alias, if any.
    public init?(name: String) {
        guard let action = Self.aliases[name] ?? Self.all.first(where: { $0.name == name }) else { return nil }
        self = action
    }
}

/// A chord bound to an action.
public struct Binding: Hashable, Sendable {
    public let chord: KeyChord
    public let action: Action

    public init(_ chord: KeyChord, _ action: Action) {
        self.chord = chord
        self.action = action
    }
}

public enum Bindings {
    /// Chords owned by the user's native Space shortcuts, which follow `mod1`; iWM never binds them.
    public static func reserved(mod1: Modifiers) -> Set<KeyChord> {
        Set(
            KeyCode.digits.map { KeyChord($0, mod1) }
                + [KeyChord(KeyCode.leftArrow, mod1), KeyChord(KeyCode.rightArrow, mod1)]
        )
    }

    /// The reserved chords under the default `mod1`, Meh.
    public static let reserved: Set<KeyChord> = reserved(mod1: .meh)

    /// Reserved and duplicate chords of one table, in order of first appearance.
    public static func problems(in bindings: [Binding], table: BindingTable, mod1: Modifiers = .meh) -> [BindingProblem] {
        let reserved = reserved(mod1: mod1)
        var problems: [BindingProblem] = []
        var seen = Set<KeyChord>()
        var reportedReserved = Set<KeyChord>()
        var reportedDuplicate = Set<KeyChord>()
        for chord in bindings.map(\.chord) {
            if reserved.contains(chord), reportedReserved.insert(chord).inserted {
                problems.append(.reserved(chord, table))
            }
            if !seen.insert(chord).inserted, reportedDuplicate.insert(chord).inserted {
                problems.append(.duplicate(chord, table))
            }
        }
        return problems
    }
}
