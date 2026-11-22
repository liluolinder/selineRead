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
    # 日志是 UTF-8；不显式指定编码时 PS 5.1 会按 ANSI 读，中文变成乱码
    if (Test-Path $log) { Get-Content $log -Raw -Encoding UTF8 } else { "" }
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

    # ------------------------------------------------ 场景 3：失败路径（HTTP 500）
    Write-Host ""
    Write-Host "[3] 下载失败（服务器返回 500）"
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $failUrl = "http://127.0.0.1:$Port/file?size=$Size&status=500"
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$failUrl|$fileName"
        SELINE_READ_DOWNLOAD_DIR = $work
    } -seconds 45
    $failLog = Get-DebugLog
    Add-Check "失败时未产生完整文件" (-not (Test-Path $done)) ""
    Add-Check "失败时没有残留 .tmp" (-not (Test-Path "$done.tmp")) ""
    Add-Check "应用日志记录失败" ($failLog -match "download failed:") "debug log"
    # 错误文案要求"人话"而不是整段 HTML：HTTP 500 时看到的是简短提示
    $failLine = ""
    $m = [regex]::Match($failLog, "download failed: \S+ (.*)")
    if ($m.Success) { $failLine = $m.Groups[1].Value.Trim() }
    Add-Check "失败原因是简短可读文案" ($failLine.Length -gt 0 -and $failLine.Length -lt 120) $failLine

    # ------------------------------------------------ 场景 4：失败后重试成功
    Write-Host ""
    Write-Host "[4] 失败后重试（同一个保存路径）"
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$url|$fileName"
        SELINE_READ_DOWNLOAD_DIR = $work
    } -seconds 60 -until { (Test-Path $done) -and ((Get-Item $done).Length -eq $Size) }
    Add-Check "重试后下载成功且字节正确" (Test-DeterministicFile $done $Size) "$Size bytes"

    # ------------------------------------------------ 场景 5：同名文件已存在时不覆盖
    Write-Host ""
    Write-Host "[5] 文件名冲突时保留原文件（Rename 而不是覆盖）"
    $firstHash = (Get-FileHash $done -Algorithm SHA256).Hash
    # 引擎的 Rename 规则是 "e2e-download(1).bin"（括号前没有空格）
    $renamed = Join-Path $work "e2e-download(1).bin"
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$url|$fileName"
        SELINE_READ_DOWNLOAD_DIR = $work
    } -seconds 60 -until { Test-Path $renamed }
    Add-Check "冲突时新文件被改名（不覆盖）" (Test-Path $renamed) (Split-Path -Leaf $renamed)
    Add-Check "原有文件内容未变" ((Get-FileHash $done -Algorithm SHA256).Hash -eq $firstHash) "sha256 unchanged"
    Add-Check "改名后的文件也完整" (Test-DeterministicFile $renamed $Size) "$Size bytes"

    # ------------------------------------------------ 场景 6：两个下载并发
    Write-Host ""
    Write-Host "[6] 两个下载并发（互不串进度）"
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    Reset-ServerStats
    # 放慢到 100 KB/s（每连接），2 MB 约 10 秒，保证两个任务确实重叠
    $slowA = "http://127.0.0.1:$Port/file?size=$Size&rate=100000"
    $slowB = "http://127.0.0.1:$Port/file?size=$Size&rate=100000&etag=concurrent-b"
    $fileA = Join-Path $work "concurrent-a.bin"
    $fileB = Join-Path $work "concurrent-b.bin"
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$slowA|concurrent-a.bin;$slowB|concurrent-b.bin"
        SELINE_READ_DOWNLOAD_DIR = $work
    } -seconds 90 -until { (Test-Path $fileA) -and (Test-Path $fileB) }
    Add-Check "并发任务 A 完整" (Test-DeterministicFile $fileA $Size) "concurrent-a.bin"
    Add-Check "并发任务 B 完整" (Test-DeterministicFile $fileB $Size) "concurrent-b.bin"
    $concLog = Get-DebugLog
    $completed = ([regex]::Matches($concLog, "download complete:")).Count
    Add-Check "两个任务都记录完成" ($completed -eq 2) "download complete x$completed"
    # 两个任务 ID 不同、各自都有进度：说明进度没有串到同一个 item 上
    $ids = [regex]::Matches($concLog, "test download: task=(\S+)") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
    Add-Check "两个任务 ID 独立" ($ids.Count -eq 2) ($ids -join ",")

    # ------------------------------------------------ 场景 7：并发时停止其中一个
    Write-Host ""
    Write-Host "[7] 并发时停止 A，B 仍要完成；A 的分片要保留"
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    Reset-ServerStats
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$slowA|concurrent-a.bin;$slowB|concurrent-b.bin"
        SELINE_READ_DOWNLOAD_DIR = $work
        SELINE_READ_DOWNLOAD_STOP_MS = "2500"
        SELINE_READ_DOWNLOAD_STOP_INDEX = "0"
    } -seconds 40 -until { (Test-Path $fileB) }
    Add-Check "停掉 A 后 B 仍然完整" (Test-DeterministicFile $fileB $Size) "concurrent-b.bin"
    Add-Check "A 未产生完整文件" (-not (Test-Path $fileA)) ""
    Add-Check "A 的分片被保留（可续传）" (Test-Path "$fileA.tmp") "$fileA.tmp"
    $stopConcLog = Get-DebugLog
    Add-Check "A 的停止没有影响 B 的完成记录" ($stopConcLog -match "download complete:") "debug log"

    # 续传 A：只发剩余字节
    Reset-ServerStats
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$slowA|concurrent-a.bin"
        SELINE_READ_DOWNLOAD_DIR = $work
    } -seconds 90 -until { (Test-Path $fileA) -and ((Get-Item $fileA).Length -eq $Size) }
    $sentA = Get-ServerStat "bytesSent"
    Add-Check "A 续传后完整" (Test-DeterministicFile $fileA $Size) "concurrent-a.bin"
    Add-Check "A 续传只发剩余字节" ($sentA -gt 0 -and $sentA -lt ($Size * 0.95)) "bytesSent=$sentA size=$Size"
    Add-Check "B 没有被重新下载（文件未变）" (Test-DeterministicFile $fileB $Size) "concurrent-b.bin"

    # ------------------------------------------------ 场景 8：网络抖动（中途断连）
    Write-Host ""
    Write-Host "[8] 中途断连（服务器第一次 GET 发到一半就断开）"
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    Reset-ServerStats
    $dropUrl = "http://127.0.0.1:$Port/file?size=$Size&drop_after=524288"
    # 只看"本场景开始之后"的引擎日志：否则会匹配到前面失败场景留下的重试行（假通过）
    $blipEnginePath = "$env:USERPROFILE\.seline-app\SelineRead\download-log.log"
    $blipLogOffset = if (Test-Path $blipEnginePath) { (Get-Item $blipEnginePath).Length } else { 0 }
    Invoke-App -probeEnv @{
        SELINE_READ_DOWNLOAD_URL = "$dropUrl|blip.bin"
        SELINE_READ_DOWNLOAD_DIR = $work
    } -seconds 90 -until { (Test-Path (Join-Path $work "blip.bin")) }
    $blipFile = Join-Path $work "blip.bin"
    Add-Check "断连后自动重试并下载完整" (Test-DeterministicFile $blipFile $Size) "blip.bin"
    $blipLog = Get-DebugLog
    Add-Check "应用日志记录完成" ($blipLog -match "download complete:") "debug log"
    $blipTail = ""
    if (Test-Path $blipEnginePath) {
        $fs = [System.IO.File]::Open($blipEnginePath, [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            [void]$fs.Seek($blipLogOffset, [System.IO.SeekOrigin]::Begin)
            $reader = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)
            $blipTail = $reader.ReadToEnd()
        } finally {
            $fs.Close()
        }
    }
    $retryLine = ""
    $m2 = [regex]::Match($blipTail, "(?m)^[^\n]*准备第[^\n]*")
    if ($m2.Success) { $retryLine = $m2.Value.Trim() }
    Add-Check "引擎日志确认发生过重试（且是本场景）" ($blipTail -match "准备第") $retryLine
    Add-Check "重试原因是连接中断而不是 HTTP 错误" (($blipTail -match "准备第") -and ($blipTail -notmatch "HTTP 500")) "ok"
    $sentBlip = Get-ServerStat "bytesSent"
    Add-Check "只多发了断掉的那部分（未整份重下）" ($sentBlip -lt ($Size * 1.35)) "bytesSent=$sentBlip size=$Size"

    # ------------------------------------------------ 场景 9：用户数据没被污染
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
