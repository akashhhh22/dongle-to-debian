# 04 — Flashing OpenStick Debian (`HMUF02`) & Post-Boot SSH Verification

## 1. Download & Verify the `HMUF02` Image

Download `openstick-hmuf02-linux.zip` and `SHA256SUMS.txt` from [`Basistiy/openstick-installer` `v0.0.7`](https://github.com/Basistiy/openstick-installer/releases/tag/v0.0.7):

* **Archive:** `openstick-hmuf02-linux.zip`
* **Verified SHA256:** `5DE96CD5735203E4E221D6B4DBE59BC80F527BE649E6ECAD52AAB4B3496C22AC`
* **Extracted Image:** `full_emmc.bin` (`3,909,091,328` bytes — exact 3.64 GiB match for the SK hynix `H9TQ32A4GTMC` 4 GB eMMC)

### `full_emmc.bin` GPT Layout
| # | Partition | Size | Purpose |
| :--- | :--- | :--- | :--- |
| 1–6 | `fsc`, `fsg`, `modem`, `modemst1`, `modemst2`, `persist` | ~100.5 MB | Radio firmware & unique calibration (restore yours after flashing!) |
| 7–12 | `sec`, `hyp`, `rpm`, `sbl1`, `tz`, `aboot` | ~3.5 MB | Qualcomm boot chain + `lk2nd` |
| 13 | `boot` | 64 MB | Mainline Linux `/boot` (ext4, `HMUF02` DTB + kernel) |
| 14 | `rootfs` | 3.56 GB | 64-bit Debian GNU/Linux (`aarch64`) |

---

## 2. Flash `full_emmc.bin` & Restore Your Calibration Partitions (EDL)

> **Critical:** Only run this **after** verifying your `backup\*.bin` files from [03 — EDL Backup](03-edl-backup.md).

With the stick in EDL mode (`05C6:9008`, WinUSB bound via Zadig):

```powershell
$env:PATH = "$PWD\edl\.venv\Scripts;$env:PATH"

# 1. Write the full HMUF02 OpenStick Debian image (~9 min at ~6.6 MB/s)
.\edl\.venv\Scripts\python.exe .\edl\edl.py wf openstick\hmuf02\full_emmc.bin --memory=emmc

# 2. Immediately restore YOUR device's unique radio/IMEI calibration partitions
.\edl\.venv\Scripts\python.exe .\edl\edl.py w `
  fsc,fsg,modemst1,modemst2,persist `
  backup\fsc.bin,backup\fsg.bin,backup\modemst1.bin,backup\modemst2.bin,backup\persist.bin --memory=emmc

# 3. Reboot into Debian Linux (note: reset does not take --memory)
.\edl\.venv\Scripts\python.exe .\edl\edl.py reset
```

---

## 3. First-Boot SSH & Verification (`192.168.5.1`)

After rebooting (~25 seconds), the stick enumerates as a Linux Foundation USB RNDIS gadget (`USB\VID_1D6B&PID_0104`) and serves DHCP on `192.168.5.0/24` with the stick at **`192.168.5.1`**:

```powershell
ssh user@192.168.5.1
# Default password: 1  (change immediately with `passwd`!)
```

### Confirmed First-Boot Output (`HMUF02-V05`)

- [x] USB Ethernet interface up and reachable at `192.168.5.1` (`0 ms` ping, TCP port 22 open)
- [x] `uname -a` (64-bit `aarch64` mainline Linux 6.6 kernel):
  ```text
  Linux openstick-debian 6.6.0-msm8916 #6 SMP PREEMPT Thu May 30 14:30:02 UTC 2024 aarch64 GNU/Linux
  ```
- [x] `/etc/os-release`:
  ```text
  PRETTY_NAME="Debian GNU/Linux 13 (trixie)"
  VERSION_ID="13"
  DEBIAN_VERSION_FULL=13.6
  ```
- [x] `free -h` & `df -h / /boot`:
  ```text
  Mem: 317Mi total, 83Mi used, 233Mi available
  /dev/root        3.4G  428M  2.8G  13% /
  /dev/mmcblk0p13   60M   25M   32M  44% /boot
  ```
- [x] `mmcli -L` (Qualcomm LTE modem detected cleanly with restored calibration partitions):
  ```text
  /org/freedesktop/ModemManager1/Modem/0 [1] 0
  ```
- [x] `nmcli dev status` (USB Ethernet, Wi-Fi hotspot, and QMI cellular interface all present):
  ```text
  DEVICE     TYPE      STATE                   CONNECTION
  usb1       ethernet  connected               usb1
  wlan0      wifi      connected               hotspot
  lo         loopback  connected (externally)  lo
  usb0       ethernet  unavailable             --
  wwan0qmi0  gsm       unavailable             --
  ```
