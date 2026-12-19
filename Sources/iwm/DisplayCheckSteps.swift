/// The guided hand run of phase 17 (`--display-check`): unplug and replug a display with windows
/// in master and stack tiles. Run at each setup (two Dells lid closed, two Dells lid open, laptop plus one Dell,
/// laptop alone) with Brave, VS Code and kitty (4 to 6 windows) open on every display when iWM starts.
extension StateCheck {
    static let displaySteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Which setup is this? Two Dells lid closed: unplug one Dell's cable at the dock. "
                + "Two Dells lid open: unplug the dock. Laptop and one Dell: unplug the Dell. "
                + "Laptop alone: nothing to unplug. Have windows open on every display, "
                + "and the three Window Tiling toggles off. Press Hyper G.",
            panel: "Setup: which of the four is this, and what to unplug in step 4?\n"
                + "• Two Dells, lid closed: one Dell's cable at the dock (try the main, landscape one)\n"
                + "• Two Dells, lid open: the dock (both Dells go)\n"
                + "• Laptop + one Dell: the Dell\n"
                + "• Laptop alone: nothing; press Hyper+G through steps 4–6\n"
                + "Windows open on every display (4–6, Brave, VS Code, kitty). Window Tiling toggles off. Hyper+G."),
        CheckStep(
            spoken: "Layout. Check each display. Each should show a master and a stack, with even gaps. Press Hyper G.",
            panel: "Look at every display: a master and a stack, gaps even, nothing off screen. Hyper+G."),
        CheckStep(
            spoken: "Mission Control. Open it, then close it. Nothing should be stranded. Press Hyper G.",
            panel: "Open Mission Control and close it. Nothing stranded on screen. Hyper+G."),
        CheckStep(
            spoken: "Unplug. Unplug the display for this setup, then wait two seconds. "
                + "The gone display's windows should join the bottom of the stack of the remaining display's "
                + "active Space, in their old order, master first. That tile's focus should not move. "
                + "Laptop alone: press Hyper G now. Otherwise press Hyper G after two seconds.",
            panel: "Unplug the display for this setup; wait ~2 s.\n"
                + "The gone display's windows join the bottom of the stack of the remaining display's active Space, "
                + "in their old order (master first); that tile's focus unchanged.\n"
                + "Laptop alone: skip, Hyper+G. Hyper+G for the dump."),
        CheckStep(
            spoken: "Replug. Plug the display back in and wait three seconds. "
                + "Tiles should be rebuilt where macOS put the windows. "
                + "Laptop alone: press Hyper G now. Otherwise press Hyper G after three seconds.",
            panel: "Replug; wait ~3 s.\n"
                + "Tiles rebuilt where macOS put the windows.\n"
                + "Laptop alone: skip, Hyper+G. Hyper+G for the dump."),
        CheckStep(
            spoken: "Hands off. Wait ten seconds without touching anything. "
                + "The log should show display change unchanged with zero ops. "
                + "Laptop alone: press Hyper G now. Otherwise press Hyper G after ten seconds.",
            panel: "Hands off for 10 s (a stray screen-parameters signal comes).\n"
                + "Log: `display change: unchanged` with 0 ops.\n"
                + "Laptop alone: skip, Hyper+G. Hyper+G for the dump."),
        CheckStep(
            spoken: "Done. Quit iWM from the menu bar. Windows should stay where they are.",
            panel: "Done. Quit iWM from the menu bar: windows stay where they are. "
                + "Record the setup and results in the phase file's Notes."),
    ]
}
