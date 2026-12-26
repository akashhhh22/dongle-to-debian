#!/bin/sh
# OpenStick Debian 13 (HMUF02-V05 / MSM8916) Automated Health-Check Suite
# Pure POSIX sh — zero external packages required, zero secrets/IMEIs/MACs printed.
# Usage: sh verify_dongle.sh [runs] [interval_sec]

set -u
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"
export PATH

RUNS="${1:-3}"
INTERVAL="${2:-5}"

PASS_COUNT=0
WARN_COUNT=0
FAIL_COUNT=0

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf "[PASS] %s\n" "$1"
}

warn() {
    WARN_COUNT=$((WARN_COUNT + 1))
    printf "[WARN] %s\n" "$1"
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf "[FAIL] %s\n" "$1"
}

echo "================================================================"
echo " HMUF02-V05 OpenStick Debian Health Check"
echo " Stability runs: $RUNS | Interval: ${INTERVAL}s"
echo "================================================================"

# --- 1. OS & Kernel (static) ---
echo ""
echo "--- [1] OS & Kernel ---"

ARCH="$(uname -m 2>/dev/null || echo unknown)"
if [ "$ARCH" = "aarch64" ]; then
    pass "Architecture is aarch64"
else
    fail "Expected architecture aarch64, got: $ARCH"
fi

KREL="$(uname -r 2>/dev/null || echo unknown)"
case "$KREL" in
    *6.6.0-msm8916*)
        pass "Kernel release matches 6.6.0-msm8916 ($KREL)"
        ;;
    *)
        fail "Unexpected kernel release: $KREL"
        ;;
esac

if [ -r /etc/os-release ]; then
    OS_PRETTY="$(grep '^PRETTY_NAME=' /etc/os-release 2>/dev/null | head -n 1 | cut -d= -f2- | tr -d '"')"
    if grep -q 'VERSION_ID="13"' /etc/os-release 2>/dev/null && grep -qi 'trixie' /etc/os-release 2>/dev/null; then
        pass "OS release confirmed: $OS_PRETTY"
    else
        fail "Expected Debian 13 (trixie), got: ${OS_PRETTY:-unknown}"
    fi
else
    fail "/etc/os-release not readable"
fi

# --- 2. Core Tools (static) ---
echo ""
echo "--- [2] Core Tools ---"
MISSING_TOOLS=""
for tool in ip systemctl nmcli mmcli sha256sum df free ping; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        MISSING_TOOLS="${MISSING_TOOLS} ${tool}"
    fi
done
if [ -z "$MISSING_TOOLS" ]; then
    pass "All core tools present (ip, systemctl, nmcli, mmcli, sha256sum, df, free, ping)"
else
    fail "Missing core tools:${MISSING_TOOLS}"
fi

