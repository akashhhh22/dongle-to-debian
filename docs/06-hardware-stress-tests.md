# 06 — Hardware Benchmark & Thermal Stress Report (`HMUF02-V05`)

A repeatable, non-destructive hardware benchmark and 60-second thermal stress suite lives in [`tests/`](../tests/):
* [`tests/test_hardware.sh`](../tests/test_hardware.sh) — pure POSIX `sh` (LF endings, zero extra packages, strict redaction).
* [`tests/run_hardware.ps1`](../tests/run_hardware.ps1) — Windows PowerShell interactive SSH runner (single password prompt, no SSH keys, no stored passwords).

## How to Run
```powershell
.\tests\run_hardware.ps1 -StressSec 60 -SampleInt 5 -CooldownSec 30
```

---

## Verified Benchmark Results (`HMUF02-V05` — Debian 13 `trixie`, Linux `6.6.0-msm8916`)

### 1. Boot Time, Clock & Security Hygiene
* **Cold Boot Time (`systemd-analyze`):** **`9.589s`** total (`1.278s` kernel + `8.310s` userspace)
* **Top 5 Slowest Units (`systemd-analyze blame`):**
  1. `3.618s` `dev-mmcblk0p14.device`
  2. `2.377s` `dev-mmcblk0p3.device`
  3. `2.146s` `dev-mmcblk0p6.device`
  4. `2.043s` `user@0.service`
  5. `1.741s` `user@1000.service`
* **Clock / RTC:** `WARN` — not NTP-synchronized (`2026-11-02 UTC`), expected on a stick with no hardware RTC battery before connecting to Wi-Fi/LTE.
  * **Avoiding stale-date `apt` TLS/release errors:** Before running `apt update` offline/pre-NTP, set the clock manually once with `sudo date -u -s "YYYY-MM-DD HH:MM:SS"`; once Wi-Fi or LTE internet is configured, `systemd-timesyncd` (NTP) will keep the clock synced automatically (`timedatectl set-ntp true`).
* **Entropy & CRNG:** `256 bits` available (`/proc/sys/kernel/random/entropy_avail`); CRNG initialized at `5.789s` (`[    5.789506] random: crng init done`).
* **SSH Host Keys (regenerated, dates only — keys/fingerprints redacted):**
  * Initial image-default keys were dated `2026-08-31`.
  * Regenerated cleanly via `sudo rm -f /etc/ssh/ssh_host_* && sudo dpkg-reconfigure openssh-server && sudo systemctl restart ssh`, followed by `ssh-keygen -R 192.168.5.1` on the Windows host.
  * Verified new host key timestamps: `ssh_host_{ecdsa,ed25519,rsa}_key.pub` all freshly generated (`2026-11-02`, matching the dongle's current pre-NTP clock).

---

### 2. CPU Thermal & Frequency Stress (60s 4-Core Load + 30s Cooldown)
Safety auto-abort threshold: `>= 80 °C`.

| Elapsed | Max SoC Temp | CPU0–3 Current Frequencies | Notes |
| :--- | :--- | :--- | :--- |
| Idle | **53 °C** | `800 / 800 / 998 / 998 MHz` | Baseline |
| `5s` | 63 °C | `998 / 998 / 998 / 998 MHz` | Full 4-core load |
| `10s` | 66 °C | `998 / 998 / 998 / 998 MHz` | |
| `15s` | 64 °C | `998 / 998 / 998 / 998 MHz` | |
| `20s` | 70 °C | `998 / 998 / 998 / 998 MHz` | |
| `25s` | 73 °C | `998 / 998 / 998 / 998 MHz` | |
| `30s` | 73 °C | `998 / 998 / 998 / 998 MHz` | |
| `35s` | **75 °C** | `800 / 800 / 800 / 800 MHz` | Thermal governor steps down |
| `40s` | 74 °C | `800 / 800 / 800 / 800 MHz` | |
| `45s` | **75 °C** | `800 / 800 / 800 / 800 MHz` | Peak temp capped at 75 °C |
| `50s` | 72 °C | `400 / 400 / 400 / 400 MHz` | Thermal step-down holds temp < 75 °C |
| `55s` | 73 °C | `998 / 998 / 998 / 998 MHz` | |
| `60s` | 73 °C | `400 / 400 / 400 / 400 MHz` | Completed full 60s safely |
| **+30s Cooldown** | **57 °C** | `800 / 800 / 998 / 998 MHz` | Dropped 18 °C in 30s |

* **Kernel Log Post-Stress:** `0` panic, oops, critical temp, or RCU-stall events.
* **Takeaway:** The MSM8916 thermal governor cleanly caps sustained 4-core load at **75 °C** (never reaching the 80 °C abort limit). For 24/7 high-load server use inside the closed plastic shell, adding a small stick-on aluminum heatsink will keep sustained clocks closer to `998 MHz`.

---

### 3. eMMC Wear & Sequential Speed (SK hynix `H9TQ32A4GTMC`)
* **Wear Sysfs:** `life_time=[0x00 0x00]`, `pre_eol_info=[0x00]` (`0x00` indicates the eMMC controller does not report EXT_CSD lifetime estimates).
* **16 MiB Sequential Write (`conv=fdatasync`):** **`9.3 MB/s`** (`1.808s` uncached to ext4 on eMMC).
* **16 MiB Sequential Read (page-cache caveat):** `761 MB/s` (`0.022s`, served from RAM page cache since non-root cannot drop caches).

---

### 4. Radio & Peripheral Enumeration (Redacted)
* **Wi-Fi (`wlan0`):** Scan detected **`1` network** *(SSIDs/BSSIDs redacted)*.
* **Bluetooth:** **`1` HCI controller** exposed under `/sys/class/bluetooth` *(MACs redacted)*.

---

### 5. USB Link Throughput (16 MiB Dongle → Host over SSH)
* **Measured Throughput:** **`5.77 MB/s`** (`2.77s` for `16 MiB` streamed over encrypted USB RNDIS + SSH, ≈ `46.2 Mbps`, zero temporary files written).
* **Overall Re-Run Summary:** `12 PASS / 1 WARN (pre-NTP clock) / 0 FAIL` → **`OVERALL RESULT: PASS`**.

### Security & Redaction Audit
* Zero SSH keys generated or modified; no passwords stored or logged.
* Zero IMEIs, IMSIs, ICCIDs, serial numbers, MACs, SSIDs, or BSSIDs emitted.
* Temporary log (`tests/.last_hw.log`) deleted immediately after parsing.
