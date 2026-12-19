/// The guided hand run of phase 17 (`--width-check`): full screen, float and height limits on the
/// laptop (or the menu-bar display with the lid closed). Run with Brave, VS Code, kitty and System
/// Settings (fixed 740 pt width) open on one Space when iWM starts. Hyper+G advances; Hyper+M marks
/// a mismatch.
extension StateCheck {
    static let widthSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Turn off the three Window Tiling toggles. Have one Brave, one VS Code, one kitty and one System Settings window "
                + "on one Space, before iWM starts. Press Hyper G.",
            panel: "Setup: Window Tiling toggles OFF. One Brave, one VS Code, one kitty and one System Settings window on "
                + "one Space of the laptop (or menu-bar display), open before iWM starts. Hyper+G."),
        CheckStep(
            spoken: "Focus the master and press Meh F. It should fill the screen and be in front. "
                + "Press Meh F again. It should go back. Press Hyper G.",
            panel: "Focus the master. Meh+F: it fills the screen and is in front. Meh+F again: back in its place. Hyper+G."),
        CheckStep(
            spoken: "Focus a stack window and press Meh F. Then open a new kitty window. Full screen should end "
                + "and the new window should join the stack. Press Hyper G.",
            panel: "Focus a stack window, Meh+F: it fills the screen. Open a new kitty window (Cmd+N): full screen ends "
                + "and the new window joins the stack. Hyper+G."),
        CheckStep(
            spoken: "Focus a stack window and press Meh T. It should keep its frame and the other windows should "
                + "close up. Press Hyper G.",
            panel: "Focus a stack window, Meh+T: it floats and keeps its frame; the others close up. Hyper+G."),
        CheckStep(
            spoken: "Press Meh T again. The window should return to the bottom of the stack, focused. Press Hyper G.",
            panel: "Meh+T again: the window is back at the bottom of the stack, focused. Hyper+G."),
        CheckStep(
            spoken: "In VS Code open the Open dialog and press Meh T. Nothing should happen, and the log should say "
                + "ignored. Press Hyper G, then close the dialog.",
            panel: "In VS Code open a dialog (Cmd+O) and press Meh+T: nothing happens; the log says "
                + "`toggle-float ignored`. Hyper+G, then close the dialog."),
        CheckStep(
            spoken: "Open windows until the stack has six or more. They should get short and none should float. "
                + "The log may show height miss. Press Hyper G.",
            panel: "Open windows (Cmd+N) until the stack has 6 or more: they get short, none floats "
                + "(the log may show `height miss`). Hyper+G."),
        CheckStep(
            spoken: "System Settings. It should float where it is and take no place in the stack. Press Hyper G.",
            panel: "System Settings: it floats (always, by app rule) and takes no place in the stack. Hyper+G."),
        CheckStep(
            spoken: "Done. Quit iWM from the menu bar. Windows should stay where they are.",
            panel: "Done. Quit iWM from the menu bar: windows stay where they are. "
                + "Record results in the phase file's Notes."),
    ]
}
