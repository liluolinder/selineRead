# 应用层下载端到端验收：用本地 Range 服务器跑完整下载 / 停止 / 续传
#
# 为什么要这个脚本：
#   站点侧验证下载会消耗每日配额（10/天），所以"下载进度显示、完成落盘、停止保留分片、
#   重试续传"这些应用层接线一直没法低成本验证。selineDownload 自带本地 Range 服务器
#   （tools/range_server.py），配合 seline_read 的探针：
#     SELINE_READ_DOWNLOAD_URL=<url>|<文件名>
#     SELINE_READ_DOWNLOAD_DIR=<目录>
#     SELINE_READ_DOWNLOAD_STOP_MS=<毫秒>
#   就能在不碰 Z-Library 的前提下走完整应用层路径。
#
# 用法：powershell -NoProfile -ExecutionPolicy Bypass -File scripts\download_e2e.ps1
param(
    [int]$Port = 18771,
    [int]$Size = 2097152,
    [int]$Rate = 300000
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$engine = Join-Path (Split-Path -Parent $repo) "selineDownload"
$serverScript = Join-Path $engine "tools\range_server.py"
$exe = Join-Path $repo "target\debug\bin\main.exe"
$work = Join-Path $env:TEMP "seline-download-e2e"
$failures = New-Object System.Collections.ArrayList

function Add-Check([string]$name, [bool]$ok, [string]$detail) {
    $mark = if ($ok) { "  ok   " } else { "  FAIL " }
    Write-Host ($mark + $name + "  " + $detail)
    if (-not $ok) { [void]$failures.Add($name) }
}

function Get-ServerStat([string]$key) {
    $json = (Invoke-WebRequest -Uri "http://127.0.0.1:$Port/stats" -UseBasicParsing -TimeoutSec 10).Content
    $obj = $json | ConvertFrom-Json
    return [int64]$obj.$key
}

function Reset-ServerStats() {
    try { $null = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/reset" -UseBasicParsing -TimeoutSec 10 } catch { }
}

function Stop-AppInstances() {
    Get-Process main -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -eq $exe } |
        ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 800
}

# 启动一次应用，跑 $seconds 秒（或等到条件满足），然后杀掉
function Invoke-App([hashtable]$probeEnv, [int]$seconds, [scriptblock]$until) {
    Stop-AppInstances
    Remove-Item "$env:TEMP\seline_read_debug.log" -ErrorAction SilentlyContinue
    foreach ($k in $probeEnv.Keys) { Set-Item -Path ("env:" + $k) -Value $probeEnv[$k] }
    $proc = Start-Process -FilePath $exe -WorkingDirectory $repo `
        -ArgumentList @("--window=1280x900", "--perf", "--settle=120000") `
        -PassThru -WindowStyle Hidden
    $deadline = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 300
        if ($null -ne $until -and (& $until)) { break }
        if ($proc.HasExited) { break }
    }
    Stop-AppInstances
    foreach ($k in $probeEnv.Keys) { Remove-Item -Path ("env:" + $k) -ErrorAction SilentlyContinue }
}

function Get-DebugLog() {
    $log = "$env:TEMP\seline_read_debug.log"
    if (Test-Path $log) { Get-Content $log -Raw } else { "" }
}

function Test-DeterministicFile([string]$path, [int64]$size) {
    if (-not (Test-Path $path)) { return $false }
    if ((Get-Item $path).Length -ne $size) { return $false }
    $tmp = Join-Path $env:TEMP "seline-e2e-verify.py"
    $pyCode = @"
import sys
size = int(sys.argv[1])
data = open(sys.argv[2], "rb").read()
if len(data) != size:
    print("size mismatch"); sys.exit(1)
for i in range(0, len(data), 65536):
    chunk = data[i:i+65536]
    for j, b in enumerate(chunk):
        if b != ((i + j) * 31 + 7) % 256:
            print("byte mismatch at", i + j); sys.exit(1)
print("ok")
"@
    [System.IO.File]::WriteAllText($tmp, $pyCode)
    $out = & python $tmp "$size" "$path" 2>&1 | Out-String
    return ($out.Trim() -eq "ok")
}

# ---------------------------------------------------------------- 前置检查
if (-not (Get-Command python -ErrorAction SilentlyContinue)) { throw "需要 python 3" }
if (-not (Test-Path $serverScript)) { throw "找不到 $serverScript" }
if (-not (Test-Path $exe)) { throw "找不到 $exe（先 cjpm build -g）" }
foreach ($dll in @("SDL3.dll", "SDL3_ttf.dll")) {
    $src = Join-Path (Split-Path -Parent $repo) "chui\sdl\.sdl3\$dll"
    if (Test-Path $src) { Copy-Item $src (Join-Path $repo "target\debug\bin\$dll") -Force }
}

# 用户 downloads.json 快照：探针跑完不能污染
$userDownloads = "$env:USERPROFILE\.seline-app\SelineRead\downloads.json"
$before = if (Test-Path $userDownloads) { (Get-FileHash $userDownloads -Algorithm SHA256).Hash } else { "absent" }

