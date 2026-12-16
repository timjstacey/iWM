import AppKit
import ApplicationServices
import IWMCore
import ServiceManagement

/// Everything the guided check needs to know about one hotkey press.
struct HotkeyPress {
    let binding: Binding
    let appName: String
    let bundleID: String
    let focus: String
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let hotkeyCheckEnabled: Bool
    /// The hotkey and state checks run on an untiled desktop.
    private let tilingEnabled: Bool
    private let guidedCheck: (name: String, steps: [CheckStep])?
    private var stateCheck: StateCheck?
    private var store = ConfigStore()
    private let configPath: String
    private let hotkeys = HotkeyCenter()
    private let queues = AXQueues()
    private let hud = Hud()
    private var hotkeyCheck: HotkeyCheck?
    private var statusItem: NSStatusItem?
    private var trusted = false
    private var paused = false
    private let tracker: Tracker
    private let controller: Controller
    private let skyLightMissing: [String]

    private let configItem = NSMenuItem()
    private let configMoreItem = NSMenuItem()
    private let trustItem = NSMenuItem()
    private let settingsItem = NSMenuItem()
    private let pauseItem = NSMenuItem()
    private let lastHotkeyItem = NSMenuItem()
    private let loginItem = NSMenuItem()

    init(hotkeyCheckEnabled: Bool, stateCheckEnabled: Bool, tileCheckEnabled: Bool, displayCheckEnabled: Bool, widthCheckEnabled: Bool, borderCheckEnabled: Bool, mouseCheckEnabled: Bool, floatBorderCheckEnabled: Bool, spaceCheckEnabled: Bool, configCheckEnabled: Bool, configPath: String) {
        self.hotkeyCheckEnabled = hotkeyCheckEnabled
        self.configPath = configPath
        tilingEnabled = !hotkeyCheckEnabled && !stateCheckEnabled
        if stateCheckEnabled {
            guidedCheck = ("state-check", StateCheck.stateSteps)
        } else if tileCheckEnabled {
            guidedCheck = ("tile-check", StateCheck.tileSteps)
        } else if displayCheckEnabled {
            guidedCheck = ("display-check", StateCheck.displaySteps)
        } else if widthCheckEnabled {
            guidedCheck = ("width-check", StateCheck.widthSteps)
        } else if borderCheckEnabled {
            guidedCheck = ("border-check", StateCheck.borderSteps)
        } else if mouseCheckEnabled {
            guidedCheck = ("mouse-check", StateCheck.mouseSteps)
        } else if floatBorderCheckEnabled {
            guidedCheck = ("float-border-check", StateCheck.floatBorderSteps)
        } else if spaceCheckEnabled {
            guidedCheck = ("space-check", StateCheck.spaceSteps)
        } else if configCheckEnabled {
            guidedCheck = ("config-check", StateCheck.configSteps)
        } else {
            guidedCheck = nil
        }
        let skyLight: SkyLight?
        switch SkyLight.load() {
        case .loaded(let loaded):
            skyLight = loaded
            skyLightMissing = []
        case .missing(let names):
            skyLight = nil
            skyLightMissing = names
        }
        tracker = Tracker(skyLight: skyLight, queues: queues)
        controller = Controller(tracker: tracker, queues: queues, skyLight: skyLight, config: store.config)
        tracker.controller = controller
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        log("iwm \(version) (\(build)) pid \(ProcessInfo.processInfo.processIdentifier)")
        trusted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        log("axTrusted=\(trusted)")
        if !skyLightMissing.isEmpty { log("SkyLight missing: \(skyLightMissing.joined(separator: ", "))") }

        ConfigFile.load(path: configPath, into: &store)
        controller.apply(store.config)
        tracker.setFloatingApps(store.config.floatingApps)
        setUpStatusItem()
        observeTrustChanges()
        hotkeys.onPress = { [weak self] binding in self?.handlePress(binding) }
        controller.onResizeModeChanged = { [weak self] isOn in self?.resizeModeChanged(isOn) }
        hotkeys.setBindings(store.config.activeBindings(resizeMode: false), mod1: store.config.mod1)
        startHotkeyCheck()
        startTrackerIfTrusted()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
        hotkeys.unregisterAll()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshTrust()
        updateLoginItem()
    }

