<#
.SYNOPSIS
    Screenshot matrix for Seline Read: pages x themes (and optionally mobile width).

.DESCRIPTION
    Manual screenshot checks kept missing states (light theme broke nothing this time,
    but the dark 4 blank icons went unnoticed for weeks because nobody compared pages
    side by side). This script renders every main page in both themes in one run and
    writes PNGs into one folder, so a human can eyeball them as a set.

    Requirements / gotchas:
      * debug build -- probes are debug-only (`cjpm build -g`).
      * ALWAYS passes `--perf`: `--settle=N` counts FRAMES, and a static page stops
        requesting frames (dirty-frame rendering), so without --perf the screenshot
        may never be taken. That cost an hour once; see README.
      * Light theme is forced with `SELINE_READ_LIGHT=1` (probe).

.EXAMPLE
    pwsh -NoProfile -File scripts\shot_matrix.ps1
    pwsh -NoProfile -File scripts\shot_matrix.ps1 -OutDir $env:TEMP\matrix -Mobile
#>
param(
    [string]$OutDir = "",
    [switch]$Mobile,
    [string]$ExeDir = "",
    # 420 帧（~7s）：网络页面基本加载完，又还没到"UI 空闲不再出帧"的阶段。
    # 220 太早（首页/收藏/书单常拍到骨架），详情页更是不够（见 README）。
    [int]$SettleFrames = 420
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ExeDir)) { $ExeDir = Join-Path $repo "target\debug\bin" }
$exe = Join-Path $ExeDir "main.exe"
if (-not (Test-Path $exe)) { throw "missing $exe -- run 'cjpm build -g' first (probes are debug-only)" }
if ([string]::IsNullOrWhiteSpace($OutDir)) { $OutDir = Join-Path $env:TEMP "seline-shot-matrix" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$window = if ($Mobile) { "390x844" } else { "1280x900" }
$suffix = if ($Mobile) { "mobile" } else { "desktop" }

# 页面 -> 额外参数。详情页用真实书；书单详情需要先打开第一份书单。
$pages = @(
    @{ name = "home"; args = @("--tab=0"); expect = "home" },
    @{ name = "favorites"; args = @("--tab=1"); expect = "favorites" },
    @{ name = "booklists"; args = @("--tab=2"); expect = "booklists" },
    @{ name = "downloads"; args = @("--tab=3"); expect = "downloads" },
    @{ name = "settings"; args = @("--tab=4"); expect = "settings" },
    @{ name = "account"; args = @("--tab=5"); expect = "account" },
    # 详情页要等真实数据回来（慢网络 5~10 秒），220 帧只拍到"(加载中...)"骨架
    # 详情页要等真实数据；但 settle 太大时 chui 可能等不到足够"呈现帧"
    #（UI 空闲后不再出帧），所以兜底用 150 帧 —— 至少能拍到当时的状态。
    @{ name = "detail"; args = @("--tab=0", "--book=6070294|82ace0"); settle = 700; fallback = 150; expect = "detail" }
)

$themes = @(
    @{ name = "dark"; env = @{} },
    @{ name = "light"; env = @{ SELINE_READ_LIGHT = "1" } }
)

# 只清理"本 exe 且超过 5 分钟"的陈旧实例：绝不碰用户正在用的窗口，
# 也绝不碰并行跑的其他脚本刚启动的实例（那样会让它们以 exit -1 退出）。
foreach ($stale in @(Get-Process main -ErrorAction SilentlyContinue)) {
    try {
        if (($stale.Path -eq $exe) -and ((Get-Date) - $stale.StartTime).TotalMinutes -gt 5) {
            Stop-Process -Id $stale.Id -Force -ErrorAction SilentlyContinue
        }
    } catch {
    }
}

$made = 0
$loadingShots = 0
$failed = @()
foreach ($theme in $themes) {
    foreach ($page in $pages) {
        $shot = Join-Path $OutDir ("{0}-{1}-{2}.png" -f $page.name, $theme.name, $suffix)
        Remove-Item $shot -ErrorAction SilentlyContinue
        foreach ($key in $theme.env.Keys) { Set-Item -Path ("env:" + $key) -Value $theme.env[$key] }
        # 偶尔一次抓不到图（比如上一实例刚被杀、这次启动慢）：重试一次更长的 settle，
        # 不要把"工具偶发失败"误报成"页面有问题"。
        foreach ($attempt in 1..2) {
            Remove-Item $shot -ErrorAction SilentlyContinue
            $base = If ($page.ContainsKey("settle")) { $page.settle } Else { $SettleFrames }
            if ($attempt -eq 1) {
                $frames = $base
            } else {
                # 第二次换"小 settle"兜底（不是放大）：放大反而更容易等不到帧
                $frames = If ($page.ContainsKey("fallback")) {
                    $page.fallback
                } Else {
                    [int]($base / 2)
                }
            }
            $argList = @("--window=$window", "--perf", "--settle=$frames", "--shot=$shot") + $page.args
            Remove-Item (Join-Path $env:TEMP "seline_read_debug.log") -ErrorAction SilentlyContinue
            $proc = Start-Process -FilePath $exe -WorkingDirectory $repo -ArgumentList $argList -PassThru -WindowStyle Hidden
            for ($i = 0; $i -lt 200; $i++) {
                Start-Sleep -Milliseconds 500
                if (Test-Path $shot) { break }
                if ($proc.HasExited) { break }
            }
            Start-Sleep -Milliseconds 600
            if (-not $proc.HasExited) {
                Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
                # 等它真的退出：上一个实例还在关（图像工作线程有 2s 的有界等待）时
                # 立刻启下一个，实测会让新实例拍不到图（详情页连续两次失败）。
                $null = $proc.WaitForExit(6000)
                Start-Sleep -Milliseconds 500
            }
            if (Test-Path $shot) { break }
            Write-Host ("  retry " + (Split-Path -Leaf $shot))
        }
        foreach ($key in $theme.env.Keys) { Remove-Item -Path ("env:" + $key) -ErrorAction SilentlyContinue }
        if (Test-Path $shot) {
            # 内容自检：截图"看起来成功"不代表拍对了状态（曾拍到骨架页/别的页面）。
            # 日志里每帧都有 `page=<name> loading=<0|1>`，用最后一行核对实际页面。
            $expect = If ($page.ContainsKey("expect")) { $page.expect } Else { $page.name }
            $frameLog = Join-Path $env:TEMP "seline_read_debug.log"
            $pageSeen = ""
            $loadingSeen = ""
            if (Test-Path $frameLog) {
                $lastFrame = @(Get-Content $frameLog -ErrorAction SilentlyContinue |
                    Where-Object { $_ -like "FRAME *" } | Select-Object -Last 1)
                if ($lastFrame.Count -gt 0 -and $lastFrame[0] -match "page=(\S+)") {
                    $pageSeen = $Matches[1]
                }
                if ($lastFrame.Count -gt 0 -and $lastFrame[0] -match "loading=(true|false)") {
                    $loadingSeen = $Matches[1]
                }
            }
            if ($pageSeen -ne "" -and $pageSeen -ne $expect) {
                Write-Host ("  FAIL " + (Split-Path -Leaf $shot) +
                    " (state mismatch: page=$pageSeen, expected $expect)")
                $failed += ($page.name + "/" + $theme.name)
            } else {
                $stateNote = if ($pageSeen -eq "") { "state unknown (no FRAME line)" }
                    else { "page=$pageSeen loading=$loadingSeen" }
                if ($loadingSeen -eq "true") {
                    # 页面还在加载：截图内容是骨架，用来核对"内容"意义不大 —— 明确提示，
                    # 不静默当成好图。
                    Write-Host ("  ok   " + (Split-Path -Leaf $shot) + "  [" + $stateNote + "]")
                    Write-Host "       warn: still loading -- screenshot may show skeleton"
                    $loadingShots += 1
                } else {
                    Write-Host ("  ok   " + (Split-Path -Leaf $shot) + "  [" + $stateNote + "]")
                }
                $made += 1
            }
        } else {
            Write-Host ("  FAIL " + (Split-Path -Leaf $shot))
            # 失败时留下日志，否则下次只能靠猜（detail 页偶尔拍不到，
            # 是应用提前退出、还是没到 settle 帧数，看日志一眼就知道）。
            $logSrc = Join-Path $env:TEMP "seline_read_debug.log"
            if (Test-Path $logSrc) {
                $logDst = Join-Path $OutDir ("{0}-{1}-{2}.log" -f $page.name, $theme.name, $suffix)
                Copy-Item $logSrc $logDst -Force
                $tail = @(Get-Content $logSrc | Select-Object -Last 3)
                foreach ($line in $tail) { Write-Host ("       log: " + $line) }
            }
            $failed += $page.name + "/" + $theme.name
        }
    }
}

Write-Host ""
Write-Host ("screenshots: " + $made + " written to " + $OutDir)
if ($loadingShots -gt 0) {
    Write-Host ("warning: " + $loadingShots + " shot(s) were still loading (skeleton content)")
}
if ($failed.Count -gt 0) {
    Write-Host ("failed: " + ($failed -join ", "))
    exit 1
}
