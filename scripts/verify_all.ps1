<#
.SYNOPSIS
    One-command regression for Seline Read: build, tests, probe docs, frame times, smoke.

.DESCRIPTION
    Every acceptance step in this project was learned the hard way (and several were
    measurement artifacts first): frame times must come from per-frame `F` lines, screenshots
    need --perf, probes have their own docs checker, etc. This script chains the verified
    steps so a change can be re-validated with one command instead of remembering nine.

    Steps:
      1. cjpm build -g            debug build (probes only exist in debug)
      2. cjpm test                unit tests (seline_read, plus the sibling repos)
      3. check_probe_docs.ps1     README probe index matches the code
      4. measure_pages.ps1        9 pages, median/p90/slow frames from real per-frame data
      5. smoke tour               21 UI steps without exceptions

    Exit code 0 = all green, 1 = something failed (the summary says which).

.EXAMPLE
    pwsh -NoProfile -File scripts\verify_all.ps1
    pwsh -NoProfile -File scripts\verify_all.ps1 -SkipPerf -SkipSiblings
#>
param(
    [switch]$SkipPerf,
    [switch]$SkipSmoke,
    [switch]$SkipSiblings,
    [switch]$SkipDownloadE2E,
    [switch]$SkipSeedAudit,
    [switch]$SkipPersistenceE2E,
    [int]$SecondsPerPage = 9,
    # 与 measure_pages 自己的判定保持一致（median > 25ms 才算问题）：
    # 17ms 是 vsync 目标，但机器负载高时 22~24ms 属正常抖动，20 会随机红。
    [double]$MaxMedianMs = 25,
    [double]$MaxSlowPercent = 3.0
)

$ErrorActionPreference = "Continue"
$repo = Split-Path -Parent $PSScriptRoot
$results = [System.Collections.Generic.List[object]]::new()

function Add-Result([string]$step, [bool]$ok, [string]$detail) {
    $results.Add([pscustomobject]@{ Step = $step; Ok = $ok; Detail = $detail })
    $mark = if ($ok) { "PASS" } else { "FAIL" }
    Write-Host ("[{0}] {1} -- {2}" -f $mark, $step, $detail)
}

function Find-Cjpm() {
    if ($env:CJPM_EXE -and (Test-Path $env:CJPM_EXE)) { return $env:CJPM_EXE }
    $bundled = "C:\Program\SDK\Cangjie\tools\bin\cjpm.exe"
    if (Test-Path $bundled) { return $bundled }
    $cmd = Get-Command cjpm -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    throw "cjpm not found (set CJPM_EXE or add it to PATH)"
}

$cjpm = Find-Cjpm
$env:PATH = "C:\Program\SDK\Cangjie\tools\bin;C:\Program\SDK\Cangjie\runtime\lib\windows_x86_64_cjnative;$env:PATH"
$exe = Join-Path $repo "target\debug\bin\main.exe"

# ---------------------------------------------------------------- 1. debug build
Push-Location $repo
$buildOut = & $cjpm build -g 2>&1 | Out-String
$buildOk = $LASTEXITCODE -eq 0
Pop-Location
Add-Result "cjpm build -g" $buildOk $(if ($buildOk) { "debug build ok" } else { "see output above" })
if (-not $buildOk) {
    $results | Format-Table -AutoSize | Out-String | Write-Host
    exit 1
}

# SDL3 runtime DLLs live in the sibling chui repo; build.ps1 copies them but a debug-only
# build does not, and the exe fails to start without them.
$sdlDir = Join-Path (Split-Path -Parent $repo) "chui\sdl\.sdl3"
$binDir = Join-Path $repo "target\debug\bin"
foreach ($dll in @("SDL3.dll", "SDL3_ttf.dll")) {
    $src = Join-Path $sdlDir $dll
    if (Test-Path $src) { Copy-Item $src $binDir -Force }
}

# ---------------------------------------------------------------- 2. unit tests
function Run-Suite([string]$path, [string]$name) {
    if (-not (Test-Path (Join-Path $path "cjpm.toml"))) { return }
    Push-Location $path
    $out = & $cjpm test --no-progress 2>&1 | Out-String
    $code = $LASTEXITCODE
    # cjpm prints one `Summary: TOTAL: N` per test PACKAGE and then one final
    # project-level summary. Only the LAST line is the real total -- taking the first
    # under-reported zlibraryAPI4CJ as "77" (and summing double-counted seline_read,
    # whose single package total is repeated as the project total).
    $summaries = @($out -split "`r?`n" | Where-Object { $_ -match "Summary:\s*TOTAL:\s*(\d+)" })
    $total = "?"
    if ($summaries.Count -gt 0 -and $summaries[-1] -match "TOTAL:\s*(\d+)") { $total = [int]$Matches[1] }
    Pop-Location
    Add-Result ("tests: " + $name) ($code -eq 0) ("$total cases ($($summaries.Count) summaries, last = project total), exit=$code")
}

