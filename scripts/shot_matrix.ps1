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
    [int]$SettleFrames = 220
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
    @{ name = "home"; args = @("--tab=0") },
    @{ name = "favorites"; args = @( "--tab=1") },
    @{ name = "booklists"; args = @("--tab=2") },
    @{ name = "downloads"; args = @("--tab=3") },
    @{ name = "settings"; args = @("--tab=4") },
    @{ name = "account"; args = @("--tab=5") },
    @{ name = "detail"; args = @("--book=6070294|82ace0") }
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
            $frames = if ($attempt -eq 1) { $SettleFrames } else { $SettleFrames * 3 }
            $argList = @("--window=$window", "--perf", "--settle=$frames", "--shot=$shot") + $page.args
            $proc = Start-Process -FilePath $exe -WorkingDirectory $repo -ArgumentList $argList -PassThru -WindowStyle Hidden
            for ($i = 0; $i -lt 200; $i++) {
                Start-Sleep -Milliseconds 500
                if (Test-Path $shot) { break }
                if ($proc.HasExited) { break }
            }
            Start-Sleep -Milliseconds 600
            if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
            if (Test-Path $shot) { break }
            Write-Host ("  retry " + (Split-Path -Leaf $shot))
        }
        foreach ($key in $theme.env.Keys) { Remove-Item -Path ("env:" + $key) -ErrorAction SilentlyContinue }
        if (Test-Path $shot) {
            Write-Host ("  ok   " + (Split-Path -Leaf $shot))
            $made += 1
        } else {
            Write-Host ("  FAIL " + (Split-Path -Leaf $shot))
            $failed += $page.name + "/" + $theme.name
        }
    }
}

Write-Host ""
Write-Host ("screenshots: " + $made + " written to " + $OutDir)
if ($failed.Count -gt 0) {
    Write-Host ("failed: " + ($failed -join ", "))
    exit 1
}
