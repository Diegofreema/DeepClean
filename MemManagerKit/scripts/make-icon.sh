#!/bin/bash
# Renders the app icon (scripts/make-icon.swift) and packs Resources/AppIcon.icns.
# make-app.sh copies that .icns into the bundle.
set -euo pipefail
cd "$(dirname "$0")/.."

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
MASTER="$TMP/AppIcon-1024.png"
ICONSET="$TMP/AppIcon.iconset"

echo "==> rendering master"
swift scripts/make-icon.swift "$MASTER"

echo "==> building iconset"
mkdir -p "$ICONSET"
for entry in 16:icon_16x16 32:icon_16x16@2x 32:icon_32x32 64:icon_32x32@2x \
             128:icon_128x128 256:icon_128x128@2x 256:icon_256x256 \
             512:icon_256x256@2x 512:icon_512x512 1024:icon_512x512@2x; do
    px="${entry%%:*}"; name="${entry#*:}"
    sips -z "$px" "$px" "$MASTER" --out "$ICONSET/$name.png" >/dev/null
done

mkdir -p Resources
iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
echo "Done: Resources/AppIcon.icns"
