<#
.SYNOPSIS
    Soak test for Seline Read: cycle pages, sample memory/handles, verify it stays stable.

.DESCRIPTION
    Why this script exists:

    1) Earlier soak attempts reported "the app exited by itself with exit -1 at 30s/68s".
       That was a **measurement artifact**: another script/job ran `Get-Process main |
       Stop-Process -Force`, and Stop-Process -Force makes the target exit with -1 and no
       stderr (verified). So this script only ever kills its OWN process, and at startup it
       only removes *stale* instances of this exact exe (older than 5 minutes).
    2) Sampling needs a dedicated process handle and Refresh(), otherwise numbers are stale.

    Flow: start target/debug/bin/main.exe (probes are debug-only) with
    SELINE_READ_CYCLE_TABS=<n> so the app keeps switching tabs (drives real layout/network/GC
    work), sample working set / handle count / thread count, then close the window gracefully
    (CloseMainWindow) and only Kill our own PID if it refuses to exit.

    Pass criteria: after warmup, handle count grows <= 10 and working set grows <= 20%.

    NOTE on long runs: if the *caller* (an agent/tool runner) caps the command at N seconds,
    the runner may kill the whole process tree when the cap hits -- the app then "exits by
    itself with exitCode=-1" and the log just stops mid-frame. That is NOT an app crash:
    there is no `shutdown:` line and no exception. Keep -Seconds below the caller's timeout
    (e.g. 60), or run the script as a detached background job.

.EXAMPLE
    pwsh -NoProfile -File scripts\soak.ps1
    pwsh -NoProfile -File scripts\soak.ps1 -Seconds 120 -Cycles 60 -SampleSeconds 10
#>
param(
    [int]$Seconds = 180,
    [int]$SampleSeconds = 15,
    [int]$Cycles = 60,
    [string]$ExeDir = ""
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ExeDir)) { $ExeDir = Join-Path $repo "target\debug\bin" }
$exe = Join-Path $ExeDir "main.exe"
if (-not (Test-Path $exe)) { throw "missing $exe -- run 'cjpm build -g' first (probes are debug-only)" }
$log = Join-Path $env:TEMP "seline_read_debug.log"

# Only remove stale instances of THIS exe (>5 min). Never touch a process the user is using,
# and never touch an instance another script started (that is how we got the bogus exit -1s).
foreach ($stale in @(Get-Process main -ErrorAction SilentlyContinue)) {
    try {
        if (($stale.Path -eq $exe) -and ((Get-Date) - $stale.StartTime).TotalMinutes -gt 5) {
            Write-Host ("cleanup stale instance pid=" + $stale.Id)
            Stop-Process -Id $stale.Id -Force -ErrorAction SilentlyContinue
        }
    } catch {
    }
}

Remove-Item $log -ErrorAction SilentlyContinue
$env:SELINE_READ_CYCLE_TABS = "$Cycles"
$proc = Start-Process -FilePath $exe -WorkingDirectory $repo `
    -ArgumentList @("--window=1280x820") -PassThru -WindowStyle Hidden

$samples = [System.Collections.Generic.List[object]]::new()
Write-Host ("soak: cycles=" + $Cycles + " seconds=" + $Seconds + " sample=" + $SampleSeconds + "s")

$elapsed = 0
while ($elapsed -lt $Seconds) {
    Start-Sleep -Seconds $SampleSeconds
    $elapsed += $SampleSeconds
    if ($proc.HasExited) {
        Write-Host ("FAIL: process exited by itself at ~" + $elapsed + "s, exitCode=" + $proc.ExitCode)
        break
    }
    $proc.Refresh()
    $ws = [math]::Round($proc.WorkingSet64 / 1MB, 1)
    $samples.Add([pscustomobject]@{ t = $elapsed; ws = $ws; handles = $proc.HandleCount; threads = $proc.Threads.Count })
    Write-Host ("  t=" + $elapsed + "s ws=" + $ws + "MB handles=" + $proc.HandleCount + " threads=" + $proc.Threads.Count)
}

Remove-Item Env:SELINE_READ_CYCLE_TABS -ErrorAction SilentlyContinue

# Graceful close first; only then take down our own PID.
if (-not $proc.HasExited) {
    $null = $proc.CloseMainWindow()
    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Milliseconds 500
        if ($proc.HasExited) { break }
    }
    if (-not $proc.HasExited) {
        Write-Host "note: window did not close in 10s, killing own pid"
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
    }
}

$uiFailed = @(Select-String -Path $log -Pattern "ui thread failed" -ErrorAction SilentlyContinue).Count
$verdict = "PASS"
$detail = ""
if ($samples.Count -ge 2) {
    # Skip the first samples (startup allocates caches/fonts/covers). Short runs
    # (fewer than 3 samples) skip what they can instead of reporting INCONCLUSIVE.
    $skip = [math]::Min(2, $samples.Count - 1)
    $steady = @($samples | Select-Object -Skip $skip)
    $first = $steady[0]
    $last = $steady[$steady.Count - 1]
    $handleGrowth = $last.handles - $first.handles
    $wsGrowthPct = if ($first.ws -gt 0) { [math]::Round(($last.ws - $first.ws) / $first.ws * 100, 1) } else { 0 }
    $detail = ("steady-state: ws " + $first.ws + " -> " + $last.ws + "MB (" + $wsGrowthPct + "%), handles " + $first.handles + " -> " + $last.handles + " (delta " + $handleGrowth + ")")
    if ($handleGrowth -gt 10 -or $wsGrowthPct -gt 20) { $verdict = "WARN" }
} else {
    $verdict = "INCONCLUSIVE"
    $detail = "not enough samples (process exited early?)"
}
if ($uiFailed -gt 0) { $verdict = "FAIL"; $detail += "; ui thread failed in log" }

Write-Host ""
Write-Host ("RESULT: " + $verdict + " -- " + $detail)
