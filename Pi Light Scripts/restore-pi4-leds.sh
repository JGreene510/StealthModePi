#!/bin/bash
#
# restore-pi4-leds.sh
# Reverts changes made by disable-pi4-leds.sh to restore stock LED settings.
#

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "This script must be run as root (use sudo)." >&2
    exit 1
fi

CONFIG_FILE="/boot/firmware/config.txt"
MARKER_START="# --- disable-pi4-leds.sh managed block ---"
MARKER_END="# --- end managed block ---"

echo "==> Stopping and disabling led-off.service"
systemctl stop led-off.service 2>/dev/null || true
systemctl disable led-off.service 2>/dev/null || true

echo "==> Removing systemd files"
rm -f /etc/systemd/system/led-off.service
rm -f /usr/local/sbin/apply-led-off.sh
systemctl daemon-reload

if [[ -f "$CONFIG_FILE" ]]; then
    # Look for the latest backup file created during setup
    LATEST_BACKUP=$(ls -t "${CONFIG_FILE}.bak."* 2>/dev/null | head -n 1 || true)

    if [[ -n "$LATEST_BACKUP" && -f "$LATEST_BACKUP" ]]; then
        echo "==> Restoring $CONFIG_FILE from backup ($LATEST_BACKUP)"
        cp "$LATEST_BACKUP" "$CONFIG_FILE"
    elif grep -qF "$MARKER_START" "$CONFIG_FILE"; then
        echo "==> Removing managed block from $CONFIG_FILE (no backup found)"
        sed -i "/$(printf '%s' "$MARKER_START" | sed 's/[.[\*^$/]/\\&/g')/,/$(printf '%s' "$MARKER_END" | sed 's/[.[\*^$/]/\\&/g')/d" "$CONFIG_FILE"
    else
        echo "==> No managed block or backup found in $CONFIG_FILE"
    fi
fi

echo "==================================================="
echo "Stock settings restored successfully."
echo "Reboot required to restore hardware LED behavior:"
echo "    sudo reboot"
echo "==================================================="