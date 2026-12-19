/// The guided hand run of phase 22 (`--float-border-check`): borders on floating app windows, none on
/// dialogs and popovers, on the laptop (or the menu-bar display with the lid closed). Run with Brave,
/// VS Code and kitty tiled on one Space when iWM starts, and TextEdit for the dialog step.
/// Hyper+G advances; Hyper+M marks a mismatch.
extension StateCheck {
    static let floatBorderSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Have one Brave, one VS Code and one kitty window tiled on one Space, before iWM starts. "
                + "Open System Settings. It should have a thin dark border, and peach when you click it. The tiled "
                + "windows' borders go dark. Press Hyper G.",
            panel: "Setup: Brave, VS Code and kitty tiled on one Space before iWM starts. Open System Settings: dark "
                + "border around it, peach when clicked; the tiled windows' borders go dark. Hyper+G."),
        CheckStep(
            spoken: "Focus a stack window and press Meh T. It keeps a border and stays peach. Press Meh R: nothing "
                + "happens, the border stays peach and does not turn red. Press Meh T again: it is back in the "
                + "stack and peach. Press Hyper G.",
            panel: "Meh+T on a stack window: it keeps a border and stays peach. Meh+R: nothing happens (border stays "
                + "peach, not red). Meh+T again: back in the stack, peach. Hyper+G."),
        CheckStep(
            spoken: "Drag System Settings by its title bar and hold. Its border should be gone. Release: the border "
                + "is back around it. Press Hyper G.",
            panel: "Drag System Settings by its title bar and hold: its border is gone. Release: back around it. Hyper+G."),
        CheckStep(
            spoken: "In TextEdit press Command O. The Open panel should have no border, and every border should be "
                + "dark. Cancel it. Press Hyper G.",
            panel: "TextEdit, Cmd+O: the Open panel has no border; every border is dark. Cancel. Hyper+G."),
        CheckStep(
            spoken: "Click a menu bar extra or a Control Centre module. The popover should have no border. "
                + "Press Hyper G.",
            panel: "Click a menu-bar extra or a Control Centre module: no border on the popover. Hyper+G."),
        CheckStep(
            spoken: "Minimise System Settings: its border goes. Restore it: the border is back. Press Command H in "
                + "System Settings: the border goes. Show it again, then press Hyper G.",
            panel: "Minimise System Settings: border gone; restore: back. Cmd+H System Settings: border gone. "
                + "Show it again. Hyper+G."),
        CheckStep(
            spoken: "With System Settings open on Space 1, press Meh 2 and then Meh 1. There should be no stray border "
                + "on Space 2, and the border is back on return. Press Hyper G.",
            panel: "Meh+2 and Meh+1 with System Settings open on Space 1: no stray border on Space 2, back on "
                + "return. Hyper+G."),
        CheckStep(
            spoken: "Quit System Settings and TextEdit. Its border goes with it. Record the results in the phase "
                + "file's Notes.",
            panel: "Quit System Settings and TextEdit; the border goes with the window. Record results in the phase "
                + "file's Notes."),
    ]
}
