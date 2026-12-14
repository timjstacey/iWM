/// The guided hand run of phase 17 (`--tile-check`): master and stack tiling on the laptop (or the
/// menu-bar display with the lid closed). Run with Brave, VS Code and kitty (3 to 5 windows)
/// already open when iWM starts. Hyper+N advances; Hyper+M marks a mismatch.
extension StateCheck {
    static let tileSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. In System Settings, Desktop and Dock, turn off the three Window Tiling toggles. "
                + "Have Brave, VS Code and kitty open, three to five windows, before iWM starts. "
                + "Press Hyper N.",
            panel: "Setup: System Settings ▸ Desktop & Dock ▸ turn OFF the three Window Tiling toggles "
                + "(drag to left/right edge to tile; drag to menu bar to fill screen; hold ⌥ while dragging to tile).\n"
                + "Brave, VS Code and kitty must be open (3–5 windows) before iWM starts; "
                + "if not, quit iWM, open them and run again. Press Hyper+N."),
        CheckStep(
            spoken: "Adoption. The leftmost window should be the master on the left. The other windows should be "
                + "stacked top to bottom on the right, with equal heights. Gaps should be even, sixteen points. "
                + "Note kitty's gap. Press Hyper N, or Hyper M for a mismatch.",
            panel: "Adoption: the leftmost window is the master on the left; the rest are stacked top to bottom on the "
                + "right, equal heights.\n"
                + "Gaps even (the config gap, 10 pt by default) between windows and at the screen edges. Note kitty's gap (it snaps to its cell grid). "
                + "Hyper+N, or Hyper+M for a mismatch."),
        CheckStep(
            spoken: "Open a new Brave window. It should join the bottom of the stack and take focus. "
                + "The stack heights should be equal again. Press Hyper N.",
            panel: "Open a new Brave window (Cmd+N): it joins the bottom of the stack and takes focus; "
                + "stack heights equal again. Hyper+N."),
        CheckStep(
            spoken: "Focus. Press Meh H and Meh L to focus the master and the stack. Press Meh J and Meh K to focus "
                + "the next and previous stack window. Where nothing is there, nothing should happen. Press Hyper N.",
            panel: "Focus: Meh+H master, Meh+L stack; Meh+J next and Meh+K previous in the stack. "
                + "A direction with nothing there does nothing. Nothing moves. Hyper+N."),
        CheckStep(
            spoken: "Swaps. Press Hyper H to swap the focused stack window with the master. "
                + "Press Hyper L to swap the master with the last focused stack window. Press Hyper N.",
            panel: "Swaps: Hyper+H swaps the focused stack window with the master; Hyper+L swaps the master "
                + "with the last focused stack window. Hyper+N."),
        CheckStep(
            spoken: "Moves. Press Hyper J and Hyper K to move the focused stack window down and up the stack. "
                + "At the ends nothing should happen. Press Hyper N.",
            panel: "Moves: Hyper+J / Hyper+K move the focused window down / up the stack. "
                + "At either end: nothing happens. Hyper+N."),
        CheckStep(
            spoken: "Close the master. The top stack window should become the master. Press Hyper N.",
            panel: "Close the master (Cmd+W): the top stack window becomes the master. Hyper+N."),
        CheckStep(
            spoken: "Close a stack window. The stack heights should be equal again. Press Hyper N.",
            panel: "Close a stack window (Cmd+W): stack heights equal again. Hyper+N."),
        CheckStep(
            spoken: "In VS Code open the Open dialog. It should float. Press Hyper N, then close the dialog.",
            panel: "In VS Code open a dialog (File ▸ Open…, Cmd+O): it floats, no slot. Hyper+N, then close it."),
        CheckStep(
            spoken: "Finder. Open a Finder window with two tabs. Press Hyper N.",
            panel: "Finder: open a window, add a second tab (Cmd+T). One slot only. Hyper+N."),
        CheckStep(
            spoken: "Switch to the other Finder tab. Still one slot. Press Hyper N.",
            panel: "Switch Finder tab (Ctrl+Tab). Still one slot. Hyper+N."),
        CheckStep(
            spoken: "Close one Finder tab. Still one slot. Press Hyper N.",
            panel: "Close one Finder tab (Cmd+W). Still one slot. Hyper+N."),
        CheckStep(
            spoken: "Hold a window's title bar, press Meh Right arrow, release the mouse. Then look at the other Space. "
                + "The window should join the bottom of its stack, or become its master and fill the screen if that Space is empty. "
                + "Press Hyper N.",
            panel: "Hold a window's title bar and press Meh+→; release the mouse, then look at the other Space. "
                + "The window joins the bottom of its stack, or becomes its master (filling the screen) if that Space is empty. "
                + "Hyper+N."),
        CheckStep(
            spoken: "Switch Spaces with Meh 1 to 9 and Meh arrows, and back. Each Space should keep its layout. "
                + "Press Hyper N.",
            panel: "Switch Spaces with Meh+1–9 and Meh+←/→ and back: each Space keeps its layout. Hyper+N."),
        CheckStep(
            spoken: "Cmd Tab to another window, then click one. Focus should follow and nothing should move. "
                + "Press Hyper N.",
            panel: "Cmd+Tab to another window, then click a window: focus follows, nothing moves. Hyper+N."),
        CheckStep(
            spoken: "Choose Pause in the iWM menu. The windows should stay where they are. Press Hyper N.",
            panel: "Menu bar ▸ iWM ▸ Pause: windows stay where they are. Hyper+N."),
        CheckStep(
            spoken: "Choose Resume. The windows should tile again. Press Hyper N.",
            panel: "Menu bar ▸ iWM ▸ Resume: windows tile again. Hyper+N."),
        CheckStep(
            spoken: "Optional, only with an external display. Rotate it ninety degrees in System Settings, Displays, "
                + "Rotation. The master should be on top and the rows full width. Rotate it back. "
                + "Without an external display, press Hyper N now. Otherwise press Hyper N when done.",
            panel: "Optional (external display only): System Settings ▸ Displays ▸ Rotation ▸ 90°. "
                + "Master on top, full-width rows. Then rotate back.\n"
                + "No external display: skip, Hyper+N. Hyper+N when done."),
        CheckStep(
            spoken: "Done. Quit iWM from the menu bar. Windows should stay where they are.",
            panel: "Done. Quit iWM from the menu bar: windows stay where they are. "
                + "Record results in the phase file's Notes."),
    ]
}
