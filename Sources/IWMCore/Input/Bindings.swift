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
    public static let l: UInt16 = 0x25
    public static let f: UInt16 = 0x03
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    /// Keys 1 through 9, in order.
    public static let digits: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
}

/// A key plus modifiers.
public struct KeyChord: Hashable, Sendable, CustomStringConvertible {
    public let key: UInt16
    public let modifiers: Modifiers

    public init(_ key: UInt16, _ modifiers: Modifiers) {
        self.key = key
        self.modifiers = modifiers
    }

    public var description: String {
        modifierName + "+" + keyName
    }

    private var modifierName: String {
        if modifiers == .meh { return "Meh" }
        if modifiers == .hyper { return "Hyper" }
        let parts: [(Modifiers, String)] = [
            (.control, "Ctrl"), (.option, "Opt"), (.shift, "Shift"), (.command, "Cmd"),
        ]
        return parts.filter { modifiers.contains($0.0) }.map(\.1).joined(separator: "+")
    }

    private var keyName: String {
        if key == KeyCode.h { return "H" }
        if key == KeyCode.l { return "L" }
        if key == KeyCode.f { return "F" }
        if key == KeyCode.leftArrow { return "←" }
        if key == KeyCode.rightArrow { return "→" }
        if let index = KeyCode.digits.firstIndex(of: key) { return String(index + 1) }
        return "key\(key)"
    }
}

/// Things a hotkey can do.
public enum Action: Hashable, Sendable {
    case focusColumnLeft
    case focusColumnRight
    case moveColumnLeft
    case moveColumnRight
    case toggleMaximizeColumn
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

/// Why a binding list is not acceptable.
public enum BindingProblem: Hashable, Sendable {
    case reserved(KeyChord)
    case duplicate(KeyChord)
}

public enum Bindings {
    /// The v1 binding table.
    public static let defaults: [Binding] = [
        Binding(KeyChord(KeyCode.h, .meh), .focusColumnLeft),
        Binding(KeyChord(KeyCode.l, .meh), .focusColumnRight),
        Binding(KeyChord(KeyCode.h, .hyper), .moveColumnLeft),
        Binding(KeyChord(KeyCode.l, .hyper), .moveColumnRight),
        Binding(KeyChord(KeyCode.f, .meh), .toggleMaximizeColumn),
    ]

    /// Chords owned by the user's native Space shortcuts; iWM never binds them.
    public static let reserved: Set<KeyChord> = Set(
        KeyCode.digits.map { KeyChord($0, .meh) }
            + [KeyChord(KeyCode.leftArrow, .meh), KeyChord(KeyCode.rightArrow, .meh)]
    )

    /// Reserved and duplicate chords in `bindings`, in order of first appearance.
    public static func problems(in bindings: [Binding]) -> [BindingProblem] {
        var problems: [BindingProblem] = []
        var seen = Set<KeyChord>()
        var reportedReserved = Set<KeyChord>()
        var reportedDuplicate = Set<KeyChord>()
        for chord in bindings.map(\.chord) {
            if reserved.contains(chord), reportedReserved.insert(chord).inserted {
                problems.append(.reserved(chord))
            }
            if !seen.insert(chord).inserted, reportedDuplicate.insert(chord).inserted {
                problems.append(.duplicate(chord))
            }
        }
        return problems
    }
}
