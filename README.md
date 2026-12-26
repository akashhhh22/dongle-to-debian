# HiMI HMUF02-V05 (MSM8916) → OpenStick Debian Linux

A step-by-step hardware reverse-engineering and conversion log turning a budget **HiMI `HMUF02-V05`** 4G LTE USB stick modem (Qualcomm Snapdragon 410 / MSM8916) into a standalone 64-bit **OpenStick Debian Linux** micro-server—from a Windows host, **without shorting PCB EDL test pads**.

## Key Highlight: Software-Only EDL Access
Many newer HiMI `UFI` sticks ship with a vendor-restricted `adbd` (`password error` on `adb root`) and disable `adb reboot edl` / `fastboot oem reboot-edl`. Instead of probing or shorting tiny SMD test pads on the PCB with tweezers, this workflow:
1. Unlocks the stock bootloader cleanly via standard Fastboot (`fastboot oem unlock` / `oem unlock-go`).
2. Flashes OpenStick's `aboot.bin` bootloader over Fastboot.
3. Uses the stock onboard physical button + OpenStick `aboot` to drop directly into **Qualcomm EDL (`05C6:9008`)** for full partition backups and flashing.

---

## Confirmed Hardware Specs (`HMUF02-V05`)

| Component | Confirmed Details |
| :--- | :--- |
| **PCB Revision** | `HMUF02-V05` (HiMI) |
| **SoC** | Qualcomm **MSM8916** (Snapdragon 410, Quad-core ARM Cortex-A53, 64-bit ARMv8-A) |
| **Memory / Storage (eMCP)** | SK hynix **`H9TQ32A4GTMC`** — **512 MB LPDDR3** + **4 GB eMMC** (`3,817,472` 1KB blocks / 3.64 GiB) |
| **Cellular Modem** | Integrated Qualcomm LTE Cat 4 (`HIMI_U01_MODEM_V2.0`, single-SIM `ssss`) |
| **Wi-Fi** | Integrated Qualcomm WCN3620 (2.4 GHz 802.11 b/g/n) |
| **Stock OS** | Embedded Android 4.4.4 KitKat (`msm8916_32_512`, Linux `3.10.28`, `userdebug/test-keys`) |
| **Flashed OS (Verified)** | **Debian GNU/Linux 13 (trixie)** (`aarch64`, Linux `6.6.0-msm8916`, `2.8 GB` free on `/`, ModemManager + Wi-Fi AP active) |
| **Stock USB Modes** | `05C6:9024` (RNDIS + ADB), `05C6:9091` (early-boot DIAG + Serial + ADB), `18D1:D00D` (Fastboot), `18D1:D001` (Recovery) |

> **Clone Warning:** Some budget sticks sold in identical plastic shells use non-Qualcomm chipsets (e.g., ASR1802 or ZX297520) that are **not** compatible with OpenStick. Always verify `MSM8916` via USB VID/PID (`05C6:*`), `adb shell getprop ro.board.platform`, and the PCB silkscreen before flashing.

---

## Step-by-Step Guides

1. [01 — Software-Only Fastboot Bootloader Unlock](docs/01-bootloader-unlock.md)
2. [02 — Windows Fastboot (`18D1:D00D`) & EDL (`05C6:9008`) Driver Setup](docs/02-windows-drivers.md)
3. [03 — OpenStick `aboot` Flash, Button-Triggered EDL, and Partition Backup](docs/03-edl-backup.md)
4. [04 — Flashing OpenStick Debian (`HMUF02`) & Post-Boot SSH Verification](docs/04-flash-debian.md)
5. [05 — Automated Health-Check & Stability Verification](docs/05-automated-verification.md)
6. [06 — Hardware Benchmark & Thermal Stress Report](docs/06-hardware-stress-tests.md)
7. [07 — Online Setup (Wi-Fi + NTP), `zram` (`zstd`), and Network Baseline](docs/07-online-zram-iperf.md)

## Repository Safety Policy
This repository stores **documentation and scripts only**. All device-specific calibration dumps (`fsc`, `fsg`, `modemst1`, `modemst2`, `persist`, `abootbak`), raw firmware images, and third-party downloads are strictly excluded via `.gitignore`, and all personal serial numbers / IMEIs are redacted.
