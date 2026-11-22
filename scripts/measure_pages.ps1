<#
.SYNOPSIS
    Trustworthy per-page frame-time measurement (debug build + probe-driven scroll).

.DESCRIPTION
    Why a dedicated script: frame timings are easy to mis-measure. Two traps, both hit before:

    1) Do NOT trust `PERF avg`. It used to include startup frames (window creation, first
       layout: 300~900ms each), so the same page measured 37ms while the per-frame median
       was 17ms. `PerfStats` now skips the first 30 frames (`warmupSkipped=30` in the log),
       but the safest signal is still the per-frame `F <tick> <ms>` lines.
    2) Do NOT collect tick/ms into plain arrays and filter them. PowerShell flattens the
       result, `$_[0]` stops working, the filter matches nothing, and you conclude "old and
       new are equally fast" (that happened). Use [pscustomobject]; never flatten.

    Flow: launch target/debug/bin/main.exe per page (debug is required: SELINE_READ_* probes
    are stripped from release), pass `--perf` (writes `F` lines) plus
    SELINE_READ_SCROLL_PERF_TARGET=<page> and SELINE_READ_SCROLL_PERF=<steps>
    (continuous scrolling starting 1.2s after startup). Then count only frames inside the
    scroll window (default tick 55..400) and report median / p90 / frames over 33ms.

    Pass criteria: median near vsync (16~17ms), p90 <= 20ms, >33ms close to zero.

.EXAMPLE
    pwsh -NoProfile -File scripts\measure_pages.ps1
    pwsh -NoProfile -File scripts\measure_pages.ps1 -Targets settings,account -Seconds 12
#>
param(
    [string[]]$Targets = @("home", "search", "favorites", "booklists", "detail",
        "downloads", "settings", "account", "booklistdetail"),
    [int]$Steps = 150,
    [int]$Seconds = 17,
    [int]$WindowFrom = 55,
    [int]$WindowTo = 400,
    [int]$SlowMs = 33,
    [string]$ExeDir = ""
)

$ErrorActionPreference = "Stop"
# `powershell -File x.ps1 -Targets a,b` passes that as ONE string, so split on commas
# here to support both the array form and the comma-separated form.
$Targets = @($Targets | ForEach-Object { $_ -split ',' } |
    ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })
$repo = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ExeDir)) {
    $ExeDir = Join-Path $repo "target\debug\bin"
}
$exe = Join-Path $ExeDir "main.exe"
if (-not (Test-Path $exe)) {
    throw "missing $exe -- run 'cjpm build -g' first (probes are debug-only)"
}
$log = Join-Path $env:TEMP "seline_read_debug.log"

# 只清理"自己这个 exe 的陈旧实例"（>5 分钟），绝不 Post-Process 杀掉用户正在用的实例。
# 之前这里写的是 `Get-Process main | Stop-Process -Force`：并行跑多个脚本/后台 job 时，
# 会互相把对方刚启动的进程杀掉 —— 表现为"应用莫名以 exit -1 退出、无 stderr、无崩溃日志"
# （实测 Stop-Process -Force 的 ExitCode 就是 -1），白追了很久的"启动崩溃"。
function Clear-StaleInstances() {
    $now = Get-Date
    foreach ($proc in @(Get-Process main -ErrorAction SilentlyContinue)) {
        try {
            if ($proc.Path -ne $exe) { continue }
            if (($now - $proc.StartTime).TotalMinutes -lt 5) { continue }
            Write-Host ("cleanup stale instance pid=" + $proc.Id)
            Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        } catch {
        }
    }
}

