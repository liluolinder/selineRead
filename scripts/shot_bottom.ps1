<#
.SYNOPSIS
    Screenshot each page after scrolling all the way to the bottom.

.DESCRIPTION
    Why this exists: round 30's user-reported bug ("content disappears when you scroll")
    survived nine rounds of page x theme x layout screenshot checks, because those shots
    were all taken shortly after load -- before anyone scrolled to the end. Boundary
    states (scrolled past the end, collapsed content, sticky headers) only show up there.

    Each run:
      * seeds enough content for the page to actually overflow,
      * drives the scroll probe with a large step count (deliberately overshoots, which
        is exactly the state that broke culling),
      * captures a late frame (settle after the scroll finishes),
      * reads the app log and records `page=` / `scroll=` so a wrong-state shot is caught
        instead of silently accepted.

    Output goes to -OutDir (default %TEMP%\seline-bottom-shots), one PNG per page.

.EXAMPLE
    pwsh -NoProfile -File scripts\shot_bottom.ps1
    pwsh -NoProfile -File scripts\shot_bottom.ps1 -Steps 260 -OutDir $env:TEMP\bottom
#>
param(
    [string]$OutDir = "",
    [string]$ExeDir = "",
    [int]$Steps = 420,
    [int]$SettleFrames = 900
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ExeDir)) { $ExeDir = Join-Path $repo "target\debug\bin" }
$exe = Join-Path $ExeDir "main.exe"
if (-not (Test-Path $exe)) { throw "missing $exe -- run 'cjpm build -g' first (probes are debug-only)" }
if ([string]::IsNullOrWhiteSpace($OutDir)) { $OutDir = Join-Path $env:TEMP "seline-bottom-shots" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# page = diag page name (from the FRAME line); seeds make the page tall enough to scroll
$pages = @(
    # 首页热门列表来自网络（100 条），本身就够高；收藏页要种 24 条才滚得起来
    @{ name = "home"; page = "home"; target = "home"; args = @("--tab=0"); seeds = @{} },
    @{ name = "favorites"; page = "favorites"; target = "favorites"; args = @("--tab=1");
        seeds = @{ SELINE_READ_FAVORITES_SEED = "1"; SELINE_READ_FAVORITES_SEED_COUNT = "24" } },
    @{ name = "booklists"; page = "booklists"; target = "booklists"; args = @("--tab=2"); seeds = @{ SELINE_READ_BOOKLISTS_COUNT = "40" } },
    @{ name = "downloads"; page = "downloads"; target = "downloads"; args = @("--tab=3"); seeds = @{ SELINE_READ_DOWNLOADS_SEED = "63" } },
    @{ name = "settings"; page = "settings"; target = "settings"; args = @("--tab=4"); seeds = @{} },
    @{ name = "account"; page = "account"; target = "account"; args = @("--tab=5");
        seeds = @{ SELINE_READ_ACCOUNT_NOTE = "1"; SELINE_READ_ACCOUNT_SEED_COUNT = "8" } },
    @{ name = "booklistdetail"; page = "booklist-detail"; target = "booklistdetail"; args = @(); seeds = @{ SELINE_READ_BOOKLIST_BOOKS = "40" } }
    # 详情页暂不纳入：--shot 模式下探针写进 detailScroll 的值会被详情页状态复位，
    # 日志里始终是 0（可能是详情页打开时机与探针的竞争）。已知工具限制，先跳过，
    # 详情页的滚动性能由 measure_pages 单独覆盖。
    # @{ name = "detail"; page = "detail"; target = "detail"; ... }
)

$log = Join-Path $env:TEMP "seline_read_debug.log"
$made = 0
$failed = @()

# Only ever clean up stale (>5 min) instances of THIS exe; never touch the user's window
# and never kill a sibling script's freshly launched process (that manifests as exit -1).
foreach ($stale in @(Get-Process main -ErrorAction SilentlyContinue)) {
    try {
        if (($stale.Path -eq $exe) -and ((Get-Date) - $stale.StartTime).TotalMinutes -gt 5) {
            Stop-Process -Id $stale.Id -Force -ErrorAction SilentlyContinue
        }
    } catch {
    }
}

foreach ($entry in $pages) {
    $shot = Join-Path $OutDir ($entry.name + "-bottom.png")
    Remove-Item $shot -ErrorAction SilentlyContinue
    Remove-Item $log -ErrorAction SilentlyContinue

    $env:SELINE_READ_SCROLL_PERF_TARGET = $entry.target
    $env:SELINE_READ_SCROLL_PERF = "$Steps"
    foreach ($k in $entry.seeds.Keys) { Set-Item -Path ("env:" + $k) -Value $entry.seeds[$k] }

    # 偶尔一次抓不到（实例刚被杀、这次启动慢）：重试一次并换**更小**的 settle。
    # settle 等的是"呈现过的帧"，UI 空闲后不再出帧，settle 越大越容易永远等不到。
    foreach ($attempt in 1..2) {
        Remove-Item $shot -ErrorAction SilentlyContinue
        $fallbackFrames = If ($entry.ContainsKey("fallback")) { $entry.fallback } Else { 180 }
        $frames = if ($attempt -eq 1) { $SettleFrames } else { $fallbackFrames }
        $argList = @("--window=1280x900", "--perf", "--settle=$frames", "--shot=$shot") + $entry.args
        $proc = Start-Process -FilePath $exe -WorkingDirectory $repo -ArgumentList $argList -PassThru -WindowStyle Hidden
        for ($i = 0; $i -lt 240; $i++) {
            Start-Sleep -Milliseconds 500
            if (Test-Path $shot) { break }
            if ($proc.HasExited) { break }
        }
        Start-Sleep -Milliseconds 600
        if (-not $proc.HasExited) {
            Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
            $null = $proc.WaitForExit(6000)
            Start-Sleep -Milliseconds 400
        }
        if (Test-Path $shot) { break }
        Write-Host ("  retry " + $entry.name + " (settle=$frames)")
    }

    Remove-Item Env:SELINE_READ_SCROLL_PERF_TARGET -ErrorAction SilentlyContinue
    Remove-Item Env:SELINE_READ_SCROLL_PERF -ErrorAction SilentlyContinue
    foreach ($k in $entry.seeds.Keys) { Remove-Item -Path ("env:" + $k) -ErrorAction SilentlyContinue }

    if (-not (Test-Path $shot)) {
        Write-Host ("  FAIL " + $entry.name + " (no screenshot)")
        $failed += $entry.name
        continue
    }

    # State self-check: which page was actually rendered, and did it really scroll?
    $pageSeen = ""
    $scrollSeen = -1
    if (Test-Path $log) {
        $lastFrame = @(Get-Content $log -ErrorAction SilentlyContinue |
            Where-Object { $_ -like "FRAME *" } | Select-Object -Last 1)
        if ($lastFrame.Count -gt 0 -and $lastFrame[0] -match "page=(\S+)") { $pageSeen = $Matches[1] }
        # 第一个 `scroll=` 是"各页滚动量之和"（当前页就是它的滚动位置）。
        # 行尾还有一个 scroll=，那是 booklistsScroll 专用字段，别的页面永远是 0。
        if ($lastFrame.Count -gt 0 -and $lastFrame[0] -match "page=\S+ .*?scroll=(-?\d+)") {
            $scrollSeen = [int]$Matches[1]
        }
    }
    $ok = ($pageSeen -eq $entry.page) -and ($scrollSeen -gt 0)
    if ($ok) {
        Write-Host ("  ok   " + $entry.name + "-bottom.png  [page=$pageSeen scroll=$scrollSeen]")
        $made += 1
    } else {
        Write-Host ("  FAIL " + $entry.name + "-bottom.png  [page='$pageSeen' scroll=$scrollSeen, " +
            "want page='$($entry.page)' scroll>0]")
        if (Test-Path $log) { Copy-Item $log (Join-Path $OutDir ($entry.name + "-bottom.log")) -Force }
        $failed += $entry.name
    }
}

Write-Host ""
Write-Host ("bottom screenshots: " + $made + " written to " + $OutDir)
if ($failed.Count -gt 0) {
    Write-Host ("failed: " + ($failed -join ", "))
    exit 1
}
