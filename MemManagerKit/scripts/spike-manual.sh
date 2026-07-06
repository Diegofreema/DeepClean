#!/bin/bash
# Proves the XPC → root → purge spine WITHOUT the SMAppService GUI approval, by
# bootstrapping the same signed helper as a LaunchDaemon manually via launchctl.
#
# Usage:
#   sudo bash scripts/spike-manual.sh up     # install + bootstrap + run version & purge
#   sudo bash scripts/spike-manual.sh down   # bootout + remove the daemon
#
# The SMAppService path (scripts/make-spike-app.sh + System Settings approval) is
# the production mechanism; this is only a dev proof that the code works.

set -euo pipefail

APP="/Applications/MemManagerSpike.app"
HELPER="$APP/Contents/MacOS/MemManagerHelper"
DRIVER="$APP/Contents/MacOS/MemManagerSpike"
LABEL="com.netpro.memmanager.helper"
PLIST="/Library/LaunchDaemons/${LABEL}.plist"

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "error: run with sudo (needs root to install a LaunchDaemon)"; exit 1
fi

# Run the client driver back as the human user (signatures still match; root would work too).
RUN_USER="${SUDO_USER:-$(stat -f%Su /dev/console)}"

case "${1:-up}" in
up)
    [ -x "$HELPER" ] || { echo "error: $HELPER missing — run make-spike-app.sh and copy to /Applications first"; exit 1; }

    cat > "$PLIST" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>${LABEL}</string>
    <key>Program</key><string>${HELPER}</string>
    <key>MachServices</key>
    <dict><key>${LABEL}</key><true/></dict>
</dict>
</plist>
PLIST_EOF
    chown root:wheel "$PLIST"
    chmod 644 "$PLIST"

    launchctl bootout "system/${LABEL}" 2>/dev/null || true
    launchctl bootstrap system "$PLIST"
    echo "==> daemon bootstrapped as root"
    sleep 1

    echo "==> XPC health check (version):"
    sudo -u "$RUN_USER" "$DRIVER" version

    echo "==> root purge round-trip:"
    sudo -u "$RUN_USER" "$DRIVER" purge

    echo ""
    echo "confirm it ran as root:"
    launchctl print "system/${LABEL}" 2>/dev/null | grep -E "state|program|username" | head -3 || true
    echo ""
    echo "tear down with:  sudo bash scripts/spike-manual.sh down"
    ;;

down)
    launchctl bootout "system/${LABEL}" 2>/dev/null || true
    rm -f "$PLIST"
    echo "==> daemon booted out and plist removed"
    ;;

*)
    echo "usage: sudo bash scripts/spike-manual.sh [up|down]"; exit 2
    ;;
esac
