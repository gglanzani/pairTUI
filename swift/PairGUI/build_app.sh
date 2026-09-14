#!/bin/bash
# Builds PairGUI and packages it as a proper .app bundle so macOS launches it
# as a normal GUI app instead of a bare CLI process (which is what `swift run`
# does, and why it opens attached to a Terminal window).
set -euo pipefail

cd "$(dirname "$0")"

CONFIG="release"
swift build -c "$CONFIG"

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)"
APP="PairGUI.app"

./make_icon.sh

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH/PairGUI" "$APP/Contents/MacOS/PairGUI"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>PairGUI</string>
    <key>CFBundleIdentifier</key>
    <string>dev.pairtui.PairGUI</string>
    <key>CFBundleName</key>
    <string>PairGUI</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "Built $APP"

if [[ "${1:-}" == "--open" ]]; then
    open "$APP"
fi
