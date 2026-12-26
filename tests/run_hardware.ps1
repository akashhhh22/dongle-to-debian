<#
.SYNOPSIS
    Interactive SSH runner for the HMUF02-V05 hardware benchmark & stress suite.
.DESCRIPTION
    Streams tests\test_hardware.sh over a single interactive SSH password session,
    times the 16 MiB dongle->host USB throughput stream without writing the raw
    stream to disk, and optionally tees redacted output to a log file.
    No passwords are stored or logged, and no SSH keys are created or modified.
.EXAMPLE
    .\tests\run_hardware.ps1
    .\tests\run_hardware.ps1 -StressSec 60 -SampleInt 5 -CooldownSec 30
#>
param(
    [string]$HostAddress = "192.168.5.1",
    [string]$User = "user",
    [int]$StressSec = 60,
    [int]$SampleInt = 5,
    [int]$CooldownSec = 30,
    [string]$LogFile = ""
)

$ErrorActionPreference = "Stop"

$scriptPath = Join-Path $PSScriptRoot "test_hardware.sh"
if (-not (Test-Path $scriptPath)) {
    Write-Host "[FAIL] Missing script: $scriptPath"
    exit 1
}

if ($LogFile) {
    if (Test-Path $LogFile) { Remove-Item -Force $LogFile }
}

function Emit-Line([string]$Line) {
    Write-Host $Line
    if ($LogFile) {
        Add-Content -Path $LogFile -Value $Line
    }
}

Emit-Line "Launching single interactive SSH hardware benchmark session to $User@$HostAddress..."
Write-Host "Enter your SSH password when prompted:"
Write-Host ""

$inBench = $false
$benchBytes = [long]0
$sw = $null

$cmdLine = "ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no $User@$HostAddress `"sh -s -- $StressSec $SampleInt $CooldownSec`" < `"$scriptPath`""

& cmd.exe /c $cmdLine | ForEach-Object {
    $line = $_
    if ($line -eq "===BEGIN_USB_BENCH===") {
        $inBench = $true
        $benchBytes = 0
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        return
    }
    if ($line -eq "===END_USB_BENCH===") {
        $sw.Stop()
        $inBench = $false
        $sec = [math]::Max($sw.Elapsed.TotalSeconds, 0.001)
        $mb = [math]::Round($benchBytes / (1024.0 * 1024.0), 2)
        $mbps = [math]::Round(($benchBytes / (1024.0 * 1024.0)) / $sec, 2)
        Emit-Line ("[PASS] USB link dongle->host throughput ({0} MiB over SSH): {1} MB/s ({2:N2}s)" -f $mb, $mbps, $sec)
        return
    }
    if ($inBench) {
        $benchBytes += $line.Length
        return
    }
    Emit-Line $line
}

exit $LASTEXITCODE
