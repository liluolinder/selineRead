# 种子探针稳定性审计：确认 SELINE_READ_* 种下的数据在启动后没被异步加载覆盖
#
# 为什么需要：detail 详情页种子曾用假哈希触发真实请求，失败回调把种子数据覆盖掉，
# 导致"页面内容比视口矮 → 滚不动"，让帧时间测量偶发失效了好几轮。其它种子也可能
# 有同样问题（真实网络/账号数据异步到达后把种子覆盖），这里统一扫一遍。
#
# 做法：每个种子家族跑一次应用，探针在 2.5s 和 8.5s 各记一次快照（SEEDAUDIT early/late），
# 两次快照不一致 = 种子被覆盖，退出码非 0。
#
# 用法：powershell -NoProfile -ExecutionPolicy Bypass -File scripts\seed_audit.ps1
param(
    [int]$Port = 18775
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $repo "target\debug\bin\main.exe"
$log = Join-Path $env:TEMP "seline_read_debug.log"
$failures = New-Object System.Collections.ArrayList

function Add-Check([string]$name, [bool]$ok, [string]$detail) {
    $mark = if ($ok) { "  ok   " } else { "  FAIL " }
    Write-Host ($mark + $name + "  " + $detail)
    if (-not $ok) { [void]$failures.Add($name) }
}

function Stop-AppInstances() {
    Get-Process main -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -eq $exe } |
        ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 800
}

function Invoke-SeedAudit([string]$name, [hashtable]$seedEnv) {
    Stop-AppInstances
    Remove-Item $log -ErrorAction SilentlyContinue
    foreach ($k in $seedEnv.Keys) { Set-Item -Path ("env:" + $k) -Value $seedEnv[$k] }
    Set-Item -Path "env:SELINE_READ_SEED_AUDIT" -Value "1"
    $proc = Start-Process -FilePath $exe -WorkingDirectory $repo `
        -ArgumentList @("--window=1280x900", "--perf", "--settle=120000") `
        -PassThru -WindowStyle Hidden
    Start-Sleep -Seconds 11
    Stop-AppInstances
    foreach ($k in $seedEnv.Keys) { Remove-Item -Path ("env:" + $k) -ErrorAction SilentlyContinue }
    Remove-Item -Path "env:SELINE_READ_SEED_AUDIT" -ErrorAction SilentlyContinue

    $early = ""
    $late = ""
    if (Test-Path $log) {
        foreach ($line in (Get-Content $log -Encoding UTF8)) {
            if ($line -match "SEEDAUDIT label=early (.+)$") { $early = $Matches[1].Trim() }
            if ($line -match "SEEDAUDIT label=late (.+)$") { $late = $Matches[1].Trim() }
        }
    }
    if ($early -eq "" -or $late -eq "") {
        Add-Check $name $false "audit lines missing (early='$early' late='$late')"
        return
    }
    Add-Check $name ($early -eq $late) $(if ($early -eq $late) { $early } else {
        "early: $early`n         late:  $late"
    })
}

if (-not (Test-Path $exe)) { throw "找不到 $exe（先 cjpm build -g）" }

# 审计会启动 7 次应用（会改 config 里的"上次打开的 tab"）：跑完恢复原配置，
# 否则后续 measure_pages 会打开错误的页面（实测出现过 home 量到 account）。
$userConfig = "$env:USERPROFILE\.seline-app\SelineRead\config.json"
$configBackup = "$env:TEMP\seline-seed-audit-config.bak"
$hadConfig = Test-Path $userConfig
if ($hadConfig) { Copy-Item $userConfig $configBackup -Force }

Write-Host "seed audit: 每个种子家族跑 11 秒，比较 2.5s / 8.5s 两次快照"
Write-Host ""

Invoke-SeedAudit "favorites 种子" @{ SELINE_READ_FAVORITES_SEED = "1" }
Invoke-SeedAudit "booklists 种子" @{ SELINE_READ_BOOKLISTS_COUNT = "12" }
Invoke-SeedAudit "detail 评论种子" @{
    SELINE_READ_SCROLL_PERF_TARGET = "detail"; SELINE_READ_SCROLL_PERF = "1"
    SELINE_READ_DETAIL_COMMENTS = "20"
}
Invoke-SeedAudit "long text 种子" @{ SELINE_READ_LONG_TEXT = "1" }
Invoke-SeedAudit "accounts 种子" @{ SELINE_READ_ACCOUNT_NOTE = "1" }
Invoke-SeedAudit "download states 种子" @{ SELINE_READ_DOWNLOAD_STATES = "1" }
Invoke-SeedAudit "empty data 种子" @{ SELINE_READ_EMPTY_DATA = "1" }

if ($hadConfig) { Copy-Item $configBackup $userConfig -Force }

Write-Host ""
if ($failures.Count -eq 0) {
    Write-Host "seed audit: ALL STABLE（种子在两次快照间没有变化）"
    exit 0
} else {
    Write-Host ("seed audit: OVERWRITTEN -> " + ($failures -join ", "))
    exit 1
}