$server = Start-Process -FilePath (Get-Command python).Source `
    -ArgumentList @($serverScript, "$Port") -PassThru -WindowStyle Hidden `
    -RedirectStandardOutput (Join-Path $env:TEMP "seline-e2e-server.log") `
    -RedirectStandardError (Join-Path $env:TEMP "seline-e2e-server.err.log")
try {
    $ready = $false
    for ($i = 0; $i -lt 50; $i++) {
        Start-Sleep -Milliseconds 200
        try {
            $null = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/health" -UseBasicParsing -TimeoutSec 2
            $ready = $true
            break
        } catch { }
    }
    if (-not $ready) { throw "Range 服务器没起来（端口 $Port）" }
    Write-Host ("range server: http://127.0.0.1:$Port  size=$Size rate=$Rate")

    $url = "http://127.0.0.1:$Port/file?size=$Size&rate=$Rate"
    $fileName = "e2e-download.bin"

    # ------------------------------------------------ 场景 1：完整下载
    Write-Host ""
    Write-Host "[1] 完整下载"
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    Reset-ServerStats
    $done = Join-Path $work $fileName
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$url|$fileName"
        SELINE_READ_DOWNLOAD_DIR = $work
    } -seconds 60 -until { (Test-Path $done) -and ((Get-Item $done).Length -eq $Size) }
    $log = Get-DebugLog
    Add-Check "下载完成落盘" (Test-Path $done) $done
    Add-Check "文件大小正确" ((Test-Path $done) -and ((Get-Item $done).Length -eq $Size)) "$Size bytes"
    Add-Check "字节内容逐字节正确" (Test-DeterministicFile $done $Size) "确定性序列 (i*31+7)&0xFF"
    Add-Check "应用日志记录完成" ($log -match "download complete:") "debug log"
    Add-Check "完成后 .tmp 续存点已清理" (-not (Test-Path "$done.tmp")) ""

    # ------------------------------------------------ 场景 2：停止 → 保留分片 → 重启续传
    Write-Host ""
    Write-Host "[2] 停止后重启续传"
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    Reset-ServerStats
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$url|$fileName"
        SELINE_READ_DOWNLOAD_DIR = $work
        SELINE_READ_DOWNLOAD_STOP_MS = "2500"
    } -seconds 12
    $tmpDir = "$done.tmp"
    $stateFile = Join-Path $tmpDir "state.json"
    # state.json 里没有"总进度"字段：分片数组的 done 之和才是已下载字节
    $partialBytes = if (Test-Path $stateFile) {
        try {
            $obj = Get-Content $stateFile -Raw | ConvertFrom-Json
            [int64](($obj.segments | Measure-Object -Property done -Sum).Sum)
        } catch { 0 }
    } else { 0 }
    Add-Check "停止后保留 .tmp 续存点" (Test-Path $tmpDir) $tmpDir
    Add-Check "已下载部分字节（0 < partial < size）" ($partialBytes -gt 0 -and $partialBytes -lt $Size) "partial=$partialBytes"
    $stopLog = Get-DebugLog
    Add-Check "本次确实发起了下载" ($stopLog -match "test download:") "debug log"
    Add-Check "停止时未产生完整文件" (-not (Test-Path $done)) ""

    # 重启前清空服务器计数：第二次实际发出的字节数 = 续传证明
    Reset-ServerStats
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$url|$fileName"
        SELINE_READ_DOWNLOAD_DIR = $work
    } -seconds 60 -until { (Test-Path $done) -and ((Get-Item $done).Length -eq $Size) }
    $sent = Get-ServerStat "bytesSent"
    $requests = Get-ServerStat "getRequests"
    Add-Check "续传后文件完整" (Test-DeterministicFile $done $Size) "$Size bytes"
    Add-Check "续传只发剩余字节（未从头重下）" ($sent -lt ($Size * 0.95) -and $sent -gt 0) "bytesSent=$sent size=$Size requests=$requests"
    $engineLog = "$env:USERPROFILE\.seline-app\SelineRead\download-log.log"
    $resumeLine = ""
    if (Test-Path $engineLog) {
        $resumeLine = (Select-String -Path $engineLog -Pattern "检测到可用的续存记录" |
            Select-Object -Last 1).Line
        if ($null -eq $resumeLine) { $resumeLine = "" }
    }
    Add-Check "引擎日志确认走了续存" ($resumeLine -match "检测到可用的续存记录") $resumeLine.Trim()
    Add-Check "续传后 .tmp 已清理" (-not (Test-Path "$tmpDir")) ""

    # ------------------------------------------------ 场景 3：用户数据没被污染
    $after = if (Test-Path $userDownloads) { (Get-FileHash $userDownloads -Algorithm SHA256).Hash } else { "absent" }
    Add-Check "用户 downloads.json 未被改动" ($before -eq $after) "probe writes are guarded"
} finally {
    if (-not $server.HasExited) { Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue }
    Stop-AppInstances
}

Write-Host ""
if ($failures.Count -eq 0) {
    Write-Host "download e2e: ALL PASS"
    exit 0
} else {
    Write-Host ("download e2e: FAILED -> " + ($failures -join ", "))
    exit 1
}
