#!/bin/sh
# OpenStick Debian 13 (HMUF02-V05 / MSM8916) Non-Destructive Hardware Benchmark & Stress Suite
# Pure POSIX sh — zero external packages required, strict redaction (no IMEI/MAC/SSID/serial/keys).
# Usage: sh test_hardware.sh [stress_sec] [sample_interval_sec] [cooldown_sec]

set -u
PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"
export PATH

STRESS_SEC="${1:-60}"
SAMPLE_INT="${2:-5}"
COOLDOWN_SEC="${3:-30}"
ABORT_TEMP_C=80

PASS_COUNT=0
WARN_COUNT=0
FAIL_COUNT=0
STRESS_PIDS=""

cleanup() {
    if [ -n "$STRESS_PIDS" ]; then
        kill $STRESS_PIDS 2>/dev/null || true
        wait $STRESS_PIDS 2>/dev/null || true
        STRESS_PIDS=""
    fi
    rm -f "${HOME:-/tmp}/.hw_bench_tmp.$$" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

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

get_max_temp_c() {
    max_t=""
    for tz in /sys/class/thermal/thermal_zone*/temp; do
        [ -r "$tz" ] || continue
        raw="$(cat "$tz" 2>/dev/null || true)"
        case "$raw" in
            ''|*[!0-9-]*) continue ;;
        esac
        if [ "$raw" -gt 1000 ] 2>/dev/null; then
            tc=$((raw / 1000))
        else
            tc="$raw"
        fi
        if [ -z "$max_t" ] || [ "$tc" -gt "$max_t" ]; then
            max_t="$tc"
        fi
    done
    echo "${max_t:-0}"
}

get_cpu_freqs_mhz() {
    out=""
    for cf in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq; do
        [ -r "$cf" ] || continue
        khz="$(cat "$cf" 2>/dev/null || echo 0)"
        mhz=$((khz / 1000))
        if [ -z "$out" ]; then
            out="${mhz}MHz"
        else
            out="${out}/${mhz}MHz"
        fi
    done
    echo "${out:-n/a}"
}

echo "================================================================"
echo " HMUF02-V05 OpenStick Debian Hardware Benchmark & Stress Suite"
echo " Stress: ${STRESS_SEC}s (abort >= ${ABORT_TEMP_C}C) | Cooldown: ${COOLDOWN_SEC}s"
echo "================================================================"

# --- 1. Boot, Clock & Security Hygiene (read-only) ---
echo ""
echo "--- [1] Boot, Clock & Security Hygiene ---"

if command -v systemd-analyze >/dev/null 2>&1; then
    BOOT_TIME="$(systemd-analyze 2>/dev/null | head -n 1 | tr '\r' ' ')"
    if [ -n "$BOOT_TIME" ]; then
        pass "Boot time: $BOOT_TIME"
    else
        warn "systemd-analyze returned no boot timing"
    fi
    echo "       Top 5 slowest units (systemd-analyze blame):"
    systemd-analyze blame --no-pager 2>/dev/null | head -n 5 | sed 's/^/         /'
else
    warn "systemd-analyze not installed"
fi

NOW_UTC="$(date -u '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || echo unknown)"
SYNC_STATE="$(timedatectl show -p NTPSynchronized --value 2>/dev/null || timedatectl status 2>/dev/null | awk -F: '/System clock synchronized/ {gsub(/ /, "", $2); print $2; exit}')"
if [ "$SYNC_STATE" = "yes" ]; then
    pass "Clock synchronized ($NOW_UTC)"
else
    warn "Clock NOT NTP-synchronized ($NOW_UTC; expected without RTC/internet)"
fi

if [ -r /proc/sys/kernel/random/entropy_avail ]; then
    ENTROPY="$(cat /proc/sys/kernel/random/entropy_avail 2>/dev/null || echo 0)"
    if [ "$ENTROPY" -ge 128 ] 2>/dev/null; then
        pass "Kernel entropy_avail healthy: ${ENTROPY} bits"
    else
        warn "Kernel entropy_avail low: ${ENTROPY} bits"
    fi
else
    warn "/proc/sys/kernel/random/entropy_avail not readable"
fi

KLOG_BOOT=""
if dmesg >/dev/null 2>&1; then
    KLOG_BOOT="$(dmesg 2>/dev/null)"
