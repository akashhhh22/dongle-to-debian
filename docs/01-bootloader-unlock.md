# 01 — Software-Only Fastboot Bootloader Unlock

## Background
Out of the box, the HiMI `HMUF02-V05` enumerates as `05C6:9024` (RNDIS network adapter at `192.168.100.1` + active ADB interface). However:
* `adb root` fails with `password error` (vendor-modified `adbd`).
* `adb reboot edl` performs a normal reboot instead of entering Qualcomm `9008` mode.
* Holding the physical button on the stock bootloader enters Android Recovery (`18D1:D001`, also non-root `uid=2000`).

Rather than shorting hardware EDL test pads on the PCB, we can enter Fastboot and unlock the stock bootloader cleanly over USB.

---

## Step 1: Verify ADB and Reboot to Bootloader

```powershell
adb devices -l
# Expected: <DEVICE_SERIAL>  device product:UFI model:UFI device:UFI

adb -s <DEVICE_SERIAL> reboot bootloader
```

The stick re-enumerates in Fastboot mode as **`USB\VID_18D1&PID_D00D\<DEVICE_SERIAL>`**.

---

## Step 2: Check Initial Lock State

With a Fastboot driver bound (see [02 — Windows Driver Setup](02-windows-drivers.md)):

```powershell
fastboot devices
fastboot oem device-info
```

Stock output before unlocking:
```text
(bootloader)    Device tampered: false
(bootloader)    Device unlocked: false
(bootloader)    Charger screen enabled: true
```

---

## Step 3: Unlock the Bootloader

Run the standard Fastboot OEM unlock commands:

```powershell
fastboot oem unlock
fastboot oem unlock-go
```

Expected results:
* `oem unlock` → `OKAY`
* `oem unlock-go` → `OKAY`
* *(Note: `flashing unlock` is not implemented on this older LK bootloader and returns `FAILED (remote: 'unknown command')`.)*

Verify the unlocked state:

```powershell
fastboot oem device-info
```

Confirmed output:
```text
(bootloader)    Device tampered: false
(bootloader)    Device unlocked: true
(bootloader)    Charger screen enabled: true
```

## Why This Avoids Hardware EDL Pads
Once `Device unlocked: true` is set, the bootloader permits flashing OpenStick's custom `aboot.bin` directly over Fastboot. As documented in [03 — OpenStick `aboot` & EDL Backup](03-edl-backup.md), OpenStick's `aboot.bin` maps the onboard physical button directly to Qualcomm EDL (`05C6:9008`) and adds `fastboot oem dump` / `fastboot oem reboot-edl` support—eliminating any need to short SMD test pads with tweezers.
