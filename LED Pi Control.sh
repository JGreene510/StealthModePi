#!/bin/bash
#
# pi-led-control.sh - Interactive Raspberry Pi 4 LED Controller
#

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "This script must be run as root (use sudo)." >&2
    exit 1
fi

CONFIG_FILE="/boot/firmware/config.txt"
MARKER_START="# --- pi-led-control managed block ---"
MARKER_END="# --- end managed block ---"

if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "Error: Could not find $CONFIG_FILE" >&2
    exit 1
fi

# Function to remove existing managed block from config.txt
remove_managed_block() {
    if grep -qF "$MARKER_START" "$CONFIG_FILE"; then
        sed -i "/$(printf '%s' "$MARKER_START" | sed 's/[.[\*^$/]/\\&/g')/,/$(printf '%s' "$MARKER_END" | sed 's/[.[\*^$/]/\\&/g')/d" "$CONFIG_FILE"
    fi
}

echo "=========================================="
echo "      Raspberry Pi 4 LED Controller       "
echo "=========================================="
echo "1) Disable ALL lighting (Ethernet, Power, Activity)"
echo "2) Enable Power and Activity lights (Ethernet off)"
echo "3) Enable ALL lights (Restore default factory behavior)"
echo "------------------------------------------"
read -rp "Select an option [1-3]: " choice

case "$choice" in
    1)
        echo "==> Configuring config.txt for ALL LEDs OFF..."
        remove_managed_block
        cat >> "$CONFIG_FILE" <<EOF

$MARKER_START
# Turn off ACT (green) LED and drop hardware voltage on GPIO 42
dtparam=act_led_trigger=none
dtparam=act_led_activelow=off
gpio=42=ip,pd

# Turn off PWR (red) LED
dtparam=pwr_led_trigger=none
dtparam=pwr_led_activelow=on

# Turn off Ethernet LEDs
dtparam=eth_led0=4
dtparam=eth_led1=4
$MARKER_END
EOF
        
        # Immediate sysfs shutdown attempt
        for led in ACT led0 green:act green:ACT PWR; do
            if [[ -d "/sys/class/leds/$led" ]]; then
                echo none > "/sys/class/leds/$led/trigger" 2>/dev/null || true
                echo 0 > "/sys/class/leds/$led/brightness" 2>/dev/null || true
            fi
        done
        
        echo "==> Success! All lights configured to OFF."
        echo "==> Run 'sudo reboot' to apply changes fully."
        ;;
    2)
        echo "==> Configuring config.txt for Power & Activity ON (Ethernet OFF)..."
        remove_managed_block
        cat >> "$CONFIG_FILE" <<EOF

$MARKER_START
# Enable Power and Activity LEDs
dtparam=act_led_trigger=heartbeat
dtparam=pwr_led_trigger=power

# Keep Ethernet LEDs off
dtparam=eth_led0=4
dtparam=eth_led1=4
$MARKER_END
EOF
        echo "==> Success! Power and Activity lights configured to ON."
        echo "==> Run 'sudo reboot' to apply changes fully."
        ;;
    3)
        echo "==> Restoring default factory settings (ALL lights ON)..."
        remove_managed_block
        
        # Clean up any leftover systemd service if present
        if [[ -f /etc/systemd/system/led-off.service ]]; then
            systemctl stop led-off.service 2>/dev/null || true
            systemctl disable led-off.service 2>/dev/null || true
            rm -f /etc/systemd/system/led-off.service
            systemctl daemon-reload
        fi
        
        echo "==> Success! All lights restored to default factory behavior."
        echo "==> Run 'sudo reboot' to apply changes fully."
        ;;
    *)
        echo "Invalid selection. Please choose 1, 2, or 3." >&2
        exit 1
        ;;
esac