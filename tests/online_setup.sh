#!/bin/sh
# OpenStick Debian 13 (HMUF02-V05 / MSM8916) Interactive Online, NTP & zram Setup
# Pure POSIX sh — no stored passwords, no SSH keys, zero logging of SSIDs/passphrases/IMEIs.
# Usage: sh online_setup.sh ["YYYY-MM-DD HH:MM:SS"]

set -u
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"
export PATH

HOST_UTC="${1:-}"
REPORT="/tmp/online_report.txt"
: > "$REPORT"

log_r() {
    printf "%s\n" "$1" | tee -a "$REPORT"
}

echo "================================================================"
echo " HMUF02-V05 Online, NTP & zram Setup (Interactive)"
echo "================================================================"
echo ""

# 1. Push host UTC time so TLS & apt work immediately
if [ -n "$HOST_UTC" ]; then
    echo "Setting dongle UTC clock to $HOST_UTC..."
    if sudo date -u -s "$HOST_UTC" >/dev/null 2>&1; then
        log_r "[PASS] Initial UTC clock set from host ($(date -u '+%Y-%m-%d %H:%M:%S UTC'))"
    else
        log_r "[WARN] Failed to set initial UTC clock via sudo date"
    fi
fi

# 2. Interactive uplink choice (NEVER log SSID/passphrase/IP/IMEI)
echo ""
printf "Choose uplink method: [1] Wi-Fi (wlan0)  [2] LTE SIM (mmcli)  [3] Skip (already online) [1]: "
read -r MODE
MODE="${MODE:-1}"

if [ "$MODE" = "1" ]; then
    echo "Taking down default hotspot on wlan0 (if active)..."
    sudo nmcli con down hotspot >/dev/null 2>&1 || true
    sudo nmcli dev wifi rescan ifname wlan0 >/dev/null 2>&1 || true
    sleep 2
    printf "Enter your Wi-Fi SSID (not logged): "
    read -r WIFI_SSID
    if [ -n "$WIFI_SSID" ]; then
        if sudo nmcli --ask dev wifi connect "$WIFI_SSID" ifname wlan0; then
            log_r "[PASS] Connected wlan0 to Wi-Fi network (SSID/passphrase redacted)"
        else
            log_r "[FAIL] nmcli Wi-Fi connection failed (SSID/passphrase redacted)"
        fi
    else
        log_r "[WARN] Empty SSID entered; skipped Wi-Fi connect"
    fi
    unset WIFI_SSID
elif [ "$MODE" = "2" ]; then
    MODEM_PATH="$(mmcli -L 2>/dev/null | awk '/\/org\/freedesktop\/ModemManager1\/Modem\// {print $1; exit}')"
    if [ -n "$MODEM_PATH" ]; then
        SIM_STATE="$(mmcli -m "$MODEM_PATH" 2>/dev/null | awk -F: '/state:/ {gsub(/ /, "", $2); print $2; exit}')"
        log_r "[PASS] LTE modem checked via mmcli (state=${SIM_STATE:-unknown}; IMEI/IMSI/ICCID redacted)"
    else
        log_r "[FAIL] No LTE modem detected via mmcli"
    fi
else
    log_r "[PASS] Skipped uplink setup (using existing connection)"
fi

# 3. Verify internet reachability (redacted)
echo ""
echo "Checking internet reachability (ICMP + HTTPS)..."
if ping -c 2 -W 3 1.1.1.1 >/dev/null 2>&1; then
    log_r "[PASS] Internet ICMP reachability OK (1.1.1.1)"
else
    log_r "[WARN] Internet ICMP ping failed"
fi

if command -v curl >/dev/null 2>&1; then
    if curl -fsSIL --max-time 8 https://deb.debian.org >/dev/null 2>&1; then
        log_r "[PASS] HTTPS TLS reachability OK (deb.debian.org)"
    else
        log_r "[WARN] HTTPS TLS check to deb.debian.org failed"
    fi
elif command -v wget >/dev/null 2>&1; then
    if wget -q --spider --timeout=8 https://deb.debian.org 2>/dev/null; then
        log_r "[PASS] HTTPS TLS reachability OK (deb.debian.org)"
    else
        log_r "[WARN] HTTPS TLS check to deb.debian.org failed"
    fi
fi

# 4. Enable NTP and check sync
echo ""
echo "Enabling NTP via timedatectl..."
sudo timedatectl set-ntp true >/dev/null 2>&1 || true
sudo systemctl restart systemd-timesyncd >/dev/null 2>&1 || true
sleep 3
NTP_SYNC="$(timedatectl show -p NTPSynchronized --value 2>/dev/null || echo no)"
NOW_UTC="$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
if [ "$NTP_SYNC" = "yes" ]; then
    log_r "[PASS] NTP synchronized ($NOW_UTC)"
else
    log_r "[WARN] NTP enabled; sync still converging ($NOW_UTC, NTPSynchronized=$NTP_SYNC)"
fi

# 5. apt update & install zram-tools
echo ""
echo "Running sudo apt-get update && sudo apt-get install -y zram-tools..."
if sudo apt-get update && sudo apt-get install -y zram-tools; then
    log_r "[PASS] apt update & zram-tools installation succeeded"
else
    log_r "[FAIL] apt update or zram-tools installation failed"
fi

# 6. Configure zram (~50% RAM, zstd if supported else lz4)
echo ""
echo "Configuring /etc/default/zramswap (PERCENT=50, ALGO=zstd or lz4)..."
ALGO="lz4"
if sudo modprobe zram 2>/dev/null; then
    if [ -r /sys/block/zram0/comp_algorithm ] && grep -q 'zstd' /sys/block/zram0/comp_algorithm 2>/dev/null; then
        ALGO="zstd"
    fi
fi

sudo sh -c "cat > /etc/default/zramswap <<EOF
ALGO=${ALGO}
PERCENT=50
PRIORITY=100
EOF"

if sudo systemctl enable --now zramswap >/dev/null 2>&1 && sudo systemctl restart zramswap; then
    log_r "[PASS] zramswap configured (ALGO=${ALGO}, PERCENT=50) and restarted"
else
    log_r "[FAIL] zramswap restart failed"
fi

SW_OUT="$(/sbin/swapon --show --noheadings 2>/dev/null | tr '\n' ';' | sed 's/;$//')"
if [ -n "$SW_OUT" ]; then
    log_r "[PASS] Active swap (/sbin/swapon --show): $SW_OUT"
else
    log_r "[FAIL] No active swap reported by /sbin/swapon --show"
fi

FREE_MEM="$(free -h | awk '/^Mem:/ {print "Mem: total=" $2 " used=" $3 " avail=" $7}')"
FREE_SWP="$(free -h | awk '/^Swap:/ {print "Swap: total=" $2 " used=" $3 " free=" $4}')"
log_r "[PASS] free -h: ${FREE_MEM} | ${FREE_SWP}"
echo ""
echo "Setup phase complete!"
