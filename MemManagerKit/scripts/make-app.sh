#!/bin/bash
# Assembles MemManager.app with the embedded privileged helper + daemon plist,
# signed with the Apple Development identity so the helper's client-signature pin
# (team OU B9ZTZA299S) is satisfied. This is what makes in-app "Free Up Memory" work.
#
# SMAppService daemons require the app to live where non-admins can't modify it,
# so after building, copy to /Applications and launch from there.
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${SIGN_IDENTITY:-Apple Development: Diego Eke (7FQ9T77266)}"
APP="build/MemManager.app"
BUNDLE_ID="com.netpro.memmanager"
HELPER_LABEL="com.netpro.memmanager.helper"

echo "==> building (release)"
swift build -c release --product MemManagerApp
swift build -c release --product MemManagerHelper

echo "==> assembling ${APP}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Library/LaunchDaemons"
cp .build/release/MemManagerApp    "$APP/Contents/MacOS/MemManager"
cp .build/release/MemManagerHelper "$APP/Contents/MacOS/MemManagerHelper"

# App icon (regenerate with scripts/make-icon.sh)
if [ ! -f Resources/AppIcon.icns ]; then ./scripts/make-icon.sh; fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleName</key><string>MemManager</string>
    <key>CFBundleExecutable</key><string>MemManager</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

cat > "$APP/Contents/Library/LaunchDaemons/${HELPER_LABEL}.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>${HELPER_LABEL}</string>
    <key>BundleProgram</key><string>Contents/MacOS/MemManagerHelper</string>
    <key>MachServices</key>
    <dict><key>${HELPER_LABEL}</key><true/></dict>
    <key>AssociatedBundleIdentifiers</key>
    <array><string>${BUNDLE_ID}</string></array>
</dict>
</plist>
PLIST

echo "==> signing (helper, then app)"
codesign --force --options runtime --timestamp=none \
    --identifier "${HELPER_LABEL}" -s "$IDENTITY" \
    "$APP/Contents/MacOS/MemManagerHelper"
codesign --force --options runtime --timestamp=none \
    --identifier "${BUNDLE_ID}" -s "$IDENTITY" "$APP"

echo "==> verify"
codesign --verify --strict "$APP" && echo "signature OK"

echo ""
echo "Done: ${APP}"
echo "Install to /Applications (needed for the helper) and launch:"
echo "  cp -R ${APP} /Applications/ && open /Applications/MemManager.app"
