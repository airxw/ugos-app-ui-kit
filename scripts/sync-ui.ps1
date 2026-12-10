# =============================================================================
# sync-ui.ps1 —— 把 shared/ui 复制到应用目录，或校验副本是否一致
#
# 用法：
#   .\scripts\sync-ui.ps1 -Target .\myapp\rootfs_common\www
#   .\scripts\sync-ui.ps1 -Target .\a\rootfs_common\www,.\b\rootfs_common\www
#   .\scripts\sync-ui.ps1 -Target .\myapp\rootfs_common\www -Check
#
# 目标目录按 UGOS 应用的结构约定处理：CSS 写入 <Target>\css\ui，
# 图标注册表写入 <Target>\js\ui.js。-Check 只比较不写入，不一致时退出码 1。
# =============================================================================
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string[]]$Target,
    [switch]$Check
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$src = Join-Path $root 'shared\ui'
$cssFiles = @('tokens.css', 'base.css', 'components.css')
$jsFile = 'icons.js'

if (-not (Test-Path $src)) { throw "找不到共享源：$src" }
foreach ($f in ($cssFiles + $jsFile)) {
    if (-not (Test-Path (Join-Path $src $f))) { throw "共享源缺少文件：$f" }
}

$fail = 0
$checked = 0

function Compare-File {
    param([string]$Source, [string]$TargetFile, [string]$Label)
    if (-not (Test-Path $TargetFile)) {
        Write-Host ("MISSING  {0}" -f $Label) -ForegroundColor Red
        return $false
    }
    $a = (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash
    $b = (Get-FileHash -LiteralPath $TargetFile -Algorithm SHA256).Hash
    if ($a -ne $b) {
        Write-Host ("STALE    {0}" -f $Label) -ForegroundColor Yellow
        return $false
    }
    Write-Host ("OK       {0}" -f $Label) -ForegroundColor Green
    return $true
}

foreach ($t in $Target) {
    if (-not (Test-Path $t)) { throw "找不到目标目录：$t" }
    $www = (Resolve-Path -LiteralPath $t).Path.TrimEnd('\')
    $name = Split-Path $www -Leaf
    if ($name -ieq 'www') {
        $up = Split-Path $www -Parent
        if ((Split-Path $up -Leaf) -ieq 'rootfs_common') { $name = Split-Path (Split-Path $up -Parent) -Leaf }
        else { $name = Split-Path $up -Leaf }
    }
    $cssDir = Join-Path $www 'css\ui'
    $jsDir = Join-Path $www 'js'

    if ($Check) {
        foreach ($f in $cssFiles) {
            $checked++
            if (-not (Compare-File (Join-Path $src $f) (Join-Path $cssDir $f) "$name/css/ui/$f")) { $fail++ }
        }
        $checked++
        if (-not (Compare-File (Join-Path $src $jsFile) (Join-Path $jsDir 'ui.js') "$name/js/ui.js")) { $fail++ }
        continue
    }

    New-Item -ItemType Directory -Force -Path $cssDir, $jsDir | Out-Null
    foreach ($f in $cssFiles) {
        Copy-Item -LiteralPath (Join-Path $src $f) -Destination (Join-Path $cssDir $f) -Force
        Write-Host ("sync     {0}/css/ui/{1}" -f $name, $f)
    }
    Copy-Item -LiteralPath (Join-Path $src $jsFile) -Destination (Join-Path $jsDir 'ui.js') -Force
    Write-Host ("sync     {0}/js/ui.js" -f $name)
}

if ($Check) {
    Write-Host ''
    if ($fail -gt 0) {
        Write-Host ("校验失败：{0}/{1} 个文件与 shared/ui 不一致，请运行 .\scripts\sync-ui.ps1 -Target <目录>" -f $fail, $checked) -ForegroundColor Red
        exit 1
    }
    Write-Host ("校验通过：{0} 个文件与 shared/ui 一致" -f $checked) -ForegroundColor Green
}
