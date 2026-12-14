/// The guided hand run of phase 21 (`--config-check`): the config file, Reload config, errors in the
/// menu bar, and defaults again, on the laptop (or the menu-bar display with the lid closed). Run with
/// Brave, VS Code and kitty open on one Space when iWM starts. `scripts/run.sh --config-check` points
/// iWM at `logs/config-check.toml` and deletes it first, so your real config is never touched. Run the
/// commands from the iWM repository. Hyper+N advances; Hyper+M marks a mismatch.
extension StateCheck {
    static let configSteps: [CheckStep] = [
        CheckStep(
            spoken: "Setup. Have one Brave, one VS Code and one kitty window on one Space, before iWM starts. There is "
                + "no config file, so these are the defaults. Gaps are 10 points, borders are 4 points and peach on "
                + "the focused window. Open the iWM menu: the first item says Config, defaults, no file. Press Hyper N.",
            panel: "Setup: Brave, VS Code and kitty on one Space before iWM starts; logs/config-check.toml does not exist. "
                + "Defaults: gaps 10 pt, 4 pt borders, peach on the focused window. Menu's first item: "
                + "`Config: defaults (no file)`. Hyper+N."),
        CheckStep(
            spoken: "In a terminal in the iWM folder, run the command on the panel to copy the example config. Then "
                + "choose Reload config in the iWM menu. Nothing on screen changes, and the menu's first item now shows "
                + "the file path. Press Hyper N.",
            panel: "In the iWM repo run `cp docs/config.example.toml logs/config-check.toml`, then menu > Reload config. "
                + "HUD: `Config reloaded`. Nothing on screen changes; the menu's first item shows the path. Hyper+N."),
        CheckStep(
            spoken: "Edit the file. In the bindings table, change meh plus h for focus left to meh plus y. In the borders "
                + "table, change active to green, a six a three e one a one. Save and choose Reload config. The "
                + "focused border turns green. Meh Y moves focus left, and Meh H does nothing. Press Hyper N.",
            panel: "Edit logs/config-check.toml: in [bindings] `\"meh+h\" = \"focus-left\"` becomes "
                + "`\"meh+y\" = \"focus-left\"`; in [borders] `active = \"#a6e3a1\"`. Save, menu > Reload config. "
                + "The focused border turns green. Meh+Y focuses left, Meh+H does nothing. Hyper+N."),
        CheckStep(
            spoken: "Press Meh R: the active border turns red. Choose Reload config. Resize mode turns off, the border "
                + "goes back to green, and Meh Y moves focus. Press Hyper N.",
            panel: "Meh+R: red border (resize mode). Menu > Reload config: resize mode off, border back to green, "
                + "Meh+Y moves focus. Hyper+N."),
        CheckStep(
            spoken: "Edit the file again: width to two, and gap to twenty four. Save and choose Reload config. The "
                + "borders get thinner, the gaps wider, and every window is laid out again. Press Hyper N.",
            panel: "Edit logs/config-check.toml: `width = 2` in [borders], `gap = 24` at the top. Save, menu > Reload "
                + "config: thinner borders, wider gaps, every window laid out again. Hyper+N."),
        CheckStep(
            spoken: "Break it. Change focus left to focus l f t, and the active colour to hash z z z z z z. Save and "
                + "choose Reload config. The menu bar icon shows a warning. The menu's first item shows the first error "
                + "with its line, and says and one more. Meh Y still moves focus, and the border is still green. Press "
                + "Hyper N.",
            panel: "Edit: `\"meh+y\" = \"focus-lft\"` and `active = \"#zzzzzz\"`. Save, menu > Reload config: warning "
                + "icon; the first menu item shows the first error with its line, then `… and 1 more`; HUD shows the "
                + "error. Meh+Y still focuses, border still green, width 2, gap 24. Hyper+N."),
        CheckStep(
            spoken: "Fix both: focus left and the colour. Save and choose Reload config. The warning is gone and the "
                + "menu's first item shows the path again. Press Hyper N.",
            panel: "Fix: `\"meh+y\" = \"focus-left\"` and `active = \"#a6e3a1\"`. Save, menu > Reload config: warning "
                + "gone, the first item shows the path again. Hyper+N."),
        CheckStep(
            spoken: "Delete the file with the command on the panel and choose Reload config. Every default is back: "
                + "peach, four points, gap ten, and Meh H moves focus. The menu says defaults, no file. Press Hyper N.",
            panel: "Run `rm logs/config-check.toml`, menu > Reload config: peach, 4 pt borders, gap 10, Meh+H moves "
                + "focus (Meh+Y does nothing). Menu: `Config: defaults (no file)`. Hyper+N."),
        CheckStep(
            spoken: "Quit iWM from the menu bar. Record the results in the phase file's Notes.",
            panel: "Quit from the menu. Record results in the phase file's Notes."),
    ]
}
