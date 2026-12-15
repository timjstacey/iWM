#!/bin/zsh
# Build build/iWM.app and sign it with the stable "iWM Dev" identity, so the Accessibility
# grant survives rebuilds. CFBundleVersion is a timestamp, so every build's bytes differ.
set -euo pipefail
cd "${0:A:h}/.."

identities=$(security find-identity -v -p codesigning)
if [[ $identities != *'"iWM Dev"'* ]]; then
    echo "error: signing identity \"iWM Dev\" not found in the keychain." >&2
    echo "Create it once with scripts/make-dev-cert.sh." >&2
    exit 1
fi

swift build -c release --product iwm
bin=$(swift build -c release --show-bin-path)

app=build/iWM.app
rm -rf $app
mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp $bin/iwm $app/Contents/MacOS/iwm

# The app icon is drawn by a script, so no binary icon lives in the repo.
iconset=$(mktemp -d)/iWM.iconset
swift scripts/make-icon.swift $iconset
iconutil -c icns $iconset -o $app/Contents/Resources/iWM.icns
rm -rf ${iconset:h}
cat > $app/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>dev.iwm.app</string>
  <key>CFBundleName</key><string>iWM</string>
  <key>CFBundleExecutable</key><string>iwm</string>
  <key>CFBundleIconFile</key><string>iWM</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M%S)</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
</dict></plist>
PLIST

codesign --force --sign "iWM Dev" --identifier dev.iwm.app $app
codesign -dr - $app 2>&1 | grep designated
codesign --verify --strict $app
echo "$PWD/$app"
