import Carbon.HIToolbox
import IWMCore

/// Registers global hotkeys with Carbon and reports presses on the main actor.
@MainActor final class HotkeyCenter {
    var onPress: ((Binding) -> Void)?

    private static let signature: OSType = 0x6957_4D20  // 'iWM '
    private var handler: EventHandlerRef?
    private var hotKeys: [EventHotKeyRef] = []
    private var bindingsByID: [UInt32: Binding] = [:]

    /// Registers `bindings`, skipping reserved chords and repeats of a chord.
    func register(_ bindings: [Binding]) {
        let problems = Bindings.problems(in: bindings)
        for problem in problems { log("binding problem: \(problem)") }
        let reserved = Set(problems.compactMap { problem -> KeyChord? in
            guard case .reserved(let chord) = problem else { return nil }
            return chord
        })
        var seen = Set<KeyChord>()
        let accepted = bindings.filter { !reserved.contains($0.chord) && seen.insert($0.chord).inserted }
        guard installHandler() else { return }
        for (index, binding) in accepted.enumerated() {
            registerHotKey(binding, id: UInt32(index))
        }
    }

    func unregisterAll() {
        for hotKey in hotKeys { UnregisterEventHotKey(hotKey) }
        hotKeys.removeAll()
        bindingsByID.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    fileprivate func handlePress(id: UInt32) {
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
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(binding.chord.key), Self.carbonModifiers(binding.chord.modifiers),
            EventHotKeyID(signature: Self.signature, id: id), GetEventDispatcherTarget(), 0, &ref)
        guard status == noErr, let ref else {
            log("hotkey failed: \(binding.chord) → \(binding.action) (OSStatus \(status))")
            return
        }
        hotKeys.append(ref)
        bindingsByID[id] = binding
        log("hotkey registered: \(binding.chord) → \(binding.action)")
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