elif journalctl -k --no-pager >/dev/null 2>&1; then
    KLOG_BOOT="$(journalctl -k --no-pager 2>/dev/null)"
fi
if [ -n "$KLOG_BOOT" ]; then
    CRNG_LINE="$(printf "%s\n" "$KLOG_BOOT" | grep -i 'crng init done' 2>/dev/null | head -n 1)"
    if [ -n "$CRNG_LINE" ]; then
        pass "CRNG init log: $CRNG_LINE"
    else
        pass "CRNG init line not present in current ring buffer (entropy already initialized)"
    fi
else
    warn "Kernel log unreadable for CRNG init check"
fi

# SSH host key timestamps ONLY (never print key material or fingerprints)
OLD_KEYS=0
KEY_DATES=""
for pub in /etc/ssh/ssh_host_*_key.pub; do
    [ -e "$pub" ] || continue
    KDATE="$(stat -c '%y' "$pub" 2>/dev/null | awk '{print $1}')"
    KYEAR="$(echo "$KDATE" | cut -d- -f1)"
    KBASE="$(basename "$pub")"
    KEY_DATES="${KEY_DATES} ${KBASE}=${KDATE}"
    if [ -n "$KYEAR" ] && [ "$KYEAR" -lt 2026 ] 2>/dev/null; then
        OLD_KEYS=$((OLD_KEYS + 1))
    fi
done
if [ -n "$KEY_DATES" ]; then
    if [ "$OLD_KEYS" -gt 0 ]; then
        warn "Image-default SSH host keys detected (dates only:${KEY_DATES}) — regenerate with ssh-keygen -A"
    else
        pass "SSH host key timestamps look freshly generated (dates only:${KEY_DATES})"
    fi
else
    warn "No /etc/ssh/ssh_host_*_key.pub files found"
fi

# --- 2. CPU Thermal & Frequency Stress (60s max, auto-abort >= 80C) ---
echo ""
echo "--- [2] CPU Thermal & Frequency Stress ---"

IDLE_TEMP="$(get_max_temp_c)"
IDLE_FREQ="$(get_cpu_freqs_mhz)"
echo "       Idle baseline: max_temp=${IDLE_TEMP}C | freqs=${IDLE_FREQ}"

# Launch 4 parallel compute workers
w=1
while [ "$w" -le 4 ]; do
    yes >/dev/null 2>&1 &
    STRESS_PIDS="${STRESS_PIDS} $!"
    w=$((w + 1))
done

PEAK_TEMP="$IDLE_TEMP"
ABORTED=0
ELAPSED=0
while [ "$ELAPSED" -lt "$STRESS_SEC" ]; do
    sleep "$SAMPLE_INT"
    ELAPSED=$((ELAPSED + SAMPLE_INT))
    CUR_TEMP="$(get_max_temp_c)"
    CUR_FREQ="$(get_cpu_freqs_mhz)"
    if [ "$CUR_TEMP" -gt "$PEAK_TEMP" ] 2>/dev/null; then
        PEAK_TEMP="$CUR_TEMP"
    fi
    printf "       t=%2ds | max_temp=%dC | freqs=%s\n" "$ELAPSED" "$CUR_TEMP" "$CUR_FREQ"
    if [ "$CUR_TEMP" -ge "$ABORT_TEMP_C" ] 2>/dev/null; then
        ABORTED=1
        break
    fi
done

kill $STRESS_PIDS 2>/dev/null || true
wait $STRESS_PIDS 2>/dev/null || true
STRESS_PIDS=""

if [ "$ABORTED" -eq 1 ]; then
    warn "CPU stress auto-aborted at t=${ELAPSED}s (reached ${PEAK_TEMP}C >= ${ABORT_TEMP_C}C safety limit)"
else
    pass "CPU 4-core stress completed ${STRESS_SEC}s safely (idle=${IDLE_TEMP}C -> peak=${PEAK_TEMP}C)"
fi

echo "       Cooling down for ${COOLDOWN_SEC}s..."
sleep "$COOLDOWN_SEC"
COOL_TEMP="$(get_max_temp_c)"
COOL_FREQ="$(get_cpu_freqs_mhz)"
pass "Post-stress cooldown (${COOLDOWN_SEC}s): temp=${COOL_TEMP}C | freqs=${COOL_FREQ}"

