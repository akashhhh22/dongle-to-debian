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

# 1. Write the full HMUF02 OpenStick Debian image
.\edl\.venv\Scripts\python.exe .\edl\edl.py wf openstick\hmuf02\full_emmc.bin

# 2. Immediately restore YOUR device's unique radio/IMEI calibration partitions
.\edl\.venv\Scripts\python.exe .\edl\edl.py w `
  fsc,fsg,modemst1,modemst2,persist `
  backup\fsc.bin,backup\fsg.bin,backup\modemst1.bin,backup\modemst2.bin,backup\persist.bin

# 3. Reboot into Debian Linux
.\edl\.venv\Scripts\python.exe .\edl\edl.py reset
```

---

## 3. First-Boot SSH & Verification (`192.168.68.1`)

After rebooting, the stick enumerates as a USB Ethernet (RNDIS/ECM) gadget on `192.168.68.1`:

```powershell
ssh user@192.168.68.1
# (or ssh root@192.168.68.1 depending on image defaults)
```

### Post-Boot Verification Checklist *(To Be Filled In After First Boot)*
- [ ] USB Ethernet interface up and reachable at `192.168.68.1`
- [ ] `uname -a` (64-bit `aarch64` mainline Linux kernel):
  ```text
  # TODO: paste uname -a output after first boot
  ```
- [ ] `free -h` and `df -h` (confirming ~512 MB RAM and ~3.5 GB rootfs)
- [ ] `mmcli -L` (confirming ModemManager detects the Qualcomm LTE modem & IMEI intact)
- [ ] `nmcli dev status` (confirming Wi-Fi `wlan0` and cellular `wwan` availability)
