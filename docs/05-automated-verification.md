# 05 — Automated Health-Check & Stability Verification

A repeatable, zero-dependency health-check suite lives in [`tests/`](../tests/):
* [`tests/verify_dongle.sh`](../tests/verify_dongle.sh) — pure POSIX `sh` script streamed over a single interactive SSH session (no SSH keys, no stored passwords, zero extra packages, strict redaction of IMEI/IMSI/ICCID/serials/MACs).
* [`tests/run_verify.ps1`](../tests/run_verify.ps1) — Windows PowerShell runner supporting `-NetworkOnly` host checks and interactive SSH execution.

## How to Run

```powershell
# Host-side reachability only (no login required)
.\tests\run_verify.ps1 -NetworkOnly

# Full host + 3-run Debian stability check (prompts once for SSH password)
.\tests\run_verify.ps1 -Runs 3 -Interval 5
```

---

## Verified Test Results (`HMUF02-V05` — Debian 13 `trixie`, 3 Runs × 5s Interval)

### 1. Host-Side Network Checks (`-NetworkOnly`)
| Check | Result | Details |
| :--- | :--- | :--- |
| ICMP Ping (`192.168.5.1`) | **PASS** | `3/3` packets, `min=0ms avg=0ms max=0ms` |
| TCP Port `22` (SSH) | **PASS** | Reachable on `192.168.5.1:22` |

### 2. Inside-Debian Stability Checks (3 Consecutive Runs, 5s Apart)
| Subsystem | Result | Verified Observation |
| :--- | :--- | :--- |
| **OS & Kernel** | **PASS** | `aarch64`, `6.6.0-msm8916`, `Debian GNU/Linux 13 (trixie)` |
| **Core Tools** | **PASS** | `ip`, `systemctl`, `nmcli`, `mmcli`, `sha256sum`, `df`, `free`, `ping` all present |
| **Loopback & Process Health** | **PASS** | `127.0.0.1` reachable; load `0.13–0.15` across all 3 runs |
| **Systemd Services** | **PASS** | `0` failed units across all 3 runs |
| **Memory** | **PASS** | `228 MiB` available / `317 MiB` total (`88 MiB` used) |
| **Root Disk** | **PASS** | `13%` used (`2863 MiB` free / `3464 MiB`) |
| **CPU & Thermals** | **PASS** | Governor `schedutil`; max SoC thermal zone `49–50 °C` (well below 75 °C threshold) |
| **Storage R/W Integrity** | **PASS** | `256 KiB` random temp file SHA-256 readback matched on all 3 runs |
| **Kernel Log Scan** | **PASS** | `0` eMMC, ext4, I/O, or kernel panic/oops errors |
| **Modem & Calibration** | **PASS** | `ModemManager` active; `/org/freedesktop/ModemManager1/Modem/0` detected; equipment ID/IMEI length valid *(value redacted)* |
| **Swap Check** | **WARN** *(fixed)* | Initial run warned `swapon command not available` because `/sbin` is omitted from non-root non-login `PATH`; updated `verify_dongle.sh` to include `/usr/sbin:/sbin` and fall back to `/proc/swaps` |
| **Cellular Interface Check** | **FAIL** *(fixed)* | Initial run checked `ip link show wwan0qmi0` — `wwan0qmi0` is a ModemManager/NetworkManager QMI control port rather than an `ip link` netdev (`wwan0`); updated `verify_dongle.sh` to check `ip link show wwan0` or `nmcli dev status` for `wwan0qmi0` |

### Redaction & Security Audit
* Zero SSH keys generated or modified; no passwords stored or logged.
* Zero IMEIs, IMSIs, ICCIDs, serial numbers, or MAC addresses emitted in any check or log.
* Temporary capture log (`tests/.last_verify.log`) was automatically deleted immediately after parsing.
