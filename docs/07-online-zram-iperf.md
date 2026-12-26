# 07 — Online Setup (Wi-Fi + NTP), `zram` (`zstd`), and Network Baseline

This guide documents taking the `HMUF02-V05` Debian 13 dongle online over `wlan0`, synchronizing the clock via NTP, enabling compressed `zram` swap (`zstd`, 50% of RAM), and re-verifying full system stability—with zero stored passwords, zero SSH keys, and full redaction of Wi-Fi credentials/SSIDs/MACs/IMEIs.

---

## 1. Clock Bootstrap, Wi-Fi Uplink & NTP Sync

Because the stick has no hardware RTC battery, the clock starts stale on cold boot. Bootstrapping UTC time from the Windows host before running `apt` avoids TLS and release-file validity errors:

```sh
# 1. Set initial UTC clock from host
sudo date -u -s "YYYY-MM-DD HH:MM:SS"

# 2. Take down default hotspot and connect wlan0 interactively (never log SSID/passphrase)
sudo nmcli con down hotspot
sudo nmcli --ask dev wifi connect "<SSID>" ifname wlan0

# 3. Enable NTP via systemd-timesyncd
sudo timedatectl set-ntp true
sudo systemctl restart systemd-timesyncd
timedatectl show -p NTPSynchronized --value
```

### Verified Results
* **UTC Clock Bootstrap:** `PASS` (`2026-12-26 14:06:37 UTC`)
* **Wi-Fi Uplink (`wlan0`):** `PASS` *(SSID, BSSID, and passphrase redacted)*
* **NTP Sync (`systemd-timesyncd`):** `PASS` (`NTPSynchronized=yes`)
* **Note:** Initial ICMP ping to `1.1.1.1` returned `WARN` right after association while DHCP/routing settled; NTP and `apt-get update` over `deb.debian.org` both succeeded immediately afterward.

---

## 2. Enabling `zram-tools` (`zstd`, 50% of RAM)

With ~317 MiB of physical RAM available to Linux, enabling `zram` provides fast compressed in-RAM swap with zero eMMC wear:

```sh
sudo apt-get update && sudo apt-get install -y zram-tools

sudo sh -c 'cat > /etc/default/zramswap <<EOF
ALGO=zstd
PERCENT=50
PRIORITY=100
EOF'

sudo systemctl enable --now zramswap
sudo systemctl restart zramswap
```

### Verified `zram` & Memory Output
* **`/sys/block/zram0/comp_algorithm`:** `lz4 [zstd]` (`zstd` active)
* **`/sbin/swapon --show`:**
  ```text
  /dev/zram0 partition 158.7M 0B 100
  ```
* **`free -h`:**
  ```text
  Mem:  317Mi total | 96Mi used | 220Mi available
  Swap: 158Mi total |  0B used  | 158Mi free
  ```

---

## 3. Host `iperf3` Baseline Note
* `iperf3` was not installed on the Windows host, so the Windows↔dongle `iperf3` test was skipped cleanly without installing extra Windows tools.
* For reference, the encrypted USB RNDIS + SSH link throughput was already verified at **`5.77 MB/s`** (≈ `46.2 Mbps`) in [06 — Hardware Benchmark & Thermal Stress Report](06-hardware-stress-tests.md).

---

## 4. Post-Change 3-Run Stability Verification (`46 PASS / 0 WARN / 0 FAIL`)

Re-ran [`tests/verify_dongle.sh`](../tests/verify_dongle.sh) (`3` runs, `5s` apart) immediately after Wi-Fi, NTP, and `zram` setup:

```text
================================================================
 HEALTH CHECK SUMMARY
================================================================
 | STATUS     | COUNT  |
 |------------|--------|
 | PASS       | 46     |
 | WARN       | 0      |
 | FAIL       | 0      |
================================================================
OVERALL RESULT: PASS
```

* **Root Disk:** `19%` used (`2680 MiB` free / `3464 MiB` after `apt` cache + `zram-tools`)
* **Swap:** `/dev/zram0 partition 158.7M 0B 100` active across all 3 runs
* **Thermals:** `48–51 °C` max thermal zone
* **Modem & Interfaces:** `usb1`, `wlan0`, `wwan0/wwan0qmi0` present; `ModemManager` active with valid IMEI length *(value redacted)*
* **Security & Cleanup:** Temporary log (`tests/.last_online.log`) deleted immediately after parsing; zero SSIDs, passphrases, MACs, serials, or IMEIs recorded.
