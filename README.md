# dongle-to-debian

Converting a budget **HiMI `HMUF02-V05`** 4G LTE USB stick modem (Qualcomm Snapdragon 410 / `MSM8916`) into a standalone 64-bit **Debian 13 (`trixie`)** micro-server from Windows—using a **software-only EDL path** (no PCB test-pad shorting).

![Debian 13](https://img.shields.io/badge/OS-Debian%2013%20(trixie)%20aarch64-A81D33?style=flat-square&logo=debian&logoColor=white)
![Kernel](https://img.shields.io/badge/Kernel-6.6.0--msm8916-FCC624?style=flat-square&logo=linux&logoColor=black)
![Verification](https://img.shields.io/badge/Verification-46%2F46%20PASS-2ea043?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-58a6ff?style=flat-square)

```text
╭────────────────────────────────────────────────────────────────────────────────╮
│  HMUF02-V05 · OpenStick Debian 13 (trixie)      [ 46 PASS · 0 WARN · 0 FAIL ]  │
├────────────────────────────────────────────────────────────────────────────────┤
│  $ uname -a                                                                    │
│  Linux openstick-debian 6.6.0-msm8916 #6 SMP PREEMPT                           │
│        Thu May 30 14:30:02 UTC 2024 aarch64 GNU/Linux                          │
│                                                                                │
│  $ systemd-analyze                                                             │
│  Startup finished in 1.278s (kernel) + 8.310s (userspace) = 9.589s             │
├────────────────────────────────────────┬───────────────────────────────────────┤
│  $ free -h                             │  $ /sbin/swapon --show                │
│  Mem:  317Mi total  │  96Mi used       │  NAME       TYPE      SIZE    PRIO    │
│        220Mi avail  │ 138Mi buff/cache │  /dev/zram0 partition 158.7M   100    │
│  Swap: 158Mi total  │   0B used        │  Algo: zstd (50% RAM, 0B used)        │
├────────────────────────────────────────┴───────────────────────────────────────┤
│  HEALTH CHECK SUMMARY (3 runs x 5s)                      OVERALL RESULT: PASS  │
│  ┌────────────┬────────┬────────────────────────────────────────────────────┐  │
│  │ STATUS     │ COUNT  │ VERIFIED SUBSYSTEMS                                │  │
│  ├────────────┼────────┼────────────────────────────────────────────────────┤  │
│  │ PASS       │ 46     │ Kernel · Systemd · RAM/zram · eMMC · Modem · NTP   │  │
│  │ WARN       │ 0      │                                                    │  │
│  │ FAIL       │ 0      │                                                    │  │
│  └────────────┴────────┴────────────────────────────────────────────────────┘  │
╰────────────────────────────────────────────────────────────────────────────────╯
```

---

## Hardware Teardown (`HMUF02-V05`)

![HiMI HMUF02-V05 PCB Teardown](assets/hardware-teardown.jpg)

> **Clone Warning:** Some budget sticks sold in identical plastic shells use non-Qualcomm chipsets (e.g., ASR1802 or ZX297520) that cannot run OpenStick Linux. Verify `MSM8916` via USB VID `05C6`, `adb shell getprop ro.board.platform`, and the PCB silkscreen before flashing.

---

## Verified Hardware & Benchmark Metrics

| Metric | Verified Result | Source |
| :--- | :--- | :--- |
| **Target Hardware** | HiMI `HMUF02-V05` · Qualcomm `MSM8916` (4× Cortex-A53) · SK hynix `H9TQ32A4GTMC` (512 MB LPDDR3 / 4 GB eMMC) | Teardown & ADB |
| **Flashed OS & Kernel** | **Debian GNU/Linux 13 (`trixie`)** `aarch64` · Linux `6.6.0-msm8916` | [04-flash-debian.md](docs/04-flash-debian.md) |
| **Cold Boot Time** | **`9.589s`** (`1.278s` kernel + `8.310s` userspace), `0` failed systemd units | [06-hardware-stress-tests.md](docs/06-hardware-stress-tests.md) |
| **Memory & Swap** | `317 MiB` RAM (`220 MiB` available) + **`158.7 MiB` `zram0`** (`zstd`, `50%` RAM) | [07-online-zram-iperf.md](docs/07-online-zram-iperf.md) |
| **60s 4-Core Thermal Soak** | `53 °C` idle → **`75 °C` peak** (`998 → 800 → 400 MHz`) → `57 °C` (30s cooldown), `0` stalls/panics | [06-hardware-stress-tests.md](docs/06-hardware-stress-tests.md) |
| **eMMC Sequential Write** | **`9.3 MB/s`** (`16 MiB`, `conv=fdatasync`), `2.68 GiB` free on `/`, SHA-256 R/W verified | [06-hardware-stress-tests.md](docs/06-hardware-stress-tests.md) |
| **USB RNDIS + SSH Link** | **`5.77 MB/s`** (`~46.2 Mbps` encrypted, 16 MiB stream), `0 ms` ICMP ping | [06-hardware-stress-tests.md](docs/06-hardware-stress-tests.md) |
| **Modem, Radios & Clock** | `ModemManager` active (restored calibration), `wlan0` Wi-Fi uplink + `NTPSynchronized=yes`, BT HCI active | [05](docs/05-automated-verification.md) / [07](docs/07-online-zram-iperf.md) |
| **Automated Health Suite** | **`46 PASS / 0 WARN / 0 FAIL`** across 3 consecutive stability runs (`5s` interval) | [05](docs/05-automated-verification.md) / [07](docs/07-online-zram-iperf.md) |

---

## Key Highlight: Software-Only EDL Access

Newer HiMI `UFI` builds lock `adb root` (`password error`) and ignore `adb reboot edl` / `fastboot oem reboot-edl`. Instead of shorting tiny SMD EDL pads on the PCB:
1. Unlock the stock bootloader cleanly via `fastboot oem unlock` / `oem unlock-go`.
2. Flash OpenStick's `aboot.bin` over Fastboot.
3. Hold the onboard physical button at plug-in to drop straight into **Qualcomm EDL (`05C6:9008`)** for full partition backups and flashing.

---

## Build Guide (`docs/`)

| # | Guide | Focus |
| :--- | :--- | :--- |
| 01 | [01-bootloader-unlock.md](docs/01-bootloader-unlock.md) | Software-only Fastboot bootloader unlock (`Device unlocked: true`) |
| 02 | [02-windows-drivers.md](docs/02-windows-drivers.md) | Windows driver setup for Fastboot (`18D1:D00D`) & EDL (`05C6:9008`) |
| 03 | [03-edl-backup.md](docs/03-edl-backup.md) | OpenStick `aboot.bin` flash, button-triggered EDL, and 6-partition backup |
| 04 | [04-flash-debian.md](docs/04-flash-debian.md) | Flashing `HMUF02` `full_emmc.bin`, calibration restore, and first-boot SSH |
| 05 | [05-automated-verification.md](docs/05-automated-verification.md) | Repeatable 3-run health check (`46/46 PASS`) |
| 06 | [06-hardware-stress-tests.md](docs/06-hardware-stress-tests.md) | Boot timing, 60s 4-core thermal soak, eMMC speed, and USB throughput |
| 07 | [07-online-zram-iperf.md](docs/07-online-zram-iperf.md) | Host-UTC bootstrap, Wi-Fi uplink, NTP sync, and `zram-tools` (`zstd`) |

---

## Automated Verification & Setup Suites (`tests/`)

All shell scripts are pure POSIX `sh` (LF endings pinned via `.gitattributes`), require zero extra packages on the dongle, and use interactive SSH password auth only:

| Script | Windows Runner | Purpose |
| :--- | :--- | :--- |
| [`tests/verify_dongle.sh`](tests/verify_dongle.sh) | [`tests/run_verify.ps1`](tests/run_verify.ps1) | Multi-run health check (OS/kernel, systemd, RAM/swap/disk, thermals, eMMC R/W, redacted modem check) + `-NetworkOnly` mode |
| [`tests/test_hardware.sh`](tests/test_hardware.sh) | [`tests/run_hardware.ps1`](tests/run_hardware.ps1) | Boot analysis, 60s 4-core thermal stress (80 °C auto-abort), eMMC wear/speed, redacted Wi-Fi/BT counts, 16 MiB USB throughput |
| [`tests/online_setup.sh`](tests/online_setup.sh) | [`tests/run_online_setup.ps1`](tests/run_online_setup.ps1) | Interactive UTC clock bootstrap, Wi-Fi/LTE uplink, NTP sync, and `zram-tools` (`zstd`, 50% RAM) setup |

---

## Security & Privacy Hygiene

* **Zero hardware secrets or backups in Git:** All calibration dumps (`fsc`, `fsg`, `modemst1`, `modemst2`, `persist`, `abootbak`), raw images, downloaded tools, and temporary logs are excluded via `.gitignore`.
* **Fresh SSH host keys:** Image-default `/etc/ssh/ssh_host_*` keys were regenerated immediately after flashing (`dpkg-reconfigure openssh-server`).
* **Interactive auth & strict redaction:** All scripts use interactive password prompts only (no stored passwords, no SSH key generation) and never emit IMEIs, IMSIs, ICCIDs, serial numbers, MACs, SSIDs, or BSSIDs. Hardware photos have EXIF/GPS metadata stripped.

## License

Released under the [MIT License](LICENSE).
