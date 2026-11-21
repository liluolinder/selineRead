<#
.SYNOPSIS
    Keep the README "验收探针索引" table in sync with the code.

.DESCRIPTION
    The app has >100 SELINE_READ_* probes, documented in README.md. Prose sections rot
    silently, so the README also carries a generated index table. This script:
      * extracts every probeEnv("...") name from src/*.cj,
      * compares it with the names listed in the README index section,
      * reports missing / stale entries.

    Exit code 0 = in sync, 1 = drift (fix the README or the code).

.EXAMPLE
    pwsh -NoProfile -File scripts\check_probe_docs.ps1
    pwsh -NoProfile -File scripts\check_probe_docs.ps1 -Fix    # 重写索引表
#>
param(
    [switch]$Fix
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$readmePath = Join-Path $repo "README.md"

# 测试夹具（故意用不存在的探针名）不算真的探针
$ignore = @("SELINE_READ_NO_SUCH_PROBE_ENV_XYZ")

$code = [System.Collections.Generic.List[string]]::new()
Get-ChildItem (Join-Path $repo "src") -Filter *.cj | ForEach-Object {
    foreach ($m in [regex]::Matches((Get-Content $_.FullName -Raw), 'probeEnv\("([A-Z0-9_]+)"')) {
        $name = $m.Groups[1].Value
        if ($ignore -notcontains $name) { $code.Add($name) }
    }
}
$codeNames = @($code | Sort-Object -Unique)

function Render-Index([string[]]$names) {
    $out = [System.Collections.Generic.List[string]]::new()
    $out.Add("## 验收探针索引（共 $($names.Count) 个）")
    $out.Add("")
    $out.Add('`probeEnv()` 读的全部环境变量开关（`--perf`/`--shot` 这类命令行参数见「验收开关」小节）。')
    $out.Add('这份清单由 `scripts/check_probe_docs.ps1` 与代码比对，**新增探针忘了写文档会被它挑出来**。')
    $out.Add("")
    $cols = 4
    $rows = [math]::Ceiling($names.Count / $cols)
    $out.Add("| " + ((1..$cols | ForEach-Object { "探针" }) -join " | ") + " |")
    $out.Add("|" + ((1..$cols | ForEach-Object { " --- " }) -join "|") + "|")
    for ($r = 0; $r -lt $rows; $r++) {
        $cells = @()
        for ($c = 0; $c -lt $cols; $c++) {
            $i = $c * $rows + $r
            $cells += if ($i -lt $names.Count) { "``$($names[$i])``" } else { "" }
        }
        $out.Add("| " + ($cells -join " | ") + " |")
    }
    $out.Add("")
    $out -join "`n"
}

# PowerShell 5.1 的 Get-Content 默认按 ANSI 解码：README 是无 BOM 的 UTF-8，
# 直接读会让中文 marker 变乱码、索引段永远匹配不上（踩过），所以显式指定编码。
$utf8 = [System.Text.UTF8Encoding]::new($false)
$text = [System.IO.File]::ReadAllText($readmePath, $utf8)
$marker = "## 验收探针索引（共"
$documented = @()
if ($text.Contains($marker)) {
    $start = $text.IndexOf($marker)
    $nextSection = $text.IndexOf("`n## ", $start + $marker.Length)
    $section = if ($nextSection -ge 0) { $text.Substring($start, $nextSection - $start) } else { $text.Substring($start) }
    $documented = @(# 索引表里的名字不止 SELINE_READ_*（还有 ZLIB_TEST_EMAIL / ZLIB_TEST_PASSWORD）
    [regex]::Matches($section, '`((?:SELINE_READ|ZLIB_TEST)_[A-Z0-9_]+)`') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
}

$missing = @($codeNames | Where-Object { $documented -notcontains $_ })
$stale = @($documented | Where-Object { $codeNames -notcontains $_ })

if ($Fix) {
    $rendered = Render-Index $codeNames
    if ($text.Contains($marker)) {
        $start = $text.IndexOf($marker)
        $nextSection = $text.IndexOf("`n## ", $start + $marker.Length)
        if ($nextSection -ge 0) {
            $text = $text.Substring(0, $start) + $rendered + "`n" + $text.Substring($nextSection + 1)
        } else {
            $text = $text.Substring(0, $start) + $rendered
        }
    } else {
        $anchor = "## 导航`n"
        if (-not $text.Contains($anchor)) { throw "README 里找不到 '## 导航' 锚点，无法插入索引" }
        $text = $text.Replace($anchor, $rendered + "`n" + $anchor)
    }
    # 用无 BOM 的 UTF-8 写回（Set-Content -Encoding utf8 在 PS 5.1 会加 BOM，污染 diff）
    [System.IO.File]::WriteAllText($readmePath, $text, $utf8)
    Write-Host "README 索引已重写：$($codeNames.Count) 个探针"
    exit 0
}

Write-Host "code probes: $($codeNames.Count), README index: $($documented.Count)"
if ($missing.Count -eq 0 -and $stale.Count -eq 0) {
    Write-Host "OK: README 探针索引与代码一致"
    exit 0
}
foreach ($name in $missing) { Write-Host "  missing in README: $name" }
foreach ($name in $stale) { Write-Host "  stale in README:   $name" }
Write-Host "run with -Fix to regenerate the index table"
exit 1
