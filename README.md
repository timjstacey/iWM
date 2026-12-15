# iWM

A small macOS window manager that tiles in a master and stack layout: each native Space on each
display holds one master window and a stack of the others, and keyboard shortcuts move focus and
swap or move windows. It runs with SIP on and needs only the Accessibility permission.

Status: phase 22 (floating borders): floating app windows (System Settings, fixed-size windows, Meh+T) get a focus border too, dialogs and panels do not; on top of phase 21 (config file): `~/.config/iwm/config` sets bindings, border colours and width, and the gap, with Reload config in the menu; on top of phase 19 (mouse): edge-drag resize on mouse-up, snap-back on the same
display, drops onto another display join its stack, too-wide windows float; on top of phase 18 (focus
borders, Meh+R resize mode, learned minimum heights) and the phase-17 MVP (master and stack on every display and Space, Meh+F full screen, Meh+T float). Plan and progress: `docs/plans/2026-12-14-master-stack.md`.

## Requirements
- macOS 26 or later (developed on macOS 27.2.1, Apple Silicon), Xcode with Swift 6.2+.
- Karabiner-Elements mapping Caps Lock to Meh (Ctrl+Option+Shift); Caps Lock+Cmd then gives
  Hyper. iWM's bindings use Meh and Hyper.

## Signing identity (once per Mac)
macOS ties the Accessibility grant to the app's signing identity, so iWM is signed with a stable
self-signed identity called "iWM Dev":

```sh
scripts/make-dev-cert.sh    # creates "iWM Dev" in the login keychain; asks for your password
```

## Build
```sh
swift build                 # debug build
scripts/make-app.sh         # release build → build/iWM.app, signed with "iWM Dev"
```

## Run
```sh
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

`run.sh` launches through LaunchServices (`open -W`), so macOS checks iWM's own grant, and keeps
the display awake while iWM runs. On first launch, allow iWM in System Settings ▸ Privacy &
Security ▸ Accessibility. The grant survives rebuilds. Quit from the menu-bar icon.

## Config
iWM reads `~/.config/iwm/config` (TOML) at launch and on "Reload config" in the menu. Copy
`docs/config.example.toml` there and edit it: it lists every key with its default, the chord and action
names, and the value ranges. `--config <path>` reads another file.

## Test
```sh
swift test
```
