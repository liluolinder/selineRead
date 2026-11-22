# 本地持久化端到端验收：设置/下载记录"写进去 → 重启读回来"，以及坏文件容错
#
# 为什么需要：用户最在意"我的设置会不会丢""下载记录还在不在"。之前只有单元测试级别的
# 读写断言，没有真的"跑一次应用写盘、再重启读回"。
#
# 安全性：全程备份 config.json / downloads.json，结束后恢复（包括异常路径）。
# 探针只有在 SELINE_READ_ALLOW_CONFIG_WRITE=1 时才允许写 config，平时验收不会污染用户数据。
#
# 用法：powershell -NoProfile -ExecutionPolicy Bypass -File scripts\persistence_e2e.ps1
param()

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $repo "target\debug\bin\main.exe"
$appDir = "$env:USERPROFILE\.seline-app\SelineRead"
$cfg = Join-Path $appDir "config.json"
$dl = Join-Path $appDir "downloads.json"
$log = Join-Path $env:TEMP "seline_read_debug.log"
$work = Join-Path $env:TEMP "seline-persist"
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
    Start-Sleep -Milliseconds 900
}

function Invoke-App([hashtable]$probeEnv, [int]$seconds, [string]$shotPath = "", [string]$extra = "") {
    Stop-AppInstances
    Remove-Item $log -ErrorAction SilentlyContinue
    foreach ($k in $probeEnv.Keys) { Set-Item -Path ("env:" + $k) -Value $probeEnv[$k] }
    if ($shotPath) { Remove-Item $shotPath -ErrorAction SilentlyContinue }
    # settle 等的是"渲染过的帧"：页面静止后帧数增长慢，900 帧会超过等待上限（实测抓不到图）
    $args = @("--window=1280x900", "--perf", "--settle=400")
    if ($shotPath) { $args += "--shot=$shotPath" }
    if ($extra) { $args += ($extra -split " ") }
    $proc = Start-Process -FilePath $exe -WorkingDirectory $repo -ArgumentList $args -PassThru -WindowStyle Hidden
    $deadline = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 300
        if ($shotPath -and (Test-Path $shotPath)) { break }
        if ($proc.HasExited) { break }
    }
    Stop-AppInstances
    foreach ($k in $probeEnv.Keys) { Remove-Item -Path ("env:" + $k) -ErrorAction SilentlyContinue }
}

function Get-DebugLog() {
    if (Test-Path $log) { Get-Content $log -Raw -Encoding UTF8 } else { "" }
}

if (-not (Test-Path $exe)) { throw "找不到 $exe（先 cjpm build -g）" }
if (-not (Test-Path $work)) { New-Item -ItemType Directory -Force -Path $work | Out-Null }
$hadConfig = Test-Path $cfg
$hadDownloads = Test-Path $dl
if ($hadConfig) { Copy-Item $cfg (Join-Path $work "config.bak") -Force }
if ($hadDownloads) { Copy-Item $dl (Join-Path $work "downloads.bak") -Force }

try {
    # ------------------------------------------------ 阶段 1：写入（种子下载 + 切换主题）
    Write-Host "[1] 写入：种 3 条下载并落盘 + 切换主题（允许探针写 config）"
    Invoke-App -probeEnv @{
        SELINE_READ_ALLOW_CONFIG_WRITE = "1"
        SELINE_READ_DOWNLOADS_SEED = "3"
        SELINE_READ_DOWNLOADS_PERSIST = "1"
        SELINE_READ_TOGGLE_THEME_MS = "1500"
    } -seconds 12

    $cfgAfter = if (Test-Path $cfg) { Get-Content $cfg -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null }
    $dlAfter = if (Test-Path $dl) { Get-Content $dl -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null }
    $themeAfter = if ($null -ne $cfgAfter) { $cfgAfter.display.theme } else { "" }
    $recordCount = if ($null -ne $dlAfter) { @($dlAfter.records).Count } else { -1 }
    Add-Check "下载记录已落盘（3 条）" ($recordCount -eq 3) "records=$recordCount"
    Add-Check "主题已切换并持久化" ($themeAfter -eq "light") "theme=$themeAfter"

    # ------------------------------------------------ 阶段 2：重启读回
    Write-Host ""
    Write-Host "[2] 重启读回：不种数据、不写 config，检查下载页和主题"
    $shotDl = Join-Path $env:TEMP "persist-downloads.png"
    Invoke-App -probeEnv @{} -seconds 15 -shotPath $shotDl -extra "--tab=3"
    $shotSettings = Join-Path $env:TEMP "persist-settings.png"
    Invoke-App -probeEnv @{} -seconds 15 -shotPath $shotSettings -extra "--tab=4"
    $cfgRead = if (Test-Path $cfg) { Get-Content $cfg -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null }
    Add-Check "重启后主题仍是切换后的值" (($null -ne $cfgRead) -and ($cfgRead.display.theme -eq $themeAfter)) "theme=$($cfgRead.display.theme)"
    Add-Check "下载页截图成功" (Test-Path $shotDl) $shotDl
    Add-Check "设置页截图成功" (Test-Path $shotSettings) $shotSettings

    # ------------------------------------------------ 阶段 3：配置损坏容错
    Write-Host ""
    Write-Host "[3] 容错：config.json 写成坏 JSON，应用应能照常启动"
    [System.IO.File]::WriteAllText($cfg, "{ this is not json", [System.Text.Encoding]::UTF8)
    $shotBroken = Join-Path $env:TEMP "persist-broken-config.png"
    Invoke-App -probeEnv @{} -seconds 15 -shotPath $shotBroken -extra "--tab=0"
    $brokenLog = Get-DebugLog
    Add-Check "坏 config 也能启动出画面" (Test-Path $shotBroken) $shotBroken
    Add-Check "日志记录已忽略坏 config" ($brokenLog -match "config.*(not json|ignored|invalid|损坏|解析)") "debug log"

    # ------------------------------------------------ 阶段 4：下载记录损坏容错
    Write-Host ""
    Write-Host "[4] 容错：downloads.json 写成坏 JSON，应用应能照常启动"
    [System.IO.File]::WriteAllText($dl, "{ broken", [System.Text.Encoding]::UTF8)
    $shotBrokenDl = Join-Path $env:TEMP "persist-broken-downloads.png"
    Invoke-App -probeEnv @{} -seconds 15 -shotPath $shotBrokenDl -extra "--tab=3"
    $brokenDlLog = Get-DebugLog
    Add-Check "坏 downloads.json 也能启动出画面" (Test-Path $shotBrokenDl) $shotBrokenDl
    Add-Check "日志记录已忽略坏下载记录" ($brokenDlLog -match "downloads.json not json") "debug log"
} finally {
    # 恢复用户数据（无论成功失败）
    Stop-AppInstances
    if ($hadConfig) { Copy-Item (Join-Path $work "config.bak") $cfg -Force }
    if ($hadDownloads) { Copy-Item (Join-Path $work "downloads.bak") $dl -Force }
    Write-Host ""
    Write-Host "用户 config/downloads 已恢复"
}

if ($failures.Count -eq 0) {
    Write-Host "persistence e2e: ALL PASS"
    exit 0
} else {
    Write-Host ("persistence e2e: FAILED -> " + ($failures -join ", "))
    exit 1
}
