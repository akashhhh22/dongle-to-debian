<#
.SYNOPSIS
    Host-side + interactive SSH health-check runner for the HMUF02-V05 OpenStick Debian dongle.
.DESCRIPTION
    Performs host-side network checks (ICMP ping latency + TCP port 22) without logging in,
    and optionally streams tests\verify_dongle.sh over a single interactive SSH password session.
    No passwords are stored or logged, and no SSH keys are created or modified.
.EXAMPLE
    .\tests\run_verify.ps1 -NetworkOnly
    .\tests\run_verify.ps1 -Runs 3 -Interval 5
#>
param(
    [string]$HostAddress = "192.168.5.1",
    [string]$User = "user",
    [int]$Runs = 3,
    [int]$Interval = 5,
    [switch]$NetworkOnly
)

$ErrorActionPreference = "Stop"

$passCount = 0
$failCount = 0

Write-Host "================================================================"
Write-Host " Host-Side Network Checks -> $HostAddress"
Write-Host "================================================================"

# 1. ICMP Ping & Latency
$pings = Test-Connection -ComputerName $HostAddress -Count 3 -ErrorAction SilentlyContinue
if ($pings) {
    $times = $pings | ForEach-Object { $_.ResponseTime }
    $avg = [math]::Round(($times | Measure-Object -Average).Average, 2)
    $min = ($times | Measure-Object -Minimum).Minimum
    $max = ($times | Measure-Object -Maximum).Maximum
    Write-Host "[PASS] ICMP ping to $HostAddress succeeded (3/3, min=${min}ms avg=${avg}ms max=${max}ms)"
    $passCount++
} else {
    Write-Host "[FAIL] ICMP ping to $HostAddress failed"
    $failCount++
}

# 2. TCP Port 22 Reachability
$tcp = Test-NetConnection -ComputerName $HostAddress -Port 22 -WarningAction SilentlyContinue
if ($tcp -and $tcp.TcpTestSucceeded) {
    Write-Host "[PASS] TCP port 22 reachable on $HostAddress"
    $passCount++
} else {
    Write-Host "[FAIL] TCP port 22 unreachable on $HostAddress"
    $failCount++
}

if ($NetworkOnly) {
    Write-Host ""
    Write-Host "================================================================"
    Write-Host " HOST-SIDE SUMMARY (NetworkOnly)"
    Write-Host "================================================================"
    Write-Host (" | {0,-10} | {1,-6} |" -f "STATUS", "COUNT")
    Write-Host " |------------|--------|"
    Write-Host (" | {0,-10} | {1,-6} |" -f "PASS", $passCount)
    Write-Host (" | {0,-10} | {1,-6} |" -f "FAIL", $failCount)
    Write-Host "================================================================"
    if ($failCount -eq 0) { exit 0 } else { exit 1 }
}

if ($failCount -gt 0) {
    Write-Host "Aborting SSH checks because host-side network checks failed."
    exit 1
}

$scriptPath = Join-Path $PSScriptRoot "verify_dongle.sh"
if (-not (Test-Path $scriptPath)) {
    Write-Host "[FAIL] Missing script: $scriptPath"
    exit 1
}

Write-Host ""
Write-Host "Launching single interactive SSH session to $User@$HostAddress (Runs=$Runs, Interval=${Interval}s)..."
Write-Host "Enter your SSH password when prompted:"
Write-Host ""

# Use cmd.exe stdin redirection so Windows OpenSSH prompts on CONIN$ while piping verify_dongle.sh to sh -s
$cmdLine = "ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no $User@$HostAddress `"sh -s -- $Runs $Interval`" < `"$scriptPath`""
cmd.exe /c $cmdLine
exit $LASTEXITCODE
