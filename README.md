# iWM

A small macOS window manager that tiles each native Space on each display in one of three layouts:
a master window and a stack of the others, a master window and a deck of the others, or a single
deck. Keyboard shortcuts move focus and swap or move windows. It runs with SIP on and needs only the Accessibility permission.

## Requirements
- macOS 26 or later (developed on macOS 27.2.1, Apple Silicon), Xcode with Swift 6.2+.

## Install
1. Install Xcode (Swift 6.2+).
2. Create the signing identity once per Mac. macOS ties the Accessibility grant to the app's
   signing identity, so iWM is signed with a stable self-signed one called "iWM Dev":
   ```sh
   scripts/make-dev-cert.sh    # creates "iWM Dev" in the login keychain; asks for your password
   ```
3. Build, install to `/Applications/iWM.app` and start it:
   ```sh
   scripts/install.sh
   ```
4. Grant Accessibility: System Settings ▸ Privacy & Security ▸ Accessibility, enable iWM. The
   script prints `axTrusted=true` once the grant is in place. The grant survives updates.
5. Config: copy the example to `~/.config/iwm/config`. The file name is `config`, with no `.toml`
   extension. Then edit it (see [Config](#config)):
   ```sh
   mkdir -p ~/.config/iwm && cp config.example.toml ~/.config/iwm/config
   ```
6. Set up the macOS Space shortcuts (see [macOS Space shortcuts](#macos-space-shortcuts-required-for-send-to-desktop)).
7. Optional: choose "Launch at Login" from the menu-bar icon. If the menu shows "approve in
   Settings", click it and allow iWM under Login Items.
8. Logs: when started from Finder, the login item or `open`, iWM writes `~/Library/Logs/iWM/iwm-<date>.log`
   and keeps 7 days.
9. Update: `git pull && scripts/install.sh`.
10. Uninstall:
    ```sh
    # quit iWM, and turn off Launch at Login first
    rm -rf /Applications/iWM.app ~/Library/Logs/iWM
    tccutil reset Accessibility dev.iwm.app
    security delete-identity -c "iWM Dev"    # optional: removes the signing identity
    ```

## Run
Dev runs build `build/iWM.app` with `scripts/make-app.sh` (a release build signed with "iWM Dev"),
and `swift build` makes a debug build.

```sh
scripts/make-app.sh             # build/iWM.app
scripts/run.sh                  # launch build/iWM.app; logs to logs/iwm-<time>.log
scripts/run.sh --print-trust    # print whether iWM has the Accessibility grant, then exit
scripts/run.sh --hotkey-check   # guided check that iWM's hotkeys fire in each app
scripts/run.sh --state-check    # guided check that "Dump state" matches the screen (phase 09)
scripts/run.sh --tile-check     # guided hand run of master and stack tiling on the laptop (phase 17)
scripts/run.sh --display-check  # guided hand run of display unplug/replug with master and stack tiles (phase 17)
scripts/run.sh --width-check    # guided hand run of full screen, float and short stacks on the laptop (phase 17)
scripts/run.sh --border-check   # guided hand run of focus borders, resize mode and minimum heights on the laptop (phase 18)
scripts/run.sh --mouse-check    # guided hand run of edge drags, drops and minimum widths, laptop plus a second display (phase 19)
scripts/run.sh --float-border-check  # guided hand run of borders on floating windows on the laptop (phase 22)
scripts/run.sh --space-check   # guided hand run of native Spaces, All Desktops windows and Hyper+1–9 on the laptop (phase 20)
scripts/run.sh --config-check   # guided hand run of the config file and Reload config, on logs/config-check.toml (phase 21)
```

To find an app's bundle ID, run `/Applications/iWM.app/Contents/MacOS/iwm --list-apps` (or
`build/iWM.app/Contents/MacOS/iwm --list-apps`). It prints the ID and name of each running regular app,
adds accessory and background apps with `--all`, and exits. It works while iWM runs and needs no
Accessibility grant. `run.sh` is not for it: it quits a running iWM first.

`run.sh` launches through LaunchServices (`open -W`), so macOS checks iWM's own grant, and keeps
the display awake while iWM runs. On first launch, allow iWM in System Settings ▸ Privacy &
Security ▸ Accessibility. The grant survives rebuilds. Quit from the menu-bar icon.
If `/Applications/iWM.app` is running, `run.sh` quits it and starts it again when the run ends. It
refuses to start while another dev copy runs.

## Config
iWM reads `~/.config/iwm/config` (a TOML file named `config`, with no extension) at launch and on
"Reload config" in the menu. Copy `config.example.toml` there and edit it: it lists every key with
its default, the chord and action names, and the value ranges. `--config <path>` reads another file.

`floating-apps` lists the bundle IDs of apps whose windows always float. It replaces the built-in
list (System Settings and Calculator), and "Reload config" applies it to windows already open. Find
an app's ID with `/Applications/iWM.app/Contents/MacOS/iwm --list-apps` (see Run).

`layout` sets how a Space iWM sees for the first time starts: `master-stack`, `master-deck` (master
left and deck right, or master on top and deck below in portrait) or `deck`. A deck layers its
windows on top of each other, the focused one in front; `[deck]` and `[master-deck]` set how far
each window behind the front one is shifted. `stack-limit` switches a `master-stack` Space to
`master-deck` while its stack holds more windows than that. `cycle-layout` (Meh+D) moves the active
Space round the three layouts.

Bindings use two named modifiers, `mod1` and `mod2`. They default to Meh (Ctrl+Option+Shift) and
Hyper (Meh+Cmd) and can be set to other modifier lists in the config. Karabiner-Elements mapping
Caps Lock to Meh, and Caps Lock+Cmd to Hyper, is an optional convenience.

## macOS Space shortcuts (required for send-to-desktop)
iWM leaves Space switching to macOS and sends a window to Desktop N by holding its title bar and
pressing `mod1`+N. Set these up once, with your `mod1` (Meh by default):

1. Create the Desktops you want in Mission Control (up to 9 per display).
2. System Settings ▸ Keyboard ▸ Keyboard Shortcuts ▸ Mission Control: set "Switch to Desktop 1"
   to "Switch to Desktop 9" to `mod1`+1 … `mod1`+9. macOS only lists a Desktop once it exists.
3. Optionally set "Move left a space" and "Move right a space" to `mod1`+← and `mod1`+→.

iWM never binds `mod1`+1–9 or `mod1`+←/→, so these shortcuts stay with macOS. Without them,
send-to-desktop does nothing. After changing `mod1`, change the shortcuts to match.

## Test
```sh
swift test
```
