/// The guided hand run of phase 19 (`--mouse-check`): edge drags, drops and minimum widths, on the
/// laptop (or the menu-bar display with the lid closed); steps 7 and 8 need a second display. Run with
/// Brave, VS Code and kitty open on one Space of the laptop when iWM starts, and the second display's
/// active Space empty or with one window. Hyper+G advances; Hyper+M marks a mismatch.
extension StateCheck {
    static let mouseSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Have one Brave, one VS Code and one kitty window on one Space of the laptop, before iWM "
                + "starts, and the second display's Space empty or with one window. The master should be on the left, "
                + "two stack windows on the right, with borders as in the last run. Press Hyper G.",
            panel: "Setup: Brave, VS Code and kitty on one laptop Space before iWM starts; the second display's Space "
                + "empty or with one window. Master left, two stack windows right, borders as in the border check. "
                + "Hyper+G."),
        CheckStep(
            spoken: "Drag the master's right edge to about two thirds and release. The divider follows, the stack "
                + "narrows, and the borders come back around the final frames only. Then drag a stack window's left "
                + "edge back to the middle: the same. Press Hyper G.",
            panel: "Drag the master's right edge to about 2/3 and release: the divider follows, the stack narrows, "
                + "borders come back around the final frames only. Drag a stack window's left edge back to the "
                + "middle: same. Hyper+G."),
        CheckStep(
            spoken: "Drag the edge between two stack windows down and release. Both rows change, and a third row, if "
                + "there is one, keeps its height. Then drag the top stack window's bottom edge up past Brave's "
                + "minimum height: it stops at the minimum and nothing overlaps. Press Hyper G.",
            panel: "Drag the edge between two stack windows down, release: both rows change, a third row keeps its "
                + "height. Drag the top stack window's bottom edge up past Brave's minimum height: it stops at the "
                + "minimum, nothing overlaps. Hyper+G."),
        CheckStep(
            spoken: "Drag an outer edge: the master's left edge, the stack's right edge, and the top of the top stack "
                + "window. Each snaps back on release and nothing else changes. Press Hyper G.",
            panel: "Drag an outer edge (the master's left, the stack's right, the top of the top stack window): it "
                + "snaps back on release, nothing else changes. Hyper+G."),
        CheckStep(
            spoken: "Drag a window by its title bar so the cursor ends over its own slot or the desktop, and release. "
                + "It snaps back to its slot and its border returns around the slot. Do the same with a corner drag "
                + "into the stack. Press Hyper G.",
            panel: "Drag a window by its title bar, release with the cursor over its own slot or the desktop: it "
                + "snaps back to its slot, its border returns around the slot. Same for a corner drag into the "
                + "stack. Hyper+G."),
        CheckStep(
            spoken: "Drag a stack window by its title bar and release with the cursor over the master. The two swap: "
                + "the dragged window is the master, focused and peach, and the old master takes its stack slot; "
                + "the sizes stay. Then drag it onto a stack window: they swap the same way. Press Hyper G.",
            panel: "Drag a stack window by its title bar, release with the cursor over the master: they swap, the "
                + "dragged window is master, focused, peach; the old master takes its stack slot; sizes stay. Drag it "
                + "onto a stack window: same swap. Hyper+G."),
        CheckStep(
            spoken: "Needs the second display. Drag a stack window to the second display and release. It joins the "
                + "bottom of that display's stack, or fills it if it was empty, focused and peach, and the laptop's "
                + "tile closes the gap. Drag it back: it joins the bottom of the laptop's stack. Press Hyper G.",
            panel: "Second display: drag a stack window to it, release: it joins the bottom of that stack (or fills "
                + "it if empty), focused, peach; the laptop's tile closes the gap. Drag it back: it joins the bottom "
                + "of the laptop's stack. Hyper+G."),
        CheckStep(
            spoken: "Needs the second display. Drag Brave, whose minimum width is about five hundred, to the second "
                + "display's tile while its stack is full. It must not float on a wide display: the log shows no "
                + "too wide line. Press Hyper G.",
            panel: "Second display: drag Brave (minimum width about 500) to its tile while the stack is full: no float "
                + "on a wide display (log shows no `too wide`). Hyper+G."),
        CheckStep(
            spoken: "Optional, a rotatable display. Rotate it to portrait, in System Settings, Displays, Rotation, "
                + "with a tiled window whose minimum width is over the portrait width. That window floats, the log "
                + "says too wide, and the rest lay out as rows. Drag a row edge: the rows change. Rotate back. "
                + "Press Hyper G.",
            panel: "Optional, rotatable display: rotate to portrait (System Settings > Displays > Rotation) with a "
                + "tiled window whose minimum width is over the portrait width: it floats (log `too wide`), the rest "
                + "lay out as rows. Drag a row edge: the rows change. Rotate back. Hyper+G."),
        CheckStep(
            spoken: "Press Meh R, then drag an edge. The resize applies and resize mode stays on, since the focus did "
                + "not change. Press Meh R again to turn it off. Record the results in the phase file's Notes.",
            panel: "Meh+R, then drag an edge: the resize applies; resize mode stays on (the focus did not change). "
                + "Meh+R off. Record results in the phase file's Notes."),
    ]
}
