# dongle-to-debian

Notes and scripts from converting a **HiMI `HMUF02-V05`** 4G LTE USB stick (Qualcomm Snapdragon 410 / `MSM8916`, 512 MB RAM, 4 GB eMMC) into a standalone 64-bit **Debian 13 (`trixie`)** box from Windows.

On this stock firmware, `adb root` returned `password error` and both `adb reboot edl` and `fastboot oem reboot-edl` ignored EDL. Instead of hunting for and shorting tiny SMD EDL test pads with tweezers, I unlocked the stock bootloader over Fastboot (`oem unlock` / `oem unlock-go`), flashed OpenStick's `aboot.bin`, and used the onboard physical button to drop straight into Qualcomm EDL (`05C6:9008`). From there I backed up the six modem/calibration partitions via `bkerler/edl`, flashed the `HMUF02` mainline Linux (`6.6.0-msm8916`) Debian 13 image, and restored my calibration partitions on top.

What works out of the box now: 64-bit Debian 13 over USB RNDIS (`192.168.5.1`), `wlan0` Wi-Fi client + NTP sync, `ModemManager` (`wwan0qmi0`) with intact IMEI/calibration, Bluetooth HCI, and `zram0` (`zstd`, 50% RAM).

![HiMI HMUF02-V05 PCB teardown](assets/hardware-teardown.jpg)

> **Watch out for clones:** Identical plastic shells are sometimes sold with ASR1802 or ZX297520 chipsets instead of `MSM8916`. Check USB VID `05C6`, `adb shell getprop ro.board.platform`, and the PCB silkscreen before flashing anything.

## Live Output (Redacted)

```text
$ uname -a
Linux openstick-debian 6.6.0-msm8916 #6 SMP PREEMPT Thu May 30 14:30:02 UTC 2024 aarch64 GNU/Linux

$ systemd-analyze
Startup finished in 1.278s (kernel) + 8.310s (userspace) = 9.589s

$ free -h
               total        used        free      shared  buff/cache   available
Mem:           317Mi        96Mi        92Mi       1.2Mi       138Mi       220Mi
Swap:          158Mi          0B       158Mi

$ /sbin/swapon --show
NAME       TYPE       SIZE USED PRIO
/dev/zram0 partition 158.7M   0B  100

================================================================
 HEALTH CHECK SUMMARY (tests/verify_dongle.sh — 3 runs, 5s apart)
================================================================
 | STATUS     | COUNT  |
 |------------|--------|
 | PASS       | 46     |
 | WARN       | 0      |
 | FAIL       | 0      |
================================================================
OVERALL RESULT: PASS
```

## Hardware & Measured Numbers

| Item | Result |
| :--- | :--- |
| **Board / SoC / eMCP** | HiMI `HMUF02-V05` · Qualcomm `MSM8916` (4× Cortex-A53) · SK hynix `H9TQ32A4GTMC` (512 MB LPDDR3 / 4 GB eMMC) |
| **OS / Kernel** | Debian GNU/Linux 13 (`trixie`) `aarch64`, Linux `6.6.0-msm8916` |
| **Cold boot** | `9.589s` (`1.278s` kernel + `8.310s` userspace), `0` failed systemd units |
| **RAM / Swap** | `317 MiB` RAM (`220 MiB` available at idle) + `158.7 MiB` `zram0` (`zstd`, `PERCENT=50`) |
| **60s 4-core thermal soak** | `53 °C` idle → `75 °C` peak (`998 → 800 → 400 MHz`) → `57 °C` after 30s cooldown (`0` panics/stalls) |
| **eMMC sequential write** | `9.3 MB/s` (`16 MiB`, `conv=fdatasync`), `2.68 GiB` free on `/`, SHA-256 R/W verified |
| **USB RNDIS + SSH link** | `5.77 MB/s` (`~46.2 Mbps` encrypted, 16 MiB stream), `0 ms` ICMP ping |
| **Radios & Clock** | `ModemManager` active, `wlan0` connected + `NTPSynchronized=yes`, BT HCI present |

## Docs (`docs/`)

1. [01-bootloader-unlock.md](docs/01-bootloader-unlock.md) — Fastboot bootloader unlock (`Device unlocked: true`)
2. [02-windows-drivers.md](docs/02-windows-drivers.md) — Windows driver setup for Fastboot (`18D1:D00D`) and EDL (`05C6:9008`)
3. [03-edl-backup.md](docs/03-edl-backup.md) — Flashing OpenStick `aboot.bin`, button-triggered EDL, and dumping the 6 calibration/bootloader partitions
4. [04-flash-debian.md](docs/04-flash-debian.md) — Flashing `HMUF02` `full_emmc.bin`, restoring `fsc`/`fsg`/`modemst1`/`modemst2`/`persist`, and first-boot SSH
5. [05-automated-verification.md](docs/05-automated-verification.md) — 3-run health check results (`46/46 PASS`)
6. [06-hardware-stress-tests.md](docs/06-hardware-stress-tests.md) — Boot timing, 60s thermal soak, eMMC speed, USB throughput, and SSH host-key regeneration
7. [07-online-zram-iperf.md](docs/07-online-zram-iperf.md) — Host-UTC clock bootstrap, Wi-Fi uplink, NTP sync, and `zram-tools` (`zstd`)

## Scripts (`tests/`)

Pure POSIX `sh` scripts (LF endings pinned via `.gitattributes`) with Windows PowerShell wrappers. Everything uses normal interactive SSH password auth—no SSH keys created, no passwords stored:

```powershell
# Host-side ping + TCP/22 check only (no login)
.\tests\run_verify.ps1 -NetworkOnly

# 3-run health check over one SSH session
.\tests\run_verify.ps1 -Runs 3 -Interval 5

# 60s 4-core thermal soak (auto-aborts at >= 80C), eMMC bench, and 16 MiB USB link test
.\tests\run_hardware.ps1 -StressSec 60 -SampleInt 5 -CooldownSec 30

# Interactive host-UTC bootstrap, Wi-Fi/LTE setup, NTP, and zram-tools (zstd, 50% RAM)
.\tests\run_online_setup.ps1
```

## Backups & Redaction

Partition backups (`fsc.bin`, `fsg.bin`, `modemst1.bin`, `modemst2.bin`, `persist.bin`, `abootbak.bin`), firmware images, local tools (`edl/`, `driver/`, `openstick/`), and temp logs are kept local via `.gitignore`. Image-default SSH host keys were regenerated right after flashing, EXIF metadata was stripped from the teardown photo, and no IMEIs, serials, MACs, SSIDs, or passwords are stored in this repo.

## License

[MIT](LICENSE)
