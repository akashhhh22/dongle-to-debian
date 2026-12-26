# 02 — Windows Fastboot (`18D1:D00D`) & EDL (`05C6:9008`) Driver Setup

Windows requires two separate USB drivers for the full workflow:
1. **Google Android Bootloader Interface** (`android_winusb.inf`) for native `fastboot.exe` (`18D1:D00D`).
2. **WinUSB** (via Zadig) for `bkerler/edl` in Qualcomm EDL mode (`05C6:9008`).

---

## Part A: Binding Google's Fastboot Driver to `18D1:D00D`

### Why Automatic Driver Search Fails
* Zadig's generic `WinUSB` driver works with `pyusb`, but Google's `fastboot.exe` (`AdbWinApi.dll`) specifically looks for Google's Android Bootloader Interface GUID and will hang at `< waiting for any device >` if Zadig's generic WinUSB is bound.
* Google's official `usb_driver_r13-windows.zip` (`android_winusb.inf`) does **not** explicitly list Qualcomm's generic `PID_D00D`, so Device Manager's automatic folder search will skip it.

### Exact Manual Workaround (Device Manager)
1. Download and extract Google's USB driver (`usb_driver_r13-windows.zip`) locally (e.g., `driver\usb_driver\android_winusb.inf`).
2. With the stick in Fastboot mode (`18D1:D00D`), open **Device Manager** → locate **Android** (under *Other devices* or *Universal Serial Bus devices*).
3. Right-click **Android** → **Update driver**.
4. Click **Browse my computer for drivers**.
5. Click **Let me pick from a list of available drivers on my computer** *(do not use the folder search box above it)*.
6. Leave **Show All Devices** selected → click **Next**.
7. Click **Have Disk...** → **Browse...** → select `android_winusb.inf` → click **OK**.
8. Select **Android Bootloader Interface** → click **Next** → confirm the driver compatibility warning.

Verify native `fastboot.exe` immediately:
```powershell
fastboot devices
# Expected: <DEVICE_SERIAL>    fastboot
```

---

## Part B: Binding WinUSB to `QHSUSB__BULK` (`05C6:9008`) for `bkerler/edl`

> **Driver Note:** `bkerler/edl` talks to the device directly over `libusb`/`WinUSB`. Do **not** install the Qualcomm COM-port QDLoader driver if you are using `bkerler/edl`—use Zadig's **WinUSB** driver instead.

1. Once the stick is in EDL mode (see [03 — EDL Backup](03-edl-backup.md)), confirm it appears in Device Manager as **`QHSUSB__BULK`** (`USB\VID_05C6&PID_9008`).
2. Open **Zadig** → **Options → List All Devices**.
3. Select **`QHSUSB__BULK`** (`05C6:9008`).
4. Set the target driver to **WinUSB** and click **Install Driver**.

### Setting Up `bkerler/edl` on Windows (Python 3.13 Notes)
```powershell
git clone --depth 1 https://github.com/bkerler/edl.git
cd edl
git submodule update --init --recursive --depth 1
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install --upgrade pip
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m pip install libusb-package
```

Two Windows-specific fixes verified during setup:
* **`libusb-1.0.dll`:** Copy `libusb-1.0.dll` from `.venv\Lib\site-packages\libusb_package\` into the `edl\` directory and `.venv\Scripts\` so `pyusb`'s `libusb1` backend loads cleanly.
* **Upstream import-order fix:** In `edlclient/Library/Connection/seriallib.py`, ensure `from types import ModuleType` appears before `termios: ModuleType | None = None`, and run `.\.venv\Scripts\python.exe edl.py` directly (Windows Git checks out `edlclient/edl.py` as a text symlink).
