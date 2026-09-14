#!/bin/bash
# Renders Resources/AppIcon.svg into Resources/AppIcon.icns.
# Requires rsvg-convert (brew install librsvg); iconutil ships with macOS.
set -euo pipefail

cd "$(dirname "$0")"

SVG="Resources/AppIcon.svg"
ICNS="Resources/AppIcon.icns"
SET="$(mktemp -d)/AppIcon.iconset"

if ! command -v rsvg-convert >/dev/null; then
    echo "rsvg-convert not found (brew install librsvg); keeping existing $ICNS" >&2
    exit 0
fi

mkdir -p "$SET"
render() { rsvg-convert -w "$1" -h "$1" "$SVG" -o "$SET/$2"; }

render 16   icon_16x16.png
render 32   icon_16x16@2x.png
render 32   icon_32x32.png
render 64   icon_32x32@2x.png
render 128  icon_128x128.png
render 256  icon_128x128@2x.png
render 256  icon_256x256.png
render 512  icon_256x256@2x.png
render 512  icon_512x512.png
render 1024 icon_512x512@2x.png

iconutil -c icns "$SET" -o "$ICNS"
rm -rf "$(dirname "$SET")"
echo "Built $ICNS"
