# iWM

A small macOS window manager that gives Niri's scrolling-column workflow: each native Space on
each display holds one horizontal strip of columns, and keyboard shortcuts move focus and columns
along it. It runs with SIP on and needs only the Accessibility permission.

Status: M1 tiler working (tiling, Meh+H/L scrolling and Space-aware strips on every display). Plan and progress:
`docs/plans/niri-tiler.md`.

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
scripts/run.sh --tile-check     # guided hand run of the tiler on the laptop and the Dell (phase 10)
scripts/run.sh --display-check  # guided hand run of display unplug/replug (phase 11)
scripts/run.sh --width-check    # guided hand run of widths and column moves on the laptop (phase 12)
```

`run.sh` launches through LaunchServices (`open -W`), so macOS checks iWM's own grant, and keeps
the display awake while iWM runs. On first launch, allow iWM in System Settings ▸ Privacy &
Security ▸ Accessibility. The grant survives rebuilds. Quit from the menu-bar icon.

## Test
```sh
swift test
```
