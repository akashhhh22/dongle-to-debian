<#
.SYNOPSIS
    Interactive Windows runner for online Wi-Fi/LTE, NTP, and zram-tools setup on the HMUF02-V05 dongle.
.DESCRIPTION
    Copies tests\online_setup.sh to /tmp on the dongle, runs it interactively over SSH (so Wi-Fi
    credentials and sudo passwords are never stored or logged), removes the temporary script,
    and optionally runs tests\run_verify.ps1 afterward.
.EXAMPLE
    .\tests\run_online_setup.ps1
    .\tests\run_online_setup.ps1 -HostAddress 192.168.5.1 -User user -SkipVerify
#>
param(
    [string]$HostAddress = "192.168.5.1",
    [string]$User = "user",
    [int]$VerifyRuns = 3,
    [int]$VerifyInterval = 5,
    [switch]$SkipVerify
)

$ErrorActionPreference = "Stop"

$setupScript = Join-Path $PSScriptRoot "online_setup.sh"
$verifyRunner = Join-Path $PSScriptRoot "run_verify.ps1"

if (-not (Test-Path $setupScript)) {
    Write-Host "[FAIL] Missing script: $setupScript"
    exit 1
}

$utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm:ss", [System.Globalization.CultureInfo]::InvariantCulture)

Write-Host "=== Step 1: Copy online_setup.sh to /tmp on $User@$HostAddress ===" -ForegroundColor Cyan
scp -o PreferredAuthentications=password -o PubkeyAuthentication=no $setupScript "${User}@${HostAddress}:/tmp/online_setup.sh"
if ($LASTEXITCODE -ne 0) {
    Write-Host "[FAIL] scp failed." -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "=== Step 2: Run interactive Wi-Fi/LTE, NTP & zram setup (nothing logged) ===" -ForegroundColor Cyan
ssh -t -o PreferredAuthentications=password -o PubkeyAuthentication=no "${User}@${HostAddress}" "sh /tmp/online_setup.sh '$utc'; rm -f /tmp/online_setup.sh /tmp/online_report.txt"
$setupExit = $LASTEXITCODE

if (-not $SkipVerify -and (Test-Path $verifyRunner)) {
    Write-Host ""
    Write-Host "=== Step 3: Re-run health verification ($VerifyRuns runs, ${VerifyInterval}s interval) ===" -ForegroundColor Cyan
    & $verifyRunner -HostAddress $HostAddress -User $User -Runs $VerifyRuns -Interval $VerifyInterval
    exit $LASTEXITCODE
}

exit $setupExit
