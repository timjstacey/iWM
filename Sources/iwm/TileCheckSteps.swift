/// The guided hand run of phase 10 (`--tile-check`): M1 tiling on both displays (laptop and Dell,
/// or two external displays with the lid closed). Run with
/// Brave, VS Code and kitty (4 to 6 windows) already open on both displays when iWM starts.
extension StateCheck {
    static let tileSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. In System Settings, Desktop and Dock, turn off the three Window Tiling toggles. "
                + "Have Brave, VS Code and kitty open, four to six windows on both displays, before iWM starts. "
                + "Press Hyper N.",
            panel: "Setup: System Settings ▸ Desktop & Dock ▸ turn OFF the three Window Tiling toggles "
                + "(drag to left/right edge to tile; drag to menu bar to fill screen; hold ⌥ while dragging to tile).\n"
                + "Brave, VS Code and kitty must be open (4–6 windows, on both displays) before iWM starts; "
                + "if not, quit iWM, open them and run again. Press Hyper+N."),
        CheckStep(
            spoken: "Adoption. Each display should show its windows as columns in their old left to right order. "
                + "Check the gaps: even between columns and at both edges of both displays. Note kitty's gap. "
                + "Press Hyper N, or Hyper M for a mismatch.",
            panel: "Adoption: each display shows its windows as columns, in their old left-to-right order.\n"
                + "Gaps even between columns and at both edges of both displays. Note kitty's gap (it snaps to its cell grid). "
                + "Hyper+N for the dump."),
        CheckStep(
            spoken: "Open a new Brave window. It should join right of the focused column. Press Hyper N.",
            panel: "Open a new Brave window (Cmd+N): it joins right of the focused column and takes focus. Hyper+N."),
        CheckStep(
            spoken: "Scroll with Meh L and Meh H. Columns not fully in view must be invisible on both displays. "
                + "Press Hyper N.",
            panel: "Scroll with Meh+L and Meh+H on each display. Parked columns must not show at either display's "
                + "bottom edge or at the seam between the displays. Hyper+N."),
        CheckStep(
            spoken: "Close a window. The columns should reflow. Press Hyper N.",
            panel: "Close a window (Cmd+W): the strip reflows, gaps stay even. Hyper+N."),
        CheckStep(
            spoken: "In VS Code open the Open dialog. It should float. Press Hyper N, then close the dialog.",
            panel: "In VS Code open a dialog (File ▸ Open…, Cmd+O): it floats, no column. Hyper+N, then close it."),
        CheckStep(
            spoken: "Finder. Open a Finder window with two tabs. Press Hyper N.",
            panel: "Finder: open a window, add a second tab (Cmd+T). One column only. Hyper+N."),
        CheckStep(
            spoken: "Switch to the other Finder tab. Still one column. Press Hyper N.",
            panel: "Switch Finder tab (Ctrl+Tab). Still one column. Hyper+N."),
        CheckStep(
            spoken: "Close one Finder tab. Still one column. Press Hyper N.",
            panel: "Close one Finder tab (Cmd+W). Still one column. Hyper+N."),
        CheckStep(
            spoken: "Hold a window's title bar, press Meh Right arrow, release. It should join the other strip. "
                + "Press Hyper N.",
            panel: "Hold a window's title bar and press Meh+→; release. It joins the other Space's strip "
                + "(look there too). Hyper+N."),
        CheckStep(
            spoken: "Switch Spaces with Meh 1 to 9 and Meh arrows on each display, and back. iWM should follow. "
                + "Press Hyper N.",
            panel: "Switch Spaces with Meh+1–9 and Meh+←/→ on each display and back: iWM follows, each Space "
                + "keeps its strip. Hyper+N."),
        CheckStep(
            spoken: "Cmd Tab to another window, then click one. It should focus and scroll into view. Press Hyper N.",
            panel: "Cmd+Tab to a window in another column, then click a window: it focuses and scrolls into view. Hyper+N."),
        CheckStep(
            spoken: "Choose Pause in the iWM menu. Parked windows should come back on screen. Press Hyper N.",
            panel: "Menu bar ▸ iWM ▸ Pause: parked windows come back on screen. Hyper+N."),
        CheckStep(
            spoken: "Choose Resume. The windows should tile again. Press Hyper N.",
            panel: "Menu bar ▸ iWM ▸ Resume: windows tile again. Hyper+N."),
        CheckStep(
            spoken: "Done. Quit iWM from the menu bar. Windows should come back on screen.",
            panel: "Done. Quit iWM from the menu bar: parked windows come back on screen. "
                + "Record results in the phase file's Notes."),
    ]
}
