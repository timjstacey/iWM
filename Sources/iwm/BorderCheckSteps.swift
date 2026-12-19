/// The guided hand run of phase 18 (`--border-check`): focus borders, resize mode, minimum heights
/// and a hung app, on the laptop (or the menu-bar display with the lid closed). Run with Brave,
/// VS Code and kitty open on one Space when iWM starts. Hyper+G advances; Hyper+M marks a mismatch.
extension StateCheck {
    static let borderSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Have one Brave, one VS Code and one kitty window on one Space, before iWM starts. "
                + "Every tiled window should have a thin dark border just outside it, with matching corners. "
                + "The focused one should be peach. Press Hyper G.",
            panel: "Setup: Brave, VS Code and kitty on one Space before iWM starts. Every tiled window has a thin dark "
                + "border just outside it, corners matching; the focused one is peach. Hyper+G."),
        CheckStep(
            spoken: "Press Meh H, J, K and L, click a window, and press Command Tab. The peach border should follow "
                + "focus at once and nothing else should change colour. Press Hyper G.",
            panel: "Meh+H/J/K/L, a click, Cmd+Tab: peach follows focus at once; nothing else changes colour. Hyper+G."),
        CheckStep(
            spoken: "Click a window that is under another, after Meh F. No border should show over a window it belongs "
                + "under. Press Meh F: the full screen window has the peach border and the others are hidden under it. "
                + "Press Meh F again. Then press Hyper G.",
            panel: "Click a window under another (overlap after Meh+F): no border shows over a window it belongs under. "
                + "Meh+F: the full-screen window has the peach border, the others' borders are hidden under it. "
                + "Meh+F back. Hyper+G."),
        CheckStep(
            spoken: "Focus a stack window and press Meh T. Its border should go. Press Meh T again: it is back at the "
                + "bottom of the stack and peach. Then open the VS Code Open dialog: every border should go dark. "
                + "Close the dialog and press Hyper G.",
            panel: "Meh+T on a stack window: its border goes. Meh+T again: back at the bottom of the stack, peach. "
                + "Open the VS Code Open dialog (Cmd+O): every border goes dark (a floating window has focus). "
                + "Close it. Hyper+G."),
        CheckStep(
            spoken: "Drag a window by its title bar and hold. Its border should be gone. Release: the window stays where you dropped it (snapping back is phase 19) and "
                + "the border returns around it. Then drag an edge of a window and release: the same. Press Hyper G.",
            panel: "Drag a window by its title bar and hold: its border is gone. Release: it stays where dropped (snap-back is phase 19) and the "
                + "border returns around it. Edge-drag a window and release: same. Hyper+G."),
        CheckStep(
            spoken: "Switch to an empty Space and back with Meh 2 and Meh 1. There should be no stray borders on the "
                + "empty Space, and borders back on return. Carry a window to Space 2 with its title bar and Meh Right: "
                + "its border shows there and none is left on Space 1. Press Hyper G.",
            panel: "Switch to an empty Space and back (Meh+2, Meh+1): no stray borders on the empty Space, borders back on "
                + "return. Carry a window to Space 2 (title bar + Meh+→): its border shows there, none is left on "
                + "Space 1. Hyper+G."),
        CheckStep(
            spoken: "Press Meh R. The active border turns red. Meh H and Meh L move the divider, Meh J and Meh K move the "
                + "stack edges, five percent per press. At the limit a press does nothing, and the next press the "
                + "other way moves at once. Press Meh R again: back to peach, and Meh H moves focus again. "
                + "Press Hyper G.",
            panel: "Meh+R: the active border turns red. Meh+H / Meh+L move the divider, Meh+J / Meh+K move the stack "
                + "edges, 5% per press; at the limit a press does nothing, and the next press the other way moves at "
                + "once. Meh+R: back to peach, Meh+H moves focus again. Hyper+G."),
        CheckStep(
            spoken: "Press Meh R, then Escape. Resize mode is off. Escape in kitty works normally afterwards. Press Meh R, "
                + "then click another window: resize mode is off and the new window is peach. Press Hyper G.",
            panel: "Meh+R, then Escape: off. Escape in kitty works normally afterwards. Meh+R, then click another "
                + "window: off, the new window peach. Hyper+G."),
        CheckStep(
            spoken: "Open windows until the stack has six or more, with Brave and VS Code among them. Brave and VS Code "
                + "should keep their height, the others share the rest, and nothing overlaps. The log shows minimum "
                + "height. Press Hyper G.",
            panel: "Open windows (Cmd+N) until the stack has 6 or more, Brave and VS Code among them: Brave and VS Code "
                + "keep their height, the others share the rest, nothing overlaps (log: `minimum height`). Hyper+G."),
        CheckStep(
            spoken: "Hung app. This freezes a spare TextEdit window, never your terminal. Run the first command on the "
                + "panel, let the new TextEdit window tile, then run the second. Press Command Tab to TextEdit and back, "
                + "then press Meh F in Brave. iWM should still answer at once: Brave fills the screen. Press Meh F "
                + "again, run the last command, and press Hyper G.",
            panel: "Hung app (freezes a spare TextEdit, not your terminal). 1) `open -n -a TextEdit`, wait for it to "
                + "tile. 2) `kill -STOP $(pgrep -nx TextEdit)`. Cmd+Tab to TextEdit and back, Meh+F in Brave: iWM "
                + "answers at once. Meh+F back. 3) `kill -CONT $(pgrep -nx TextEdit)`, then quit it. Hyper+G."),
        CheckStep(
            spoken: "Optional, portrait display. Press Meh R. Meh H and Meh L do nothing, Meh J and Meh K move the row "
                + "edges. Press Meh R again. Press Hyper G.",
            panel: "Optional, portrait display: Meh+R, Meh+H/L do nothing, Meh+J/K move the row edges. Meh+R off. Hyper+G."),
        CheckStep(
            spoken: "Pause iWM from the menu bar. All borders should go. Resume: they come back. Then quit iWM: all "
                + "borders go and the windows stay. Record the results in the phase file's Notes.",
            panel: "Pause from the menu: all borders go. Resume: back. Quit: all borders go, windows stay where they "
                + "are. Record results in the phase file's Notes."),
    ]
}
