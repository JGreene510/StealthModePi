#!/bin/bash
#
# disable-pi4-leds.sh (v3)
# Fixes solid green ACT LED on Pi 4 running Ubuntu Server
#

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "This script must be run as root (use sudo)." >&2
    exit 1
fi

CONFIG_FILE="/boot/firmware/config.txt"
MARKER_START="# --- disable-pi4-leds.sh managed block ---"
MARKER_END="# --- end managed block ---"

if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "Error: Could not find $CONFIG_FILE" >&2
    exit 1
fi

echo "==> Backing up $CONFIG_FILE"
cp -n "$CONFIG_FILE" "${CONFIG_FILE}.bak.$(date +%Y%m%d%H%M%S)"

# Remove old managed blocks if present
if grep -qF "$MARKER_START" "$CONFIG_FILE"; then
    echo "==> Removing existing managed block"
    sed -i "/$(printf '%s' "$MARKER_START" | sed 's/[.[\*^$/]/\\&/g')/,/$(printf '%s' "$MARKER_END" | sed 's/[.[\*^$/]/\\&/g')/d" "$CONFIG_FILE"
fi

# Append device tree overlay and GPIO configuration block
echo "==> Updating $CONFIG_FILE"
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

# Create sysfs fallback script
echo "==> Creating /usr/local/sbin/apply-led-off.sh"
cat > /usr/local/sbin/apply-led-off.sh <<'EOF'
#!/bin/bash
# Direct sysfs override for early boot sequence

for led in ACT led0 green:act green:ACT; do
    if [[ -d "/sys/class/leds/$led" ]]; then
        echo none > "/sys/class/leds/$led/trigger" 2>/dev/null || true
        echo 0 > "/sys/class/leds/$led/brightness" 2>/dev/null || true
    fi
done

if [[ -d /sys/class/leds/PWR ]]; then
    echo none > /sys/class/leds/PWR/trigger 2>/dev/null || true
    echo 0 > /sys/class/leds/PWR/brightness 2>/dev/null || true
fi

exit 0
EOF

chmod +x /usr/local/sbin/apply-led-off.sh

# Create early-boot systemd service
echo "==> Writing early-boot systemd unit"
cat > /etc/systemd/system/led-off.service <<'EOF'
[Unit]
Description=Disable Raspberry Pi LEDs
After=systemd-modules-load.service local-fs.target
DefaultDependencies=no

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/apply-led-off.sh
RemainAfterExit=true

[Install]
WantedBy=sysinit.target
EOF

echo "==> Enabling systemd service"
systemctl daemon-reload
systemctl enable led-off.service
systemctl start led-off.service || true

echo "Done! Reboot now to apply: sudo reboot"