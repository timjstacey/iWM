import AppKit
import IWMCore

/// One step of a guided check: what is said and what the laptop shows.
struct CheckStep {
    let spoken: String
    let panel: String
}

/// Guided hand check: the user drives, each step is shown and spoken, and each press of the advance
/// key shows the state dump to compare with the screen. The Registry check and the tile check
/// differ only in their steps.
@MainActor final class StateCheck {

    /// Hyper+G advances, Hyper+M marks a mismatch. Neither is a binding default or a reserved chord.
    static let advanceChord = KeyChord(0x05, .hyper)
    static let mismatchChord = KeyChord(0x2E, .hyper)

    static let stateSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Brave, VS Code and kitty open, windows on two Spaces of each display. Press Hyper G.",
            panel: "Setup: Brave, VS Code and kitty open, windows on two Spaces of each display. Press Hyper+G for the first dump."),
        CheckStep(
            spoken: "Open a new kitty window, then press Hyper G.",
            panel: "Open a new kitty window (Cmd+N in kitty), then press Hyper+G."),
        CheckStep(
            spoken: "Close that kitty window, then press Hyper G.",
            panel: "Close that kitty window, then press Hyper+G."),
        CheckStep(
            spoken: "Open a new Brave window, then press Hyper G.",
            panel: "Open a new Brave window (Cmd+N), then press Hyper+G."),
        CheckStep(
            spoken: "Hold the new Brave window's title bar, press Meh Right arrow, release, then press Hyper G.",
            panel: "Hold the new Brave window's title bar and press Meh+→ (or Meh+2), release. Then press Hyper+G."),
        CheckStep(
            spoken: "Switch Spaces with Meh 1 to 9 on each display and back, then press Hyper G.",
            panel: "Switch Spaces with Meh+1–9 on each display and back, then press Hyper+G."),
        CheckStep(
            spoken: "In VS Code open the Open dialog and leave it open, then press Hyper G.",
            panel: "In VS Code open a dialog: File ▸ Open… (Cmd+O). Leave it open, press Hyper+G."),
        CheckStep(
            spoken: "Close the dialog. Open the VS Code About window, then press Hyper G.",
            panel: "Close the dialog. Open VS Code's About window (Code ▸ About Visual Studio Code), press Hyper+G."),
        CheckStep(
            spoken: "Close the About window. Minimise a VS Code window, then press Hyper G.",
            panel: "Close the About window. Minimise a VS Code window (Cmd+M), press Hyper+G."),
        CheckStep(
            spoken: "Restore it from the Dock, then press Hyper G.",
            panel: "Restore it from the Dock, press Hyper+G."),
        CheckStep(
            spoken: "Quit kitty, then press Hyper G.",
            panel: "Quit kitty (Cmd+Q), press Hyper+G."),
        CheckStep(
            spoken: "Done. Quit iWM from the menu bar.",
            panel: "Done. Relaunch kitty if you like. Quit iWM from the menu bar."),
    ]

    private let name: String
    private let steps: [CheckStep]
    private let hud: Hud
    private let dump: () -> String
    private let speaker = Speaker()
    private var index = 0
    private var isShowingDump = false

    init(name: String, steps: [CheckStep], hud: Hud, dump: @escaping () -> String) {
        self.name = name
        self.steps = steps
        self.hud = hud
        self.dump = dump
    }

    func start() {
        log("\(name) started: \(steps.count) steps, advance \(Self.advanceChord), mismatch \(Self.mismatchChord)")
        showInstruction()
    }

    /// From an instruction: log and show the dump. From a dump: go to the next instruction.
    func advance() {
        guard isShowingDump else { return showDump() }
        guard index < steps.count - 1 else { return }
        index += 1
        isShowingDump = false
        hud.hideDump()
        showInstruction()
    }

    func markMismatch() {
        log("\(name) MISMATCH at step \(index)")
        speaker.speak("Mismatch noted")
    }

    private func showInstruction() {
        let step = steps[index]
        hud.showStep("Step \(index)/\(steps.count - 1)\n\(step.panel)\n\nHyper+M marks a mismatch")
        speaker.speak(step.spoken)
    }

    private func showDump() {
        guard index < steps.count - 1 else { return }
        let text = dump()
        log("\(name) step \(index) done")
        log("\(name) dump\n\(text)")
        isShowingDump = true
        hud.hideStep()
        hud.showDump(text.isEmpty ? "Nothing tracked" : text)
        speaker.speak("Dump shown. Compare with the screen. Press Hyper G for the next step.")
    }
}

/// Speaks with `say`; a new line cuts off the previous one.
@MainActor final class Speaker {
    private var process: Process?

    func speak(_ text: String) {
        if let previous = process, previous.isRunning { previous.terminate() }
        let next = Process()
        next.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        next.arguments = [text]
        do {
            try next.run()
            process = next
        } catch {
            log("say failed: \(error)")
        }
    }
}