Run-Suite $repo "seline_read"
if (-not $SkipSiblings) {
    foreach ($sibling in @("seline_ui", "selineDownload", "zlibraryAPI4CJ")) {
        $p = Join-Path (Split-Path -Parent $repo) $sibling
        if (Test-Path $p) { Run-Suite $p $sibling }
    }
}

# ------------------------------------------------- 2b. download engine (real HTTP)
# selineDownload 有一组**真实网络**自测（本地 Range 服务器，不碰站点配额）：
# 自动分片、暂停续存、伪造 Range、无 Content-Length、忽略 Range 回退、取消保留分片…
# 这些是"下载能不能续传"的唯一端到端证据，值得进一键回归。
if (-not $SkipSiblings) {
    $engineDir = Join-Path (Split-Path -Parent $repo) "selineDownload"
    $engineSelfTest = Join-Path $engineDir "tools\run-selftest.ps1"
    $python = Get-Command python -ErrorAction SilentlyContinue
    if ((Test-Path $engineSelfTest) -and $python) {
        $rawOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $engineSelfTest 2>&1 | Out-String
        $ok = $LASTEXITCODE -eq 0
        # cjpm 的进度条带 ANSI 转义序列：先剥掉再匹配，否则摘要永远匹配不到
        $clean = [regex]::Replace($rawOut, "\x1b\[[0-9;]*[A-Za-z]", "")
        $m = [regex]::Match($clean, "Summary: TOTAL: (\d+)\s*\n\s*PASSED: (\d+)")
        $summary = if ($m.Success) {
            "total=" + $m.Groups[1].Value + " passed=" + $m.Groups[2].Value
        } else {
            "see output"
        }
        Add-Result "download engine selftest" $ok $summary
    } else {
        Add-Result "download engine selftest" $true "skipped (python or script missing)"
    }
}

# ------------------------------------------------- 2c. app-level download e2e
# 用本地 Range 服务器走完整应用层下载路径：完整下载 / 停止保留分片 / 重启续传。
# 不碰 Z-Library、不消耗每日下载配额。约 40 秒。
if (-not $SkipDownloadE2E) {
    $e2eScript = Join-Path $repo "scripts\download_e2e.ps1"
    $python2 = Get-Command python -ErrorAction SilentlyContinue
    if ((Test-Path $e2eScript) -and $python2) {
        $e2eOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $e2eScript 2>&1 | Out-String
        $e2eOk = $LASTEXITCODE -eq 0
        $passCount = ([regex]::Matches($e2eOut, "(?m)^\s+ok\s")).Count
        $failedCount = ([regex]::Matches($e2eOut, "FAIL")).Count
        Add-Result "download e2e (app level)" $e2eOk ("checks=" + $passCount + " failed=" + $failedCount)
    } else {
        Add-Result "download e2e (app level)" $true "skipped (python or script missing)"
    }
}

# ------------------------------------------------- 2d. seed audit
# 种子探针写的数据如果被启动后的异步加载覆盖，截图/测量结果就不可信
#（detail 详情页曾因此让帧时间测量偶发失效）。这一步比较 2.5s / 8.5s 两次快照。
if (-not $SkipSeedAudit) {
    $auditScript = Join-Path $repo "scripts\seed_audit.ps1"
    if (Test-Path $auditScript) {
        $auditOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $auditScript 2>&1 | Out-String
        $auditOk = $LASTEXITCODE -eq 0
        $stableCount = ([regex]::Matches($auditOut, "(?m)^\s+ok\s")).Count
        Add-Result "seed audit (probe data stable)" $auditOk ("families=" + $stableCount + "/7")
    } else {
        Add-Result "seed audit (probe data stable)" $true "skipped (script missing)"
    }
}

# ------------------------------------------------- 2e. persistence e2e
# 设置/下载记录"跑一次应用写盘 → 重启读回来"，外加坏 config/downloads.json 的容错。
# 会临时改写用户 config/downloads（脚本内部备份并恢复）。
if (-not $SkipPersistenceE2E) {
    $persistScript = Join-Path $repo "scripts\persistence_e2e.ps1"
    if (Test-Path $persistScript) {
        $persistOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $persistScript 2>&1 | Out-String
        $persistOk = $LASTEXITCODE -eq 0
        $persistPass = ([regex]::Matches($persistOut, "(?m)^\s+ok\s")).Count
        Add-Result "persistence e2e (write->restart)" $persistOk ("checks=" + $persistPass)
    } else {
        Add-Result "persistence e2e (write->restart)" $true "skipped (script missing)"
    }
}