# --- Dynamic Stability Loop ---
i=1
while [ "$i" -le "$RUNS" ]; do
    echo ""
    echo "================================================================"
    echo " Run $i of $RUNS ($(date -u '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || echo 'no-date'))"
    echo "================================================================"

    # --- 3. Loopback & Process Health ---
    if ping -c 1 -W 2 127.0.0.1 >/dev/null 2>&1; then
        pass "Loopback 127.0.0.1 reachable"
    else
        fail "Loopback 127.0.0.1 ping failed"
    fi

    if [ -r /proc/loadavg ]; then
        LOADAVG="$(awk '{print $1, $2, $3}' /proc/loadavg 2>/dev/null)"
        UP_STR="$(uptime -p 2>/dev/null || uptime 2>/dev/null | sed 's/^ *//')"
        pass "Process health OK (load: ${LOADAVG:-n/a}; ${UP_STR:-n/a})"
    else
        warn "Could not read /proc/loadavg"
    fi

    # --- 4. Systemd Services ---
    FAILED_UNITS="$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | tr '\n' ' ' | sed 's/ *$//')"
    if [ -z "$FAILED_UNITS" ]; then
        pass "Systemd reports 0 failed units"
    else
        fail "Systemd failed units: $FAILED_UNITS"
    fi

    # --- 5. Memory, Swap & Disk ---
    MEM_LINE="$(free -m 2>/dev/null | awk '/^Mem:/ {print $2, $3, $7}')"
    if [ -n "$MEM_LINE" ]; then
        MEM_TOT="$(echo "$MEM_LINE" | awk '{print $1}')"
        MEM_USED="$(echo "$MEM_LINE" | awk '{print $2}')"
        MEM_AVAIL="$(echo "$MEM_LINE" | awk '{print $3}')"
        if [ "$MEM_AVAIL" -lt 16 ] 2>/dev/null; then
            fail "Available RAM critically low: ${MEM_AVAIL}MiB / ${MEM_TOT}MiB (used: ${MEM_USED}MiB)"
        elif [ "$MEM_AVAIL" -lt 64 ] 2>/dev/null; then
            warn "Available RAM low: ${MEM_AVAIL}MiB / ${MEM_TOT}MiB (used: ${MEM_USED}MiB)"
        else
            pass "Memory healthy: ${MEM_AVAIL}MiB available / ${MEM_TOT}MiB total (${MEM_USED}MiB used)"
        fi
    else
        fail "Could not parse free -m output"
    fi

    if command -v swapon >/dev/null 2>&1; then
        SWAP_INFO="$(swapon --show --noheadings 2>/dev/null | tr '\n' ';' | sed 's/;$//')"
        if [ -n "$SWAP_INFO" ]; then
            pass "Swap active: $SWAP_INFO"
        else
            pass "Swap status: none configured (0B)"
        fi
    elif [ -r /proc/swaps ]; then
        SWAP_LINES="$(awk 'NR>1 {print $1}' /proc/swaps 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')"
        if [ -n "$SWAP_LINES" ]; then
            pass "Swap active: $SWAP_LINES"
        else
            pass "Swap status: none configured (0B)"
        fi
    else
        warn "swapon and /proc/swaps not available"
    fi

    DISK_LINE="$(df -Pm / 2>/dev/null | awk 'NR==2 {print $2, $4, $5}')"
    if [ -n "$DISK_LINE" ]; then
        DISK_TOT="$(echo "$DISK_LINE" | awk '{print $1}')"
        DISK_AVAIL="$(echo "$DISK_LINE" | awk '{print $2}')"
        DISK_PCT="$(echo "$DISK_LINE" | awk '{print $3}' | tr -d '%')"
        if [ "$DISK_PCT" -ge 95 ] 2>/dev/null || [ "$DISK_AVAIL" -lt 100 ] 2>/dev/null; then
            fail "Root disk critically full: ${DISK_PCT}% used (${DISK_AVAIL}MiB free / ${DISK_TOT}MiB)"
        elif [ "$DISK_PCT" -ge 85 ] 2>/dev/null; then
            warn "Root disk usage high: ${DISK_PCT}% used (${DISK_AVAIL}MiB free / ${DISK_TOT}MiB)"
        else
            pass "Root disk healthy: ${DISK_PCT}% used (${DISK_AVAIL}MiB free / ${DISK_TOT}MiB)"
        fi
    else
        fail "Could not read df -Pm /"
    fi

    # --- 6. CPU & Thermals ---
    if [ -r /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor ]; then
        GOV="$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)"
        pass "CPU0 scaling governor: ${GOV:-unknown}"
    else
        warn "CPU0 scaling_governor not readable"
    fi

    MAX_TEMP_C=""
    for tz in /sys/class/thermal/thermal_zone*/temp; do
        [ -r "$tz" ] || continue
        RAW_T="$(cat "$tz" 2>/dev/null || true)"
        case "$RAW_T" in
            ''|*[!0-9-]*) continue ;;
        esac
        if [ "$RAW_T" -gt 1000 ] 2>/dev/null; then
            T_C=$((RAW_T / 1000))
        else
            T_C="$RAW_T"
        fi
        if [ -z "$MAX_TEMP_C" ] || [ "$T_C" -gt "$MAX_TEMP_C" ]; then
            MAX_TEMP_C="$T_C"
        fi
    done

    if [ -n "$MAX_TEMP_C" ]; then
        if [ "$MAX_TEMP_C" -ge 90 ]; then
            fail "Max SoC thermal zone critical: ${MAX_TEMP_C}C (>= 90C)"
        elif [ "$MAX_TEMP_C" -gt 75 ]; then
            warn "Max SoC thermal zone elevated: ${MAX_TEMP_C}C (> 75C)"
        else
            pass "Thermals healthy (max thermal zone: ${MAX_TEMP_C}C)"
        fi
    else
        warn "No readable thermal zones under /sys/class/thermal/"
    fi

    # --- 7. Storage Read/Write Integrity & Kernel Log Scan ---
    TMP_FILE="/tmp/dongle_rw_test.$$.$i"
    if dd if=/dev/urandom of="$TMP_FILE" bs=1024 count=256 >/dev/null 2>&1; then
        HASH1="$(sha256sum "$TMP_FILE" 2>/dev/null | awk '{print $1}')"
        sync 2>/dev/null || true
        HASH2="$(sha256sum "$TMP_FILE" 2>/dev/null | awk '{print $1}')"
        rm -f "$TMP_FILE"
        if [ -n "$HASH1" ] && [ "$HASH1" = "$HASH2" ]; then
            pass "Storage R/W integrity OK (256KiB temp file SHA-256 readback matched)"
        else
            fail "Storage R/W SHA-256 readback mismatch"
        fi
    else
        rm -f "$TMP_FILE" 2>/dev/null || true
        fail "Storage R/W test failed writing to /tmp"
    fi

    KLOG=""
    if dmesg >/dev/null 2>&1; then
        KLOG="$(dmesg 2>/dev/null)"
    elif journalctl -k -n 200 --no-pager >/dev/null 2>&1; then
        KLOG="$(journalctl -k -n 200 --no-pager 2>/dev/null)"
    fi

    if [ -n "$KLOG" ]; then
        KERR_CNT="$(printf "%s\n" "$KLOG" | grep -Eic 'mmcblk.*error|EXT4-fs error|I/O error|Kernel panic|Oops:' 2>/dev/null || echo 0)"
        if [ "$KERR_CNT" -gt 0 ] 2>/dev/null; then
            fail "Kernel log contains $KERR_CNT eMMC/ext4/IO/panic error line(s)"
        else
            pass "Kernel log clean (0 eMMC/ext4/IO/panic errors)"
        fi
    else
        warn "Kernel log scan skipped (dmesg/journalctl -k restricted for non-root user)"
    fi

    # --- 8. Interfaces & Modem Sanity (Redacted) ---
    MISSING_IF=""
    for ifn in usb1 wlan0; do
        if ! ip link show "$ifn" >/dev/null 2>&1; then
            MISSING_IF="${MISSING_IF} ${ifn}"
        fi
    done
    if ! ip link show wwan0 >/dev/null 2>&1 && ! nmcli -t -f DEVICE dev status 2>/dev/null | grep -q '^wwan0qmi0$'; then
        MISSING_IF="${MISSING_IF} wwan0/wwan0qmi0"
    fi
    if [ -z "$MISSING_IF" ]; then
        pass "Required network interfaces exist (usb1, wlan0, wwan0/wwan0qmi0; MACs redacted)"
    else
        fail "Missing required network interface(s):${MISSING_IF}"
    fi

    if systemctl is-active --quiet ModemManager 2>/dev/null; then
        pass "ModemManager service is active"
    else
        fail "ModemManager service is NOT active"
    fi

    MODEM_PATH="$(mmcli -L 2>/dev/null | awk '/\/org\/freedesktop\/ModemManager1\/Modem\// {print $1; exit}')"
    if [ -n "$MODEM_PATH" ]; then
        pass "ModemManager detected modem ($MODEM_PATH)"
        # Boolean-only IMEI/equipment ID length check — NEVER print the value
        EQ_LEN="$(mmcli -m "$MODEM_PATH" 2>/dev/null | awk -F: '/equipment id/ {gsub(/[^A-Za-z0-9]/, "", $2); print length($2); exit}')"
        if [ -n "$EQ_LEN" ] && [ "$EQ_LEN" -ge 14 ] 2>/dev/null; then
            pass "Modem equipment ID/IMEI length valid (value redacted)"
        else
            fail "Modem equipment ID/IMEI missing or invalid length (value redacted)"
        fi
    else
        fail "ModemManager did not detect any modem"
    fi

    if [ "$i" -lt "$RUNS" ]; then
        sleep "$INTERVAL"
    fi
    i=$((i + 1))
done

# --- Summary Table ---
echo ""
echo "================================================================"
echo " HEALTH CHECK SUMMARY"
echo "================================================================"
printf " | %-10s | %-6s |\n" "STATUS" "COUNT"
echo " |------------|--------|"
printf " | %-10s | %-6d |\n" "PASS" "$PASS_COUNT"
printf " | %-10s | %-6d |\n" "WARN" "$WARN_COUNT"
printf " | %-10s | %-6d |\n" "FAIL" "$FAIL_COUNT"
echo "================================================================"

if [ "$FAIL_COUNT" -eq 0 ]; then
    echo "OVERALL RESULT: PASS"
    exit 0
else
    echo "OVERALL RESULT: FAIL ($FAIL_COUNT failure(s))"
    exit 1
fi
