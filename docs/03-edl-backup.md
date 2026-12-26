# 03 — OpenStick `aboot` Flash, Button-Triggered EDL, and Partition Backup

> **Never skip the backup step.** Losing `fsc`, `fsg`, `modemst1`, `modemst2`, or `persist` permanently wipes your device's IMEI and RF calibration data, breaking cellular connectivity.

---

## Step 1: Flash OpenStick `aboot.bin` Over Fastboot

The stock HiMI `aboot` does not support `fastboot oem dump` or `fastboot oem reboot-edl`. With the bootloader unlocked (from [01 — Bootloader Unlock](01-bootloader-unlock.md)), download `base-generic.zip` from [OpenStick/OpenStick `v1`](https://github.com/OpenStick/OpenStick/releases/tag/v1) and flash **only** `aboot.bin` (287 KB):

```powershell
fastboot flash aboot openstick\v1\base-generic\base\aboot.bin
fastboot reboot bootloader
```

This leaves `abootbak` (your original stock `aboot` backup on flash), `boot`, `modem`, `fsc`, `fsg`, `modemst1`, `modemst2`, and `persist` completely untouched.

---

## Step 2: Enter Qualcomm EDL (`05C6:9008`) Using the Physical Button

With OpenStick's `aboot.bin` installed, holding the onboard physical button at power-on drops the stick cleanly into **Qualcomm EDL (`05C6:9008`)**—no tweezer shorting required:

1. Unplug the USB stick.
2. Hold down the small tactile button on the PCB.
3. While holding the button, plug the stick into USB.
4. Keep holding for **2–3 seconds**, then release.

Confirm in PowerShell that `QHSUSB__BULK` (`05C6:9008`) enumerated:
```powershell
Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -like 'USB\VID_05C6*' } | Select-Object Status, FriendlyName, InstanceId
# Expected: QHSUSB__BULK  USB\VID_05C6&PID_9008\...
```

Bind **WinUSB** to `05C6:9008` in Zadig (see [02 — Windows Drivers](02-windows-drivers.md)).

---

## Step 3: Back Up Critical Partitions via `bkerler/edl`

Confirmed stock partition mapping on `HMUF02-V05`:
* `fsc` (`mmcblk0p16`)
* `fsg` (`mmcblk0p20`, 1.5 MB)
* `modemst1` (`mmcblk0p13`, 1.5 MB)
* `modemst2` (`mmcblk0p14`, 1.5 MB)
* `persist` (`mmcblk0p24`, 32 MB)
* `abootbak` (`mmcblk0p5`, 512 KB — original stock bootloader)

Create a local `backup\` directory (gitignored) and dump all six partitions:

```powershell
New-Item -ItemType Directory -Force -Path 'backup' | Out-Null
$env:PATH = "$PWD\edl\.venv\Scripts;$env:PATH"

.\edl\.venv\Scripts\python.exe .\edl\edl.py r `
  fsc,fsg,modemst1,modemst2,persist,abootbak `
  backup\fsc.bin,backup\fsg.bin,backup\modemst1.bin,backup\modemst2.bin,backup\persist.bin,backup\abootbak.bin
```

### Verify Backup Integrity
Confirm every `.bin` file is present, non-empty, and matches expected partition sizes before proceeding to [04 — Flash OpenStick Debian](04-flash-debian.md):

```powershell
Get-ChildItem backup\*.bin | Select-Object Name, Length, @{N='SHA256';E={(Get-FileHash $_.FullName -Algorithm SHA256).Hash}}
```

#### Confirmed `HMUF02-V05` Backup Results
Sahara detected an unfused `MSM8916` (`HWID: 0x007050e100000000`) and auto-loaded the Firehose programmer (`eMMC`, 512-byte sectors) at ~14–18 MB/s. All six partitions dumped cleanly (stored locally in gitignored `backup/`):

| File | Verified Size | Notes |
| :--- | :--- | :--- |
| `fsc.bin` | `1,024` bytes (1 KB) | Modem FS cookie |
| `fsg.bin` | `1,572,864` bytes (1.5 MB) | Golden modem EFS backup |
| `modemst1.bin` | `1,572,864` bytes (1.5 MB) | Active modem EFS / IMEI / NV |
| `modemst2.bin` | `1,572,864` bytes (1.5 MB) | Secondary modem EFS / NV |
| `persist.bin` | `33,554,432` bytes (32 MB) | Wi-Fi / BT MAC & sensor calibration |
| `abootbak.bin` | `1,048,576` bytes (1 MB) | Original stock HiMI bootloader |

*(Optional: For a complete unbrick snapshot, you can also dump the full eMMC image via `edl.py rl backup\full_dump --skip=userdata`.)*
