/// The guided hand run of phase 11 (`--display-check`): unplug and replug a display while columns
/// are parked. Run at each setup (two Dells lid closed, two Dells lid open, laptop plus one Dell,
/// laptop alone) with Brave, VS Code and kitty (4 to 6 windows) open on every display when iWM starts.
extension StateCheck {
    static let displaySteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Which setup is this? Two Dells lid closed: unplug one Dell's cable at the dock. "
                + "Two Dells lid open: unplug the dock. Laptop and one Dell: unplug the Dell. "
                + "Laptop alone: nothing to unplug. Have windows open on every display, "
                + "and the three Window Tiling toggles off. Press Hyper N.",
            panel: "Setup: which of the four is this, and what to unplug in step 4?\n"
                + "• Two Dells, lid closed: one Dell's cable at the dock (try the main, landscape one)\n"
                + "• Two Dells, lid open: the dock (both Dells go)\n"
                + "• Laptop + one Dell: the Dell\n"
                + "• Laptop alone: nothing; press Hyper+N through steps 4–6\n"
                + "Windows open on every display (4–6, Brave, VS Code, kitty). Window Tiling toggles off. Hyper+N."),
        CheckStep(
            spoken: "Parking. Scroll with Meh H and Meh L on each display so columns park. "
                + "No parked window may show at any edge or seam. Press Hyper N.",
            panel: "Scroll with Meh+H / Meh+L on each display so columns park. Look at every display: "
                + "no parked window visible at any edge or seam. Hyper+N."),
        CheckStep(
            spoken: "Mission Control. Open it, then close it. Nothing should be stranded. Press Hyper N.",
            panel: "Open Mission Control and close it. Nothing stranded on screen. Hyper+N."),
        CheckStep(
            spoken: "Unplug. Unplug the display for this setup, then wait two seconds. "
                + "The gone display's windows should sit at the right end of the remaining strip, "
                + "in their old order. That strip's focus should not move. Nothing parked visible. "
                + "Laptop alone: press Hyper N now. Otherwise press Hyper N after two seconds.",
            panel: "Unplug the display for this setup; wait ~2 s.\n"
                + "The gone display's windows sit at the right end of the remaining strip, in their old order; "
                + "that strip's focus unchanged; nothing parked visible.\n"
                + "Laptop alone: skip, Hyper+N. Hyper+N for the dump."),
        CheckStep(
            spoken: "Replug. Plug the display back in and wait three seconds. "
                + "Strips should be rebuilt where macOS put the windows. Parked columns invisible. "
                + "Laptop alone: press Hyper N now. Otherwise press Hyper N after three seconds.",
            panel: "Replug; wait ~3 s.\n"
                + "Strips rebuilt where macOS put the windows; parked columns invisible.\n"
                + "Laptop alone: skip, Hyper+N. Hyper+N for the dump."),
        CheckStep(
            spoken: "Hands off. Wait ten seconds without touching anything. "
                + "The log should show display change unchanged with zero ops. "
                + "Laptop alone: press Hyper N now. Otherwise press Hyper N after ten seconds.",
            panel: "Hands off for 10 s (a stray screen-parameters signal comes).\n"
                + "Log: `display change: unchanged` with 0 ops.\n"
                + "Laptop alone: skip, Hyper+N. Hyper+N for the dump."),
        CheckStep(
            spoken: "Done. Quit iWM from the menu bar. All windows should come back on screen.",
            panel: "Done. Quit iWM from the menu bar: all windows come back on screen. "
                + "Record the setup and results in the phase file's Notes."),
    ]
}
