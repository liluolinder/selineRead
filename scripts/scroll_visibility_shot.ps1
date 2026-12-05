<#
.SYNOPSIS
    截"正在滚动"这一帧，验收"滚动时封面/书名不许消失"。

.DESCRIPTION
    用户要求：主页 / 搜索页 / 书单页滚动时，书籍封面和书名必须一直在，
    不能"停下才出现"。

    做法：debug 构建 + 应用内 `--shot`（渲染器后备缓冲，不依赖窗口是否前台），
    同时用滚动探针让页面真的在滚动；`--settle` 落在滚动进行中，于是截到的
    就是滚动中的一帧。截完读日志做状态自检：页面对不对、到底滚没滚。

    页面数据来源：
      * favorites / booklistdetail / booklists：用种子数据，不依赖网络；
      * home：真实热门接口（需要站点可达）；数据没加载完时日志里没有
        `popular loaded`，脚本会标 `NO DATA`，这张图不能当验收证据。

.EXAMPLE
    pwsh -NoProfile -File scripts\scroll_visibility_shot.ps1
    pwsh -NoProfile -File scripts\scroll_visibility_shot.ps1 -Page booklists
    pwsh -NoProfile -File scripts\scroll_visibility_shot.ps1 -Page home -OutDir $env:TEMP\scroll
#>
param(
    [ValidateSet("home", "favorites", "booklists", "all")]
    [string]$Page = "all",
    [string]$OutDir = "",
    [string]$ExeDir = ""
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ExeDir)) { $ExeDir = Join-Path $repo "target\debug\bin" }
$exe = Join-Path $ExeDir "main.exe"
if (-not (Test-Path $exe)) { throw "missing $exe（先 cjpm build -g）" }
if ([string]::IsNullOrWhiteSpace($OutDir)) { $OutDir = Join-Path $env:TEMP "seline-scroll-visibility" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log = Join-Path $env:TEMP "seline_read_debug.log"

# 每个页面：启动参数、种子环境变量、滚动目标/步数、截图等待帧数
$cases = @(
    @{ name = "favorites"; page = "favorites"; args = @("--tab=1");
       env = @{ SELINE_READ_FAVORITES_SEED = "1"; SELINE_READ_FAVORITES_SEED_COUNT = "24" };
       target = "favorites"; steps = "300"; settle = 150 },
    @{ name = "booklists"; page = "booklists"; args = @("--tab=2");
       env = @{ SELINE_READ_BOOKLISTS_COUNT = "40" };
       target = "booklists"; steps = "300"; settle = 150 },
    # 首页热门来自网络：步数拉长，保证"数据加载完"时滚动仍在进行
    @{ name = "home"; page = "home"; args = @("--tab=0");
       env = @{};
       target = "home"; steps = "1200"; settle = 500 }
)

if ($Page -ne "all") {
    $cases = @($cases | Where-Object { $_.name -eq $Page })
}

# 只清理自己 exe 路径下、超过 5 分钟的残留实例
foreach ($stale in @(Get-Process main -ErrorAction SilentlyContinue)) {
    try {
        if (($stale.Path -eq $exe) -and ((Get-Date) - $stale.StartTime).TotalMinutes -gt 5) {
            Stop-Process -Id $stale.Id -Force -ErrorAction SilentlyContinue
        }
    } catch {
    }
}
Start-Sleep -Milliseconds 500

$failed = @()
foreach ($case in $cases) {
    $shot = Join-Path $OutDir ($case.name + "-scrolling.png")
    Remove-Item $shot -ErrorAction SilentlyContinue
    Remove-Item $log -ErrorAction SilentlyContinue

    $env:SELINE_READ_SCROLL_PERF_TARGET = $case.target
    $env:SELINE_READ_SCROLL_PERF = $case.steps
    foreach ($key in $case.env.Keys) { Set-Item -Path ("env:" + $key) -Value $case.env[$key] }

    $argList = @("--window=1280x900", "--perf", "--settle=$($case.settle)", "--shot=$shot") + $case.args
    Write-Host ("== " + $case.name + " (settle=" + $case.settle + ")")
    $proc = Start-Process -FilePath $exe -WorkingDirectory $repo -ArgumentList $argList -PassThru
    for ($i = 0; $i -lt 240; $i++) {
        Start-Sleep -Milliseconds 500
        if (Test-Path $shot) { break }
        if ($proc.HasExited) { break }
    }
    Start-Sleep -Milliseconds 500
    if (-not $proc.HasExited) {
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        $null = $proc.WaitForExit(6000)
    }

    Remove-Item Env:SELINE_READ_SCROLL_PERF_TARGET -ErrorAction SilentlyContinue
    Remove-Item Env:SELINE_READ_SCROLL_PERF -ErrorAction SilentlyContinue
    foreach ($key in $case.env.Keys) { Remove-Item -Path ("env:" + $key) -ErrorAction SilentlyContinue }

    if (-not (Test-Path $shot)) {
        Write-Host "  FAIL: no screenshot"
        $failed += $case.name
        continue
    }

    # 状态自检：真的滚了吗？页面对吗？首页数据加载了吗？
    $scrollSeen = -1
    $pageSeen = ""
    $hasData = $true
    $didScroll = $false
    if (Test-Path $log) {
        $didScroll = $null -ne (Select-String -Path $log -Pattern "scrollperf: begin" -Quiet)
        $lastFrame = @(Get-Content $log | Where-Object { $_ -like "FRAME *" } | Select-Object -Last 1)
        if ($lastFrame.Count -gt 0) {
            if ($lastFrame[0] -match "page=(\S+)") { $pageSeen = $Matches[1] }
            if ($lastFrame[0] -match " scroll=(\d+)") { $scrollSeen = [int]$Matches[1] }
        }
        if ($case.name -eq "home") {
            $hasData = $null -ne (Select-String -Path $log -Pattern "popular loaded" -Quiet)
        }
    }

    $ok = $didScroll -and ($scrollSeen -gt 0) -and ($pageSeen -eq $case.page) -and $hasData
    $tag = if ($ok) { "OK" } else { "CHECK" }
    Write-Host ("  {0} page={1} scroll={2} scrolled={3} data={4} -> {5}" -f
        $tag, $pageSeen, $scrollSeen, $didScroll, $hasData, $shot)
    if (-not $ok) { $failed += $case.name }
}

Get-ChildItem $OutDir -Filter "*-scrolling.png" | Select-Object FullName, Length
if ($failed.Count -gt 0) {
    Write-Host ("NEEDS REVIEW: " + ($failed -join ", "))
    exit 1
}
Write-Host "ALL SCROLLING SHOTS OK"