function Measure-Run([string]$target) {
    Clear-StaleInstances
    Start-Sleep -Milliseconds 600
    Remove-Item $log -ErrorAction SilentlyContinue

    $env:SELINE_READ_SCROLL_PERF_TARGET = $target
    $env:SELINE_READ_SCROLL_PERF = "$Steps"
    # 每个 target 需要的种子数据（否则内容撑不满一屏 → 根本滚不动，量出来是静止页）
    $seeds = @{
        downloads      = @{ SELINE_READ_DOWNLOADS_SEED = "63" }
        booklistdetail = @{ SELINE_READ_BOOKLIST_BOOKS = "40" }
        # 账号页：种两个账号把它撑高，否则内容一屏放得下、根本滚不动
        # 账号页：种两个账号 + 备注 + 24 条"网站下载记录"（后者原来靠网络，锁定后要有假数据撑高）
        account        = @{ SELINE_READ_ACCOUNT_NOTE = "1"
                            SELINE_READ_SERVER_DOWNLOADS_SEED = "24" }
    }
    if ($seeds.ContainsKey($target)) {
        foreach ($k in $seeds[$target].Keys) { Set-Item -Path ("env:" + $k) -Value $seeds[$target][$k] }
    }
    # 显式指定 tab：不能依赖"上次退出时记的 tab"。
    # 其它脚本（如 seed_audit）跑完会把 config 的 lastTab 改成别的页，导致这里
    # 以为在量 home、实际打开的是 account（实测出现过 WRONG PAGE (saw account)）。
    $tabs = @{
        home = 0; search = 0; favorites = 1; booklists = 2; detail = 0
        downloads = 3; settings = 4; account = 5; booklistdetail = 0
    }
    $tab = 0
    if ($tabs.ContainsKey($target)) { $tab = $tabs[$target] }
    $proc = Start-Process -FilePath $exe -WorkingDirectory $repo `
        -ArgumentList @("--window=1280x820", "--perf", "--settle=900", "--tab=$tab") `
        -PassThru -WindowStyle Hidden
    Start-Sleep -Seconds $Seconds
    if (-not $proc.HasExited) { $proc.Kill() }

    Remove-Item Env:SELINE_READ_SCROLL_PERF_TARGET -ErrorAction SilentlyContinue
    Remove-Item Env:SELINE_READ_SCROLL_PERF -ErrorAction SilentlyContinue
    foreach ($k in @("SELINE_READ_DOWNLOADS_SEED", "SELINE_READ_BOOKLIST_BOOKS",
        "SELINE_READ_ACCOUNT_NOTE", "SELINE_READ_SERVER_DOWNLOADS_SEED")) {
        Remove-Item -Path ("env:" + $k) -ErrorAction SilentlyContinue
    }

    # Parse line by line into objects -- never into flat arrays (trap 2 above).
    $rows = [System.Collections.Generic.List[object]]::new()
    $pagesSeen = @{}
    $scrollMax = 0
    foreach ($line in (Get-Content $log -ErrorAction SilentlyContinue)) {
        # F 行后面还跟着 gcc=/gct=（第 3 轮加的）；只锚定开头，别要求"整行只有两个数字"
        if ($line -match '^F (\d+) (\d+)') {
            $rows.Add([pscustomobject]@{ tick = [int]$Matches[1]; ms = [int]$Matches[2] })
        }
        # 自检用：真正被量的那一页是哪个、有没有真的滚动。
        # 只信 ms 数字是不够的 —— 静止页也是 17ms，量它等于没量。
        if ($line -like "FRAME *") {
            if ($line -match "page=(\S+)") { $pagesSeen[$Matches[1]] = 1 }
            if ($line -match " scroll=(\d+)") {
                if ([int]$Matches[1] -gt $scrollMax) { $scrollMax = [int]$Matches[1] }
            }
        }
    }
    $pageList = @($pagesSeen.Keys | Sort-Object)
    if ($rows.Count -lt 100) {
        return [pscustomobject]@{ Page = $target; Samples = 0; Median = 0; P90 = 0; Slow = 0;
            PagesSeen = $pageList; Scrolled = $false }
    }

    $win = @($rows | Where-Object { $_.tick -ge $WindowFrom -and $_.tick -le $WindowTo } |
        ForEach-Object { $_.ms } | Sort-Object)
    if ($win.Count -lt 20) {
        return [pscustomobject]@{ Page = $target; Samples = $win.Count; Median = 0; P90 = 0; Slow = 0;
            PagesSeen = $pageList; Scrolled = ($scrollMax -gt 0) }
    }
    return [pscustomobject]@{
        Page      = $target
        Samples   = $win.Count
        Median    = $win[[int]($win.Count / 2)]
        P90       = $win[[int]($win.Count * 0.9)]
        Slow      = @($win | Where-Object { $_ -gt $SlowMs }).Count
        PagesSeen = $pageList
        Scrolled  = ($scrollMax -gt 0)
    }
}

# 包一层重试：实测偶尔某一页会"探针没触发/没采到样本"（0 samples），
# 重跑一次几乎都能拿到 —— 不要把工具偶发失败当成性能回归。
function Measure-One([string]$target) {
    $result = Measure-Run $target
    # 样本够 + 真的滚了才算有效；"没滚"多半是探针和窗口创建的竞争，重跑一次
    if ($result.Samples -ge 20 -and $result.Scrolled) { return $result }
    Write-Host ("  retry: " + $target + " (samples=" + $result.Samples +
        ", scrolled=" + $result.Scrolled + ")")
    $second = Measure-Run $target
    if ($second.Samples -ge 20 -and $second.Scrolled) { return $second }
    $second
}

# 目标名 -> 诊断 FRAME 行里的 page= 名。自检用：量的到底是不是这一页。
$expectedPage = @{
    home = "home"; search = "search"; favorites = "favorites"; booklists = "booklists"
    detail = "detail"; downloads = "downloads"; settings = "settings"; account = "account"
    booklistdetail = "booklist-detail"
}

Write-Host "scroll perf (debug + --perf, window tick $WindowFrom..$WindowTo, slow > ${SlowMs}ms)"
Write-Host ("{0,-16} {1,8} {2,9} {3,8} {4,8}  {5}" -f "page", "samples", "median", "p90", "slow", "state")
$bad = 0
foreach ($t in $Targets) {
    $r = Measure-One $t
    $want = If ($expectedPage.ContainsKey($t)) { $expectedPage[$t] } Else { $t }
    $seen = If ($r.PagesSeen -and $r.PagesSeen.Count -gt 0) { $r.PagesSeen -join "+" } Else { "?" }
    $rightPage = ($r.PagesSeen -contains $want)
    if ($r.Samples -eq 0) {
        Write-Host ("{0,-16} {1,8}  (not enough samples -- check the probe fired)" -f $r.Page, $r.Samples)
        $bad += 1
        continue
    }
    $stateText = If (-not $rightPage) {
        "WRONG PAGE (saw $seen, want $want)"
    } ElseIf (-not $r.Scrolled) {
        "NOT SCROLLED"
    } Else {
        "ok ($seen, scrolled)"
    }
    Write-Host ("{0,-16} {1,8} {2,7}ms {3,6}ms {4,8}  {5}" -f $r.Page, $r.Samples, $r.Median,
        $r.P90, $r.Slow, $stateText)
    # 自检不过 = 这次测量没有意义：不拿它的数字判断性能
    if (-not $rightPage -or -not $r.Scrolled) { $bad += 1; continue }
    if ($r.Median -gt 25 -or $r.Slow -gt 10) { $bad += 1 }
}
Write-Host ""
if ($bad -eq 0) {
    Write-Host "OK: every page was really open + scrolled, and near vsync with few slow frames."
} else {
    Write-Host "WARN: $bad page(s) need attention (wrong page / not scrolled / median > 25ms / slow > 10)."
}