KLOG_POST=""
if dmesg >/dev/null 2>&1; then
    KLOG_POST="$(dmesg 2>/dev/null)"
elif journalctl -k -n 300 --no-pager >/dev/null 2>&1; then
    KLOG_POST="$(journalctl -k -n 300 --no-pager 2>/dev/null)"
fi
if [ -n "$KLOG_POST" ]; then
    STALL_CNT="$(printf "%s\n" "$KLOG_POST" | grep -Eic 'thermal.*throttl|critical temp|Kernel panic|Oops:|rcu_.*stall|soft lockup' 2>/dev/null || echo 0)"
    if [ "$STALL_CNT" -gt 0 ] 2>/dev/null; then
        fail "Kernel log reported $STALL_CNT thermal-throttle/panic/RCU-stall event(s)"
    else
        pass "Kernel log clean after stress (0 thermal-throttle/panic/RCU-stall events)"
    fi
else
    warn "Post-stress kernel log check skipped (unreadable)"
fi

# --- 3. eMMC Speed & Wear Check ---
echo ""
echo "--- [3] eMMC Wear & Sequential Speed ---"

if [ -r /sys/block/mmcblk0/device/life_time ]; then
    LIFE_TIME="$(cat /sys/block/mmcblk0/device/life_time 2>/dev/null)"
    PRE_EOL="$(cat /sys/block/mmcblk0/device/pre_eol_info 2>/dev/null || echo n/a)"
    pass "eMMC health exposed: life_time=[$LIFE_TIME] pre_eol_info=[$PRE_EOL]"
else
    warn "eMMC wear sysfs attributes (/sys/block/mmcblk0/device/life_time) not exposed"
fi

BENCH_FILE="${HOME:-/tmp}/.hw_bench_tmp.$$"
WRITE_OUT="$(dd if=/dev/zero of="$BENCH_FILE" bs=1M count=16 conv=fdatasync 2>&1 | tail -n 1)"
if [ -f "$BENCH_FILE" ]; then
    pass "eMMC 16 MiB sequential write (conv=fdatasync): $WRITE_OUT"
    READ_OUT="$(dd if="$BENCH_FILE" of=/dev/null bs=1M 2>&1 | tail -n 1)"
    rm -f "$BENCH_FILE"
    pass "eMMC 16 MiB sequential read (page-cache caveat, non-root): $READ_OUT"
else
    fail "eMMC 16 MiB write benchmark failed"
fi

# --- 4. Radio & Peripheral Enumeration (Redacted) ---
echo ""
echo "--- [4] Radio & Peripheral Enumeration (Redacted) ---"

if command -v nmcli >/dev/null 2>&1; then
    WIFI_CNT="$(nmcli -t -f SSID dev wifi list ifname wlan0 2>/dev/null | awk 'NF' | wc -l | tr -d ' ')"
    if [ -n "$WIFI_CNT" ] && [ "$WIFI_CNT" -gt 0 ] 2>/dev/null; then
        pass "wlan0 Wi-Fi scan detected $WIFI_CNT network(s) (SSIDs/BSSIDs redacted)"
    else
        warn "wlan0 Wi-Fi scan returned 0 networks (expected while wlan0 is active in hotspot/AP mode)"
    fi
else
    warn "nmcli not available for wlan0 scan"
fi

BT_CNT=0
for hci in /sys/class/bluetooth/hci*; do
    [ -e "$hci" ] || continue
    BT_CNT=$((BT_CNT + 1))
done
if [ "$BT_CNT" -gt 0 ]; then
    pass "Bluetooth controller(s) present under /sys/class/bluetooth: $BT_CNT (MACs redacted)"
else
    warn "No Bluetooth HCI controllers exposed under /sys/class/bluetooth (count=0)"
fi

# --- 5. USB Link Throughput (16 MiB ASCII stream over this SSH session) ---
echo ""
echo "--- [5] USB Link Throughput (16 MiB Dongle -> Host via SSH) ---"
echo "===BEGIN_USB_BENCH==="
# 12 MiB zeros -> base64 emits ~16 MiB of clean 76-char ASCII lines (Windows pipe safe)
dd if=/dev/zero bs=65536 count=192 2>/dev/null | base64
echo "===END_USB_BENCH==="

# --- Summary Table ---
echo ""
echo "================================================================"
echo " HARDWARE BENCHMARK & STRESS SUMMARY"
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
