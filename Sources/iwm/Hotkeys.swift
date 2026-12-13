import Carbon.HIToolbox
import IWMCore

/// Registers global hotkeys with Carbon and reports presses on the main actor.
@MainActor final class HotkeyCenter {
    var onPress: ((Binding) -> Void)?

    private static let signature: OSType = 0x6957_4D20  // 'iWM '
    private var handler: EventHandlerRef?
    private var hotKeys: [EventHotKeyRef] = []
    private var bindingsByID: [UInt32: Binding] = [:]
    private var actionsByID: [UInt32: () -> Void] = [:]
    private var nextActionID: UInt32 = 1000

    /// Registers `bindings`, skipping reserved chords and repeats of a chord. The problems are the
    /// main-table problems of `bindings`.
    func register(_ bindings: [Binding]) {
        let problems = Bindings.problems(in: bindings, table: .main)
        for problem in problems { log("binding problem: \(problem)") }
        let reserved = Set(problems.compactMap { problem -> KeyChord? in
            guard case .reserved(let chord, _) = problem else { return nil }
            return chord
        })
        var seen = Set<KeyChord>()
        let accepted = bindings.filter { !reserved.contains($0.chord) && seen.insert($0.chord).inserted }
        guard installHandler() else { return }
        for (index, binding) in accepted.enumerated() {
            registerHotKey(binding, id: UInt32(index))
        }
    }

    /// Registers a chord that is not an `Action` binding (the guided checks); runs `onPress` on press.
    func registerChord(_ chord: KeyChord, onPress: @escaping () -> Void) {
        guard installHandler() else { return }
        let id = nextActionID
        guard registerHotKey(chord, id: id) else { return }
        nextActionID += 1
        actionsByID[id] = onPress
    }

    func unregisterAll() {
        for hotKey in hotKeys { UnregisterEventHotKey(hotKey) }
        hotKeys.removeAll()
        bindingsByID.removeAll()
        actionsByID.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    fileprivate func handlePress(id: UInt32) {
        if let action = actionsByID[id] { return action() }
        guard let binding = bindingsByID[id] else { return }
        onPress?(binding)
    }

    private func installHandler() -> Bool {
        if handler != nil { return true }
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetEventDispatcherTarget(), hotKeyCallback, 1, &spec,
            Unmanaged.passUnretained(self).toOpaque(), &handler)
        if status != noErr { log("InstallEventHandler failed: \(status)") }
        return status == noErr
    }

    private func registerHotKey(_ binding: Binding, id: UInt32) {
        guard registerHotKey(binding.chord, id: id) else { return }
        bindingsByID[id] = binding
        log("hotkey registered: \(binding.chord) → \(binding.action)")
    }

    private func registerHotKey(_ chord: KeyChord, id: UInt32) -> Bool {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(chord.key), Self.carbonModifiers(chord.modifiers),
            EventHotKeyID(signature: Self.signature, id: id), GetEventDispatcherTarget(), 0, &ref)
        guard status == noErr, let ref else {
            log("hotkey failed: \(chord) (OSStatus \(status))")
            return false
        }
        hotKeys.append(ref)
        return true
    }

    private static func carbonModifiers(_ modifiers: Modifiers) -> UInt32 {
        let table: [(Modifiers, Int)] = [
            (.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey),
        ]
        return table.reduce(0) { $0 | (modifiers.contains($1.0) ? UInt32($1.1) : 0) }
    }
}

private func hotKeyCallback(
    _ call: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var id = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
        MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard status == noErr else { return status }
    let center = Unmanaged<HotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
    MainActor.assumeIsolated { center.handlePress(id: id.id) }
    return noErr
}