    // MARK: Menu

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = makeMenu()
        statusItem = item
        updateTrustItems()
        updateConfigStatus()
    }

    /// The menu's first item and the icon show whether the last config load had errors.
    private func updateConfigStatus() {
        let errors = store.errors
        configItem.title = configTitle()
        configMoreItem.title = "… and \(errors.count - 1) more"
        configMoreItem.isHidden = errors.count < 2
        let symbol = errors.isEmpty ? "inset.filled.lefthalf.topright.bottomright.rectangle" : "exclamationmark.triangle"
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "iWM") else {
            statusItem?.button?.title = "iWM"
            return
        }
        image.isTemplate = true
        statusItem?.button?.title = ""
        statusItem?.button?.image = image
    }

    private func configTitle() -> String {
        if let first = store.errors.first { return "Config error, \(first)" }
        guard store.source == .file else { return "Config: defaults (no file)" }
        return "Config: \((configPath as NSString).abbreviatingWithTildeInPath)"
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        trustItem.isEnabled = false
        settingsItem.title = "Open Accessibility Settings…"
        settingsItem.target = self
        settingsItem.action = #selector(openAccessibilitySettings)
        pauseItem.title = "Pause"
        pauseItem.target = self
        pauseItem.action = #selector(togglePause)
        lastHotkeyItem.title = "Last hotkey: —"
        lastHotkeyItem.isEnabled = false

        configItem.isEnabled = false
        configMoreItem.isEnabled = false
        menu.addItem(configItem)
        menu.addItem(configMoreItem)
        menu.addItem(trustItem)
        if !skyLightMissing.isEmpty { menu.addItem(makeMissingSkyLightItem()) }
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(pauseItem)
        menu.addItem(makeItem("Dump state", #selector(dumpState)))
        menu.addItem(makeItem("Reload config", #selector(reloadConfig)))
        menu.addItem(makeItem("Hide state dump", #selector(hideDump)))
        menu.addItem(lastHotkeyItem)
        if hotkeyCheckEnabled { menu.addItem(makeItem("Skip check step", #selector(skipCheckStep))) }
        if guidedCheck != nil {
            menu.addItem(makeItem("Next check step", #selector(nextStateStep)))
            menu.addItem(makeItem("Mark mismatch", #selector(markStateMismatch)))
        }
        loginItem.title = "Launch at Login"
        loginItem.target = self
        loginItem.action = #selector(toggleLoginItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit iWM", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
        return menu
    }

    private func makeItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func makeMissingSkyLightItem() -> NSMenuItem {
        let item = NSMenuItem(title: "SkyLight missing: \(skyLightMissing.joined(separator: ", "))", action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    @objc private func openAccessibilitySettings() {
        let url = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }

    @objc private func togglePause() {
        paused.toggle()
        pauseItem.title = paused ? "Resume" : "Pause"
        log(paused ? "paused" : "resumed")
        controller.setPaused(paused)
    }

    @objc private func dumpState() {
        let text = tracker.isStarted ? tracker.dump() : "Tracker not started: Accessibility not granted"
        log("dump state\n\(text)")
        hud.showDump(text.isEmpty ? "Nothing tracked" : text)
    }

    /// Re-reads the file. With errors nothing else changes; otherwise resize mode ends, the hotkeys
    /// and the controller (borders, gap) take the new config.
    @objc private func reloadConfig() {
        log("reload config")
        ConfigFile.load(path: configPath, into: &store)
        updateConfigStatus()
        guard store.errors.isEmpty else {
            hud.flash(configTitle())
            return
        }
        hud.flash("Config reloaded")
        controller.exitResizeMode(reason: "config reload")
        hotkeys.setBindings(store.config.activeBindings(resizeMode: false), mod1: store.config.mod1)
        controller.apply(store.config)
        tracker.setFloatingApps(store.config.floatingApps)
    }

    @objc private func hideDump() {
        hud.hideDump()
    }

    @objc private func nextStateStep() {
        stateCheck?.advance()
    }

    @objc private func markStateMismatch() {
        stateCheck?.markMismatch()
    }

    @objc private func skipCheckStep() {
        hotkeyCheck?.skip()
    }

    // MARK: Launch at Login

    private static let installedPath = "/Applications/iWM.app"

    private func updateLoginItem() {
        guard Bundle.main.bundlePath == Self.installedPath else {
            loginItem.title = "Launch at Login (installed copy only)"
            loginItem.action = nil  // an item without an action is greyed out by autoenable
            loginItem.state = .off
            return
        }
        let status = SMAppService.mainApp.status
        loginItem.action = #selector(toggleLoginItem)
        loginItem.state = status == .enabled ? .on : .off
        loginItem.title = status == .requiresApproval ? "Launch at Login (approve in Settings)" : "Launch at Login"
    }

    /// Never registers on its own: only a click does.
    @objc private func toggleLoginItem() {
        guard Bundle.main.bundlePath == Self.installedPath else {
            log("loginItem: ignored, not the installed copy")
            return
        }
        let service = SMAppService.mainApp
        let before = service.status
        do {
            if before == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            log("loginItem: \(before == .enabled ? "unregister" : "register") failed: \(error)")
        }
        let after = service.status
        log("loginItem: status \(after)")
        updateLoginItem()
        if before == .requiresApproval || after == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    // MARK: Accessibility trust

    private func observeTrustChanges() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.5))
                self?.refreshTrust()
            }
        }
    }

    private func refreshTrust() {
        let now = AXIsProcessTrusted()
        if now != trusted {
            log("axTrusted=\(now)")
            trusted = now
        }
        updateTrustItems()
        startTrackerIfTrusted()
    }

    private func updateTrustItems() {
        trustItem.title = trusted ? "Accessibility: granted" : "Accessibility: not granted"
        settingsItem.isHidden = trusted
    }

    private func startTrackerIfTrusted() {
        guard trusted else { return }
        if tilingEnabled { controller.start() }
        tracker.start()
        startStateCheck()
    }

    private func startStateCheck() {
        guard let guidedCheck, stateCheck == nil else { return }
        let check = StateCheck(name: guidedCheck.name, steps: guidedCheck.steps, hud: hud) { [tracker] in tracker.dump() }
        stateCheck = check
        hotkeys.registerChord(StateCheck.advanceChord) { check.advance() }
        hotkeys.registerChord(StateCheck.mismatchChord) { check.markMismatch() }
        check.start()
    }

    // MARK: Hotkeys

    /// Meh+R and Escape change the table from inside their own Carbon callback, so the swap waits
    /// for the next main-queue turn.
    private func resizeModeChanged(_ isOn: Bool) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { [weak self] in
                guard let self else { return }
                hotkeys.setBindings(store.config.activeBindings(resizeMode: isOn), mod1: store.config.mod1)
            }
        }
    }

    private func handlePress(_ binding: Binding) {
        let app = NSWorkspace.shared.frontmostApplication
        // The system-wide AX read costs a round trip to the focused app, so only the hotkey check makes it.
        let focus = hotkeyCheck == nil ? nil : focusedElementDescription()
        let press = HotkeyPress(
            binding: binding, appName: app?.localizedName ?? "?",
            bundleID: app?.bundleIdentifier ?? "?", focus: focus ?? "")
        log(
            "hotkey \(binding.chord) → \(binding.action) | app=\(press.appName) (\(press.bundleID))"
                + (focus.map { " | focus=\($0)" } ?? ""))
        lastHotkeyItem.title = "Last hotkey: \(binding.chord) in \(press.appName)"
        if let flash = hotkeyCheck?.record(press) { hud.flash(flash) }
        if tilingEnabled { controller.perform(binding.action) }
    }

    private func startHotkeyCheck() {
        guard hotkeyCheckEnabled else { return }
        let check = HotkeyCheck(hud: hud)
        hotkeyCheck = check
        check.start()
    }
}
