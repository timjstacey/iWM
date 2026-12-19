import AppKit
import IWMCore

/// Guided hand check of the hotkeys: the user drives, instructions appear on screen and are spoken.
@MainActor final class HotkeyCheck {
    private enum Kind {
        case hotkeys(bundleID: String, appName: String)
        case spaces(changes: Int)
    }

    private struct Step {
        let spoken: String
        let panel: String
        let kind: Kind
    }

    private enum Status: String {
        case pass = "PASS"
        case fail = "FAIL"
        case skipped = "SKIPPED"
    }

    private struct Outcome {
        let step: Step
        let status: Status
        let detail: String
    }

    private struct Progress {
        var focusSeen = false
        var moveSeen = false
        var roles: [String] = []
        var spaceChanges = 0
    }

    private static let steps: [Step] = [
        hotkeyStep("Click into the VS Code editor so the cursor is in the text", "com.microsoft.VSCode", "Code"),
        hotkeyStep("Click the VS Code side bar, on a file in the Explorer", "com.microsoft.VSCode", "Code"),
        hotkeyStep("Click into kitty", "net.kovidgoyal.kitty", "kitty"),
        hotkeyStep("Click on a Brave web page, not the address bar", "com.brave.Browser", "Brave"),
        hotkeyStep("Click into Brave's address bar", "com.brave.Browser", "Brave"),
        hotkeyStep("Click a Finder window", "com.apple.finder", "Finder"),
        Step(
            spoken: "With Finder focused, press Meh 2 to go to Desktop 2, then Meh 1 to come back.",
            panel: "With Finder focused, press Meh+2 to go to Desktop 2, then Meh+1 to come back.",
            kind: .spaces(changes: 2)),
        Step(
            spoken: "Press Meh Right arrow, then Meh Left arrow.",
            panel: "Press Meh+Right arrow, then Meh+Left arrow.",
            kind: .spaces(changes: 2)),
    ]

    private static let stepTimeout: Duration = .seconds(90)

    private let hud: Hud
    private var task: Task<Void, Never>?
    private var sayProcess: Process?
    private var spaceObserver: NSObjectProtocol?
    private var activeStep: Step?
    private var progress = Progress()
    private var skipRequested = false

    init(hud: Hud) {
        self.hud = hud
    }

    private static func hotkeyStep(_ instruction: String, _ bundleID: String, _ appName: String) -> Step {
        Step(
            spoken: "\(instruction), then press Meh H, then Hyper H.",
            panel: "\(instruction), then press Meh+H, then Hyper+H.",
            kind: .hotkeys(bundleID: bundleID, appName: appName))
    }