# ---------------------------------------------------------------- 3. probe docs
$probeScript = Join-Path $repo "scripts\check_probe_docs.ps1"
if (Test-Path $probeScript) {
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $probeScript 2>&1 | Out-String
    $ok = $LASTEXITCODE -eq 0
    $line = ($out -split "`r?`n" | Where-Object { $_ -match "code probes" } | Select-Object -First 1)
    Add-Result "probe docs" $ok $(if ($line) { $line.Trim() } else { "see output" })
}

# ---------------------------------------------------------------- 4. frame times
if (-not $SkipPerf) {
    $measure = Join-Path $repo "scripts\measure_pages.ps1"
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $measure -Seconds $SecondsPerPage 2>&1 | Out-String
    $worstMedian = 0
    $totalSlow = 0
    $totalSamples = 0
    $pages = 0
    $invalid = @()
    foreach ($line in ($out -split "`r?`n")) {
        # 现在的行尾还有状态列（"ok (home, scrolled)" / "NOT SCROLLED" / "WRONG PAGE ..."）
        if ($line -match '^(\S+)\s+(\d+)\s+(\d+)ms\s+(\d+)ms\s+(\d+)\s+(.*)$') {
            $pages += 1
            $median = [int]$Matches[3]
            $totalSamples += [int]$Matches[2]
            $slow = [int]$Matches[5]
            $state = $Matches[6]
            # 测量自检没过的页不参与性能判定，但要记下来 —— 那说明这一页根本没量到
            if (-not $state.StartsWith("ok")) { $invalid += ($Matches[1] + " (" + $state + ")") }
            if ($median -gt $worstMedian) { $worstMedian = $median }
            $totalSlow += $slow
        }
    }
    # 慢帧按比例判定：偶发 GC 慢帧是正常的，绝对值阈值会随机器负载随机红。
    $slowPct = if ($totalSamples -gt 0) { [math]::Round(100.0 * $totalSlow / $totalSamples, 2) } else { 100.0 }
    $ok = ($pages -ge 8) -and ($invalid.Count -eq 0) -and ($worstMedian -le $MaxMedianMs) -and ($slowPct -le $MaxSlowPercent)
    $detail = "$pages pages, worst median ${worstMedian}ms (limit ${MaxMedianMs}ms), slow $totalSlow/$totalSamples = ${slowPct}% (limit ${MaxSlowPercent}%)"
    if ($invalid.Count -gt 0) {
        $detail += "; invalid measurements: " + ($invalid -join ", ")
    }
    Add-Result "frame times" $ok $detail
}

# ---------------------------------------------------------------- 5. smoke tour
if (-not $SkipSmoke) {
    Get-Process main -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Stop-Process -Force
    Start-Sleep -Milliseconds 800
    $log = Join-Path $env:TEMP "seline_read_debug.log"
    Remove-Item $log -ErrorAction SilentlyContinue
    $env:SELINE_READ_SMOKE_TOUR = "1"
    $proc = Start-Process -FilePath $exe -WorkingDirectory $repo -ArgumentList @("--window=1280x900") -PassThru -WindowStyle Hidden
    $completed = $false
    for ($i = 0; $i -lt 160; $i++) {
        Start-Sleep -Milliseconds 500
        if (Test-Path $log) {
            $hit = Select-String -Path $log -Pattern "smoke: done steps=" -ErrorAction SilentlyContinue
            if ($hit) { $completed = $true; break }
        }
        if ($proc.HasExited) { break }
    }
    Remove-Item Env:SELINE_READ_SMOKE_TOUR -ErrorAction SilentlyContinue
    $uiFailed = @(Select-String -Path $log -Pattern "ui thread failed" -ErrorAction SilentlyContinue).Count
    $exception = @(Select-String -Path $log -Pattern "Exception|panic" -ErrorAction SilentlyContinue).Count
    if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
    $steps = 0
    if (Test-Path $log) {
        $m = Select-String -Path $log -Pattern "smoke: done steps=(\d+)" | Select-Object -Last 1
        if ($m -and $m.Line -match "steps=(\d+)") { $steps = [int]$Matches[1] }
    }
    $ok = $completed -and ($steps -ge 21) -and ($uiFailed -eq 0) -and ($exception -eq 0)
    Add-Result "smoke tour" $ok ("steps=$steps, uiThreadFailed=$uiFailed, exceptions=$exception")
}

# ---------------------------------------------------------------- summary
Write-Host ""
$results | Format-Table -AutoSize | Out-String | Write-Host
$failed = @($results | Where-Object { -not $_.Ok })
if ($failed.Count -eq 0) {
    Write-Host "ALL GREEN ($($results.Count) checks)"
    exit 0
}
Write-Host ("FAILED: " + (($failed | ForEach-Object { $_.Step }) -join ", "))
exit 1
