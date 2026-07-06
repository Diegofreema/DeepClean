#!/bin/bash
# Assembles MemManagerSpike.app — the Phase 0 privileged-helper spike bundle.
#
# Layout (what SMAppService.daemon expects):
#   MemManagerSpike.app/
#     Contents/Info.plist
#     Contents/MacOS/MemManagerSpike            <- spikectl (main executable)
#     Contents/MacOS/MemManagerHelper           <- root daemon
#     Contents/Library/LaunchDaemons/com.netpro.memmanager.helper.plist
#
# NOTE: SMAppService *daemons* require the app to live in a location non-admin
# users can't modify — in practice /Applications. Copy it there before `register`.

set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${SIGN_IDENTITY:-Apple Development: Diego Eke (7FQ9T77266)}"
BUNDLE_ID="com.netpro.memmanager.spike"
HELPER_LABEL="com.netpro.memmanager.helper"
APP="build/MemManagerSpike.app"

echo "==> building (release)"
swift build -c release --product spikectl
swift build -c release --product MemManagerHelper

echo "==> assembling ${APP}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Library/LaunchDaemons"

cp .build/release/spikectl        "$APP/Contents/MacOS/MemManagerSpike"
cp .build/release/MemManagerHelper "$APP/Contents/MacOS/MemManagerHelper"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleName</key><string>MemManagerSpike</string>
    <key>CFBundleExecutable</key><string>MemManagerSpike</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

# launchd daemon plist. BundleProgram is relative to the app bundle root.
# AssociatedBundleIdentifiers ties the Login Items UI entry to our app.
cat > "$APP/Contents/Library/LaunchDaemons/${HELPER_LABEL}.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>${HELPER_LABEL}</string>
    <key>BundleProgram</key><string>Contents/MacOS/MemManagerHelper</string>
    <key>MachServices</key>
    <dict>
        <key>${HELPER_LABEL}</key><true/>
    </dict>
    <key>AssociatedBundleIdentifiers</key>
    <array><string>${BUNDLE_ID}</string></array>
</dict>
</plist>
PLIST

echo "==> signing with: ${IDENTITY}"
# Sign inner executables first, then the bundle.
codesign --force --options runtime --timestamp=none \
  --identifier "${HELPER_LABEL}" \
  -s "$IDENTITY" "$APP/Contents/MacOS/MemManagerHelper"
codesign --force --options runtime --timestamp=none \
  --identifier "${BUNDLE_ID}" \
  -s "$IDENTITY" "$APP"

echo "==> verify"
codesign --verify --deep --strict "$APP" && echo "signature OK"
codesign -dr - "$APP" 2>&1 | grep designated || true

echo ""
echo "Done: ${APP}"
echo "Next steps:"
echo "  sudo cp -R ${APP} /Applications/          # daemons need a root-owned location"
echo "  /Applications/MemManagerSpike.app/Contents/MacOS/MemManagerSpike register"
echo "  /Applications/MemManagerSpike.app/Contents/MacOS/MemManagerSpike status"
echo "  /Applications/MemManagerSpike.app/Contents/MacOS/MemManagerSpike purge"
