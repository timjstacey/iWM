/// The guided hand run of phase 20 (`--space-check`): native Spaces with iWM running, on the laptop (or
/// the menu-bar display with the lid closed). Run with TextEdit, Brave and VS Code tiled on Space 1 of
/// the laptop and at least 3 Spaces per display. Hyper+G advances; Hyper+M marks a mismatch.
extension StateCheck {
    static let spaceSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Have TextEdit, Brave and VS Code tiled on Space 1 of the laptop, and at least three Spaces "
                + "on each display, before iWM starts. Press Hyper G.",
            panel: "Setup: TextEdit, Brave and VS Code tiled on Space 1 of the laptop, at least 3 Spaces per display, "
                + "before iWM starts. Hyper+G."),
        CheckStep(
            spoken: "Press Meh 2, then Meh 1, then swipe to Space 2 and back with the trackpad. The layout should not "
                + "change and there should be no stray borders. Press Hyper G.",
            panel: "Meh+2, Meh+1, then a trackpad swipe there and back: no layout change, no stray borders. Hyper+G."),
        CheckStep(
            spoken: "Hold TextEdit's title bar, press Meh 2, and release. It should fill Space 2, focused, with a peach "
                + "border. Return to Space 1: its stack has closed up. Press Hyper G.",
            panel: "Hold TextEdit's title bar, Meh+2, release: it fills Space 2, focused, peach. Back on Space 1 the "
                + "stack has closed up. Hyper+G."),
        CheckStep(
            spoken: "Open Mission Control and drag Brave onto Space 3's thumbnail. Open Space 3: Brave is already in "
                + "place, with no jump, and Space 1 has closed up. Opening and closing Mission Control alone changes "
                + "nothing. Press Hyper G.",
            panel: "Mission Control: drag Brave onto Space 3's thumbnail. Open Space 3: Brave is in place on arrival "
                + "(no jump); Space 1 has closed up. Opening and closing Mission Control alone changes nothing. Hyper+G."),
        CheckStep(
            spoken: "Press the green button on VS Code. Space 1 lays out again without it. Leave full screen: it rejoins "
                + "the bottom of the stack. Press Hyper G.",
            panel: "Green button on VS Code: Space 1 re-lays out without it. Leave full screen: it rejoins the bottom "
                + "of the stack. Hyper+G."),
        CheckStep(
            spoken: "Assign TextEdit to All Desktops from the Dock's Options menu. It leaves the layout and keeps a "
                + "border, dark or peach. It has a border on Meh 2 and on Meh 1. Assign it back to This Desktop: it "
                + "rejoins the layout. Press Hyper G.",
            panel: "Dock > Options: assign TextEdit to All Desktops. It leaves the layout, keeps a dark/peach border, "
                + "and is bordered on Meh+2 and Meh+1. Assign it back to This Desktop: it rejoins. Hyper+G."),
        CheckStep(
            spoken: "Add a Space in Mission Control, put a window on it, then remove that Space. The window joins the "
                + "stack where macOS puts it. Press Hyper G.",
            panel: "Mission Control: add a Space, put a window on it, remove that Space. The window joins the stack "
                + "where macOS puts it; no errors in the log. Hyper+G."),
        CheckStep(
            spoken: "Focus TextEdit and press Hyper 2. Then Brave, then VS Code, ten sends in all, spread across the "
                + "three apps. Each window lands on Desktop 2, focused, and the cursor is back where it was. "
                + "Press Hyper G.",
            panel: "Hyper+2 on TextEdit, Brave and VS Code, 10 sends in all (counted from the log): each lands on "
                + "Desktop 2, focused, and the cursor is back where it was. Hyper+G."),
        CheckStep(
            spoken: "Repeat the title-bar trick and Hyper 2 towards the other display's first Desktop, using that "
                + "Desktop's number. Note what macOS does. Press Hyper G.",
            panel: "Repeat the title-bar trick (Meh+N) and Hyper+N towards the other display's first Desktop. "
                + "Record what macOS does. Hyper+G."),
        CheckStep(
            spoken: "Done. Record the results in the phase file's Notes. Quit iWM from the menu bar.",
            panel: "Done. Record the results in the phase file's Notes. Quit iWM from the menu bar."),
    ]
}