    func start() {
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.spaceChanged() }
        }
        task = Task { await run() }
    }

    func skip() {
        skipRequested = true
    }

    /// Counts a press for the current step. Returns flash text when the press is not counted.
    func record(_ press: HotkeyPress) -> String? {
        guard let step = activeStep, case .hotkeys(let bundleID, let appName) = step.kind else { return nil }
        let chord = press.binding.chord
        guard press.bundleID == bundleID else {
            log("check: ignored \(chord) in \(press.appName), expected \(appName)")
            return "\(chord) in \(press.appName) — expected \(appName) · \(press.focus)"
        }
        switch press.binding.action {
        case .focus, .focusNext, .focusPrevious: progress.focusSeen = true
        case .move, .moveNext, .movePrevious: progress.moveSeen = true
        case .resize, .toggleFullScreen, .toggleLayout, .toggleFloat, .toggleResizeMode, .exitResizeMode, .sendToDesktop: break
        }
        if !progress.roles.contains(press.focus) { progress.roles.append(press.focus) }
        showProgress()
        return nil
    }

    // MARK: Flow

    private func run() async {
        try? await Task.sleep(for: .seconds(2))
        speak("Hotkey check. Eight steps. Instructions are on the laptop screen.")
        await waitForSpeech()
        var outcomes: [Outcome] = []
        for index in Self.steps.indices {
            outcomes.append(await runStep(index))
        }
        await finish(outcomes)
    }

    private func runStep(_ index: Int) async -> Outcome {
        let step = Self.steps[index]
        progress = Progress()
        skipRequested = false
        activeStep = step
        showProgress()
        speak(step.spoken)
        let deadline = ContinuousClock.now + Self.stepTimeout
        while true {
            if isPassed(step) { return await pass(step) }
            if skipRequested { return conclude(step, .skipped, reason: "skipped") }
            if ContinuousClock.now >= deadline { return await timeOut(step) }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private func pass(_ step: Step) async -> Outcome {
        let outcome = conclude(step, .pass, reason: nil)
        speak("Pass")
        try? await Task.sleep(for: .seconds(1.5))
        return outcome
    }

    private func timeOut(_ step: Step) async -> Outcome {
        let outcome = conclude(step, .fail, reason: failureReason(step))
        speak("Step failed, moving on")
        try? await Task.sleep(for: .seconds(1.5))
        return outcome
    }

    private func conclude(_ step: Step, _ status: Status, reason: String?) -> Outcome {
        activeStep = nil
        let outcome = Outcome(step: step, status: status, detail: [reason, summary(step)].compactMap { $0 }.joined(separator: "; "))
        log("check: step \(number(of: step))/\(Self.steps.count) \(status.rawValue) (\(outcome.detail))")
        return outcome
    }

    private func finish(_ outcomes: [Outcome]) async {
        let passed = outcomes.filter { $0.status == .pass }.count
        print("| # | step | result | detail |")
        print("|---|------|--------|--------|")
        for (index, outcome) in outcomes.enumerated() {
            print("| \(index + 1) | \(outcome.step.panel) | \(outcome.status.rawValue) | \(outcome.detail) |")
        }
        let summary = "Hotkey check done: \(passed)/\(outcomes.count) passed"
        log(summary)
        hud.showStep(summary)
        speak(summary)
        try? await Task.sleep(for: .seconds(5))
        NSApp.terminate(nil)
    }

    // MARK: Step state

    private func spaceChanged() {
        guard let step = activeStep, case .spaces = step.kind else { return }
        progress.spaceChanges += 1
        log("check: Space change \(progress.spaceChanges)")
        showProgress()
    }

    private func isPassed(_ step: Step) -> Bool {
        switch step.kind {
        case .hotkeys: return progress.focusSeen && progress.moveSeen
        case .spaces(let needed): return progress.spaceChanges >= needed
        }
    }

    private func failureReason(_ step: Step) -> String {
        switch step.kind {
        case .hotkeys: return progress.focusSeen || progress.moveSeen ? "missing a hotkey" : "no hotkey seen"
        case .spaces: return "only \(progress.spaceChanges) Space changes"
        }
    }

    private func summary(_ step: Step) -> String? {
        switch step.kind {
        case .hotkeys:
            let seen = [progress.focusSeen ? "Meh+H" : nil, progress.moveSeen ? "Hyper+H" : nil].compactMap { $0 }
            guard !seen.isEmpty else { return progress.roles.isEmpty ? nil : "focus: \(progress.roles.joined(separator: ", "))" }
            return "hotkeys: \(seen.joined(separator: ", ")); focus: \(progress.roles.joined(separator: ", "))"
        case .spaces:
            return "Space changes: \(progress.spaceChanges)"
        }
    }

    private func number(of step: Step) -> Int {
        (Self.steps.firstIndex { $0.panel == step.panel } ?? 0) + 1
    }

    private func showProgress() {
        guard let step = activeStep else { return }
        let header = "Step \(number(of: step))/\(Self.steps.count)\n\(step.panel)\n"
        switch step.kind {
        case .hotkeys:
            let focus = progress.focusSeen ? "✓" : "·"
            let move = progress.moveSeen ? "✓" : "·"
            let roles = progress.roles.isEmpty ? "—" : progress.roles.joined(separator: ", ")
            hud.showStep("\(header)\nMeh+H \(focus)    Hyper+H \(move)\nFocus seen: \(roles)")
        case .spaces(let needed):
            hud.showStep("\(header)\nSpace changes: \(progress.spaceChanges)/\(needed)")
        }
    }

    // MARK: Speech

    private func speak(_ text: String) {
        if let previous = sayProcess, previous.isRunning { previous.terminate() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = [text]
        do {
            try process.run()
            sayProcess = process
        } catch {
            log("say failed: \(error)")
        }
    }

    private func waitForSpeech() async {
        while sayProcess?.isRunning == true {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }
}
