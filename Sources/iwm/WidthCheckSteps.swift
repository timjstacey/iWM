/// The guided hand run of phase 12 (`--width-check`): widths, minimum widths and column moves on the
/// laptop (or the menu-bar display with the lid closed). Run with Brave, VS Code, kitty and System
/// Settings (fixed 740 pt width: it floats) open on the laptop's Space 1 when iWM starts.
extension StateCheck {
    static let widthSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Turn off the three Window Tiling toggles. Have one Brave, one VS Code, one kitty and one System Settings window "
                + "on the laptop's first Space, before iWM starts. Press Hyper N.",
            panel: "Setup: Window Tiling toggles OFF. One Brave, one VS Code, one kitty and one System Settings window in one strip on the "
                + "laptop (or menu-bar display), open before iWM starts. Hyper+N."),
        CheckStep(
            spoken: "Click VS Code and press Meh F. It should fill the screen. Press Meh F again. "
                + "It should return to half the screen, in the same place, beside the same neighbour. Press Hyper N.",
            panel: "Click VS Code. Meh+F: it fills the screen. Meh+F again: back to ½, on the same side of the "
                + "screen beside the same neighbour as before. Hyper+N."),
        CheckStep(
            spoken: "Walk the strip with Meh H and Meh L. The screen should always be filled by whole columns, "
                + "except for a half column with full columns on both sides. Press Hyper N.",
            panel: "Walk the strip with Meh+H / Meh+L. The screen is always filled by whole columns, no gap of "
                + "empty desktop, except a ½ column with full columns on both sides. Hyper+N."),
        CheckStep(
            spoken: "Click System Settings. Its width is fixed at seven hundred forty points, so it can fill "
                + "neither half nor the full screen. It should float, and the strip should close up. Press Hyper N.",
            panel: "Click System Settings (fixed width 740 pt: fits neither ½ nor full). It floats "
                + "(`resize refused` in the log) and the strip closes up; Meh+H / Meh+L still fill the screen. Hyper+N."),
        CheckStep(
            spoken: "Press Hyper H and Hyper L to move the focused column along the strip. "
                + "Try both at the ends of the strip, where nothing should happen. Press Hyper N.",
            panel: "Hyper+H / Hyper+L move the focused column along the strip; focus follows it and it stays in view. "
                + "At either end: nothing happens. Hyper+N."),
        CheckStep(
            spoken: "Move Brave to another Space. Hold Brave's title bar, press Meh Right arrow, release, "
                + "then press Meh Right arrow to follow it. Press Meh F twice. Brave should stay at least five "
                + "hundred points wide and not float. Press Hyper N.",
            panel: "Move Brave to another Space: hold its title bar, Meh+→, release, then Meh+→ to follow. "
                + "Meh+F twice: Brave stays at least 500 pt wide, no float. Hyper+N."),
        CheckStep(
            spoken: "Choose Pause in the iWM menu, then Resume. The windows should tile again. "
                + "Press Hyper N.",
            panel: "Menu bar ▸ iWM ▸ Pause, then Resume: windows tile again. Hyper+N."),
        CheckStep(
            spoken: "Done. Quit iWM from the menu bar. Windows should come back on screen.",
            panel: "Done. Quit iWM from the menu bar: parked windows come back on screen. "
                + "Record results in the phase file's Notes."),
    ]
}
