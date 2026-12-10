import AppKit
import ApplicationServices
import IWMCore

/// Everything the guided check needs to know about one hotkey press.
struct HotkeyPress {
    let binding: Binding
    let appName: String
    let bundleID: String
    let focus: String
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let hotkeyCheckEnabled: Bool
    private let hotkeys = HotkeyCenter()
    private let hud = Hud()
    private var hotkeyCheck: HotkeyCheck?
    private var statusItem: NSStatusItem?
    private var trusted = false
    private var paused = false

    private let trustItem = NSMenuItem()
    private let settingsItem = NSMenuItem()
    private let pauseItem = NSMenuItem()
    private let lastHotkeyItem = NSMenuItem()

    init(hotkeyCheckEnabled: Bool) {
        self.hotkeyCheckEnabled = hotkeyCheckEnabled
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        log("iwm \(version) (\(build)) pid \(ProcessInfo.processInfo.processIdentifier)")
        trusted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        log("axTrusted=\(trusted)")

        setUpStatusItem()
        observeTrustChanges()
        hotkeys.onPress = { [weak self] binding in self?.handlePress(binding) }
        hotkeys.register(Bindings.defaults)
        startHotkeyCheck()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeys.unregisterAll()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshTrust()
    }

    // MARK: Menu

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let image = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "iWM") {
            image.isTemplate = true
            item.button?.image = image
        } else {
            item.button?.title = "iWM"
        }
        item.menu = makeMenu()
        statusItem = item
        updateTrustItems()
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

        menu.addItem(trustItem)
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(pauseItem)
        menu.addItem(makeItem("Dump state", #selector(dumpState)))
        menu.addItem(lastHotkeyItem)
        if hotkeyCheckEnabled { menu.addItem(makeItem("Skip check step", #selector(skipCheckStep))) }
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

    @objc private func openAccessibilitySettings() {
        let url = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }

    @objc private func togglePause() {
        paused.toggle()
        pauseItem.title = paused ? "Resume" : "Pause"
        log(paused ? "paused" : "resumed")
    }

    @objc private func dumpState() {
        log("dump state: nothing tracked yet")
    }

    @objc private func skipCheckStep() {
        hotkeyCheck?.skip()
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
    }

    private func updateTrustItems() {
        trustItem.title = trusted ? "Accessibility: granted" : "Accessibility: not granted"
        settingsItem.isHidden = trusted
    }

    // MARK: Hotkeys

    private func handlePress(_ binding: Binding) {
        let app = NSWorkspace.shared.frontmostApplication
        let press = HotkeyPress(
            binding: binding, appName: app?.localizedName ?? "?",
            bundleID: app?.bundleIdentifier ?? "?", focus: focusedElementDescription())
        log(
            "hotkey \(binding.chord) → \(binding.action) | app=\(press.appName) (\(press.bundleID)) | focus=\(press.focus)"
        )
        lastHotkeyItem.title = "Last hotkey: \(binding.chord) in \(press.appName)"
        let flash = hotkeyCheck?.record(press) ?? "\(binding.chord) in \(press.appName) · \(press.focus)"
        hud.flash(flash)
    }

    private func startHotkeyCheck() {
        guard hotkeyCheckEnabled else { return }
        let check = HotkeyCheck(hud: hud)
        hotkeyCheck = check
        check.start()
    }
}
