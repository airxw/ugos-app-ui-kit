# =============================================================================
# ui-check.ps1 —— UI 规范静态检查（门禁）
#
# 用法：
#   .\scripts\ui-check.ps1                                  # 只查共享层
#   .\scripts\ui-check.ps1 -Www .\myapp\rootfs_common\www   # 追加逐应用检查
#   .\scripts\ui-check.ps1 -Www <目录> -Strict -Shots        # 警告计失败，并查截图时效
#
# errors 阻断（exit 1）；warnings 只报告（-Strict 下计失败）。
# 规则编号见 docs/31-UI设计规范.md §0.1、§11。检查只覆盖能静态判定的条目，
# 语义元素、aria-live、媒体字幕、长列表性能等仍按规范人工验收。
# =============================================================================
[CmdletBinding()]
param(
    [string[]]$Www = @(),
    [switch]$Strict,
    [switch]$Shots
)

$ErrorActionPreference = 'Stop'
$workspace = Split-Path $PSScriptRoot -Parent
$sharedDir = Join-Path $workspace 'shared\ui'
$errors = New-Object System.Collections.Generic.List[string]
$warnings = New-Object System.Collections.Generic.List[string]

function Add-Error([string]$msg) { $script:errors.Add($msg) }
function Add-Warning([string]$msg) { $script:warnings.Add($msg) }
function Read-Text([string]$path) { return [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) }
function Rel([string]$path) { return $path.Replace($workspace + '\', '').Replace('\', '/') }

# ---------------------------------------------------------------- 收集应用文件
# -Www 指向应用的 www 目录；多个目录分别检查，标签取目录名（以 www 结尾时取上级）。
$appsFound = @()
foreach ($w in $Www) {
    if (-not (Test-Path $w)) { throw "找不到 www 目录：$w" }
    $full = (Resolve-Path -LiteralPath $w).Path.TrimEnd('\')
    $leaf = Split-Path $full -Leaf
    if ($leaf -ieq 'www') {
        $up = Split-Path $full -Parent
        $label = if ((Split-Path $up -Leaf) -ieq 'rootfs_common') { Split-Path (Split-Path $up -Parent) -Leaf } else { Split-Path $up -Leaf }
    } else { $label = $leaf }
    $appsFound += , @($label, $full)
}

# ---------------------------------------------------------------- 1. 同步检查
# 只对已给出的应用目录比较副本；未给 -Www 时跳过（共享层自身没有副本需要同步）。
$syncScript = Join-Path $PSScriptRoot 'sync-ui.ps1'
foreach ($entry in $appsFound) {
    $syncOutput = & $syncScript -Target $entry[1] -Check *>&1
    if (($syncOutput -join "`n") -match '校验失败') {
        Add-Error ("{0}：shared/ui 与应用内副本不一致（运行 .\scripts\sync-ui.ps1 -Target {1}）" -f $entry[0], $entry[1])
        $syncOutput | Where-Object { $_ -match 'MISSING|STALE' } | ForEach-Object { Write-Host ("  " + $_) -ForegroundColor Yellow }
    }
}

$fontAllowed = @(11, 12, 13, 14, 16, 20, 24, 32)
$radiusAllowed = @(0, 1, 2, 6, 8, 12, 999)

function Get-CssTokens([string]$text) {
    $map = @{}
    foreach ($m in [regex]::Matches($text, '(--[A-Za-z0-9-]+)\s*:\s*([^;]+);')) {
        $map[$m.Groups[1].Value] = $m.Groups[2].Value.Trim()
    }
    return $map
}

function Get-Luminance([string]$hex) {
    $h = $hex.TrimStart('#')
    if ($h.Length -eq 3) { $h = '' + $h[0] + $h[0] + $h[1] + $h[1] + $h[2] + $h[2] }
    $v = @()
    for ($i = 0; $i -lt 6; $i += 2) {
        $c = [Convert]::ToInt32($h.Substring($i, 2), 16) / 255
        if ($c -le 0.03928) { $v += ($c / 12.92) } else { $v += [math]::Pow((($c + 0.055) / 1.055), 2.4) }
    }
    return 0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2]
}
function Get-Contrast([string]$a, [string]$b) {
    $l1 = Get-Luminance $a; $l2 = Get-Luminance $b
    $hi = [math]::Max($l1, $l2); $lo = [math]::Min($l1, $l2)
    return [math]::Round(($hi + 0.05) / ($lo + 0.05), 2)
}

# ---------------------------------------------------------------- 2. token 文件
$tokensText = Read-Text (Join-Path $sharedDir 'tokens.css')
$rootBlock = [regex]::Match($tokensText, '(?s):root\s*\{(.*?)\}').Groups[1].Value
$darkMatch = [regex]::Match($tokensText, '(?s)html\[data-theme="dark"\]\s*\{(.*?)\}')
$darkBlock = $darkMatch.Groups[1].Value
$lightTokens = Get-CssTokens $rootBlock
$darkTokens = Get-CssTokens $darkBlock

# 2.0 结构 / 版本 / 层级 / 断点 / 深色同步
$requiredTokens = @(
    '--line-strong', '--info', '--focus-ring', '--switch-off',
    '--leading-display', '--leading-page', '--leading-section', '--leading-body', '--leading-badge', '--leading-control',
    '--weight-regular', '--weight-medium', '--weight-semibold',
    '--hit-min', '--row-h-comfy', '--row-h-compact', '--page-pad-wide', '--page-pad-mid', '--page-pad-narrow',
    '--dialog-sm', '--dialog-md', '--dialog-lg', '--drawer-w', '--toast-max', '--badge-h', '--progress-h', '--kv-label-w',
    '--icon-xs', '--icon-sm', '--icon-md', '--icon-lg', '--bp-narrow', '--bp-wide', '--space-1-5', '--radius-circle'
)
foreach ($t in $requiredTokens) {
    if (-not $lightTokens.ContainsKey($t)) { Add-Error "tokens.css 缺少 $t（规范 §3）" }
}
if ($lightTokens['--info'] -ne 'var(--accent-text)') { Add-Error "tokens.css --info 必须为 var(--accent-text)，当前为 $($lightTokens['--info'])" }
if ($lightTokens['--bp-narrow'] -ne '760px') { Add-Error "tokens.css --bp-narrow 必须为 760px" }
if ($lightTokens['--bp-wide'] -ne '1100px') { Add-Error "tokens.css --bp-wide 必须为 1100px" }

function To-IntToken([string]$value) {
    $m = [regex]::Match([string]$value, '^\d+$')
    if ($m.Success) { return [int]$m.Value }
    return -1
}
$zToast = To-IntToken $lightTokens['--z-toast']
$zModal = To-IntToken $lightTokens['--z-modal']
if ($zToast -lt 0 -or $zModal -lt 0) { Add-Error 'tokens.css 缺少可解析的 --z-toast / --z-modal' }
elseif ($zToast -ge $zModal) { Add-Error ("tokens.css --z-toast({0}) 必须低于 --z-modal({1})，否则 toast 会盖住弹窗主操作" -f $zToast, $zModal) }

$darkMediaMatch = [regex]::Match($tokensText, '(?s)@media\s*\(prefers-color-scheme:\s*dark\)\s*\{\s*:root:not\(\[data-theme="light"\]\)\s*\{(.*?)\}\s*\}')
$darkMediaTokens = Get-CssTokens $darkMediaMatch.Groups[1].Value
if ($darkMediaTokens.Count -eq 0) { Add-Error 'tokens.css 未找到跟随系统的深色变量块' }
else {
    $darkKeys = @($darkTokens.Keys) + @($darkMediaTokens.Keys) | Sort-Object -Unique
    foreach ($k in $darkKeys) {
        if (-not $darkTokens.ContainsKey($k) -or -not $darkMediaTokens.ContainsKey($k)) {
            Add-Error "tokens.css 深色两块不同步：$k 只出现在其中一块"
        } elseif ($darkTokens[$k] -ne $darkMediaTokens[$k]) {
            Add-Error "tokens.css 深色两块不同步：$k = $($darkTokens[$k]) / $($darkMediaTokens[$k])"
        }
    }
}

$componentsText = Read-Text (Join-Path $sharedDir 'components.css')
# 卡片标题固定 16/600，不升级成第二层页面标题（C-03-09）
if ($componentsText -notmatch '(?s)\.ui-card__head>h2[^{}]*\{[^{}]*font-size\s*:\s*var\(--text-card\)') {
    Add-Error 'components.css：.ui-card__head>h2 必须使用 --text-card（C-03-09，卡片标题 16）'
}
$mediaWidths = @([regex]::Matches($componentsText, '@media\s*\(max-width:\s*(\d+)px\)') | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object -Unique)
foreach ($w in $mediaWidths) {
    if ($w -notin @(760, 1100)) { Add-Error "components.css 使用未登记断点 ${w}px（只允许 760 / 1100）" }
}
foreach ($m in [regex]::Matches($componentsText, '#[0-9a-fA-F]{3,8}\b')) {
    Add-Error ("components.css 出现硬编码颜色 {0}，请改用 token" -f $m.Value)
}
foreach ($m in [regex]::Matches($componentsText, '\b(rgba?|hsla?)\(')) {
    Add-Error ("components.css 出现 {0}()，请改用 token" -f $m.Groups[1].Value)
}

# 共享组件层同样受 C-03-01 与 §3.1 约束：行高/字重/字号/圆角不得写字面量
foreach ($m in [regex]::Matches($componentsText, 'line-height\s*:\s*([0-9.]+)(?![a-z%])')) {
    if ([double]$m.Groups[1].Value -eq 1) { continue }
    Add-Error ("components.css 行高字面量 {0}：请改用 --leading-*（C-03-01）" -f $m.Groups[1].Value)
}
foreach ($m in [regex]::Matches($componentsText, 'font-weight\s*:\s*([1-9]\d{2})')) {
    Add-Error ("components.css 字重字面量 {0}：请改用 --weight-*（C-03-01）" -f $m.Groups[1].Value)
}
foreach ($m in [regex]::Matches($componentsText, 'font-size\s*:\s*([^;}]+)')) {
    $val = $m.Groups[1].Value.Trim()
    if ($val -match 'var\(|inherit|initial|unset|^(0|[0-9.]+(em|rem|%))$|clamp\(|calc\(') { continue }
    foreach ($px in [regex]::Matches($val, '(\d+(?:\.\d+)?)px')) {
        $n = [double]$px.Groups[1].Value
        if ($fontAllowed -notcontains [int]$n) { Add-Error ("components.css 字号 {0}px 不在阶梯内（C-03-01）" -f $n) }
    }
}
foreach ($m in [regex]::Matches($componentsText, '(?<![-\w])font\s*:\s*([^;}]+)')) {
    $val = $m.Groups[1].Value.Trim()
    if ($val -match 'inherit|var\(') { continue }
    if ($val -match '/\s*([0-9.]+)') { Add-Error ("components.css font 简写行高字面量 {0}：请拆成 --leading-*（C-03-01）" -f $Matches[1]) }
}
foreach ($m in [regex]::Matches($componentsText, 'border-radius\s*:\s*([^;}]+)')) {
    $val = $m.Groups[1].Value.Trim()
    foreach ($px in [regex]::Matches($val, '(\d+(?:\.\d+)?)px')) {
        $n = [double]$px.Groups[1].Value
        if ($radiusAllowed -notcontains [int]$n) { Add-Error ("components.css 圆角 {0}px 不在 0/1/2/6/8/12/999 内" -f $n) }
    }
}
if ($tokensText -notmatch '@media\s*print') {
    Add-Error 'tokens.css 缺少打印浅色令牌块（C-10-01 / C-10-02）'
}

$tokensVersion = [regex]::Match($tokensText, 'version:\s*([0-9]+\.[0-9]+\.[0-9]+)').Groups[1].Value
$docText = Read-Text (Join-Path $workspace 'docs\31-UI设计规范.md')
$docVersion = [regex]::Match($docText, 'v([0-9]+\.[0-9]+\.[0-9]+)\s*·\s*设计基准').Groups[1].Value
$styleguideText = Read-Text (Join-Path $sharedDir 'styleguide.html')
$sgVersion = [regex]::Match($styleguideText, '统一设计系统 v([0-9]+\.[0-9]+\.[0-9]+)').Groups[1].Value
if (-not $tokensVersion -or -not $docVersion -or -not $sgVersion) {
    Add-Error '版本号缺失：tokens.css / docs/31 / styleguide.html 都必须声明版本'
} elseif ($tokensVersion -ne $docVersion -or $tokensVersion -ne $sgVersion) {
    Add-Error ("版本号不一致：tokens={0}、规范={1}、样例={2}" -f $tokensVersion, $docVersion, $sgVersion)
}

if ($styleguideText -match 'ui-btns') { Add-Error 'styleguide.html 使用了未定义的 .ui-btns，应为 .sg-btns' }
if ($styleguideText -match '\d+(\.\d+)?\s+GB\b') { Add-Error 'styleguide.html 出现 1000 进制 GB，应按 C-08-01 改为 GiB' }

# 截图时效：只在 -Shots 下检查。git 检出后文件时间统一为检出时间，mtime 不再能
# 代表拍摄顺序，所以默认不做，供本地维护时对照。
if ($Shots) {
    $shotDirs = @(Get-ChildItem -Path (Join-Path $workspace 'docs') -Directory -Filter 'ui-*' -ErrorAction SilentlyContinue)
    $sharedNewest = Get-ChildItem -Path $sharedDir -Filter '*.css' -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    $appCssAll = @()
    foreach ($entry in $appsFound) {
        $appCssAll += @(Get-ChildItem -Path $entry[1] -Recurse -File -Filter '*.css' | Where-Object { $_.FullName -notmatch '\\css\\ui\\' })
    }
    $appNewest = $appCssAll | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    foreach ($d in $shotDirs) {
        $reference = (@($sharedNewest) + @($appNewest) | Where-Object { $_ } | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
        if (-not $reference) { continue }
        $shotFiles = @(Get-ChildItem -Path $d.FullName -Filter '*.png' -File -ErrorAction SilentlyContinue)
        $stale = @($shotFiles | Where-Object { $_.LastWriteTime -lt $reference.LastWriteTime })
        if ($stale.Count -gt 0) {
            Add-Warning ("{0} 有 {1} 张截图早于当前 UI CSS（{2} 等），需运行 scripts/ui-shots.mjs 重拍后才能作为回归基线" -f $d.Name, $stale.Count, ($stale[0].Name))
        }
    }
}

# 2.1 对比度
$contrastPairs = @(
    @('--text', '--surface', 4.5), @('--text', '--bg', 4.5),
    @('--text-2', '--surface', 4.5), @('--text-2', '--bg', 4.5),
    @('--text-3', '--surface', 4.5),
    @('--accent-text', '--surface', 4.5), @('--accent-text', '--bg', 4.5), @('--accent-text', '--accent-soft', 4.5),
    @('--on-accent', '--accent-fill', 4.5),
    @('--danger-text', '--surface', 4.5), @('--warn-text', '--surface', 4.5),
    @('--success-text', '--surface', 4.5),
    @('--line-strong', '--surface', 3), @('--focus-ring', '--surface', 3)
)
foreach ($theme in @(@('亮色', $lightTokens), @('深色', $darkTokens))) {
    $name = $theme[0]; $map = $theme[1]
    foreach ($p in $contrastPairs) {
        $fg = $map[$p[0]]; $bg = $map[$p[1]]; $min = $p[2]
        if (-not $fg -or -not $bg) { Add-Error "tokens.css 缺少 $($p[0]) 或 $($p[1])（$name）"; continue }
        if ($fg -notmatch '^#[0-9a-fA-F]{6}$' -or $bg -notmatch '^#[0-9a-fA-F]{6}$') { continue }
        $ratio = Get-Contrast $fg $bg
        if ($ratio -lt $min) { Add-Error ("tokens.css {0}：{1} / {2} = {3}:1，低于 {4}:1" -f $name, $p[0], $p[1], $ratio, $min) }
    }
    for ($i = 1; $i -le 8; $i++) {
        $c = $map["--chart-$i"]
        if ($c -and $c -match '^#[0-9a-fA-F]{6}$') {
            $ratio = Get-Contrast $c $map['--surface']
            if ($ratio -lt 3) { Add-Error ("tokens.css {0}：--chart-{1} 对 --surface = {2}:1，低于 3:1" -f $name, $i, $ratio) }
        }
    }
}

# 2.2 palette.json 与 tokens 一致
$palettePath = Join-Path $sharedDir 'palette.json'
if (Test-Path $palettePath) {
    $palette = (Get-Content -LiteralPath $palettePath -Raw -Encoding UTF8) | ConvertFrom-Json
    foreach ($theme in @(@('light', $lightTokens), @('dark', $darkTokens))) {
        $jsonName = $theme[0]; $map = $theme[1]
        foreach ($k in @('chart-1', 'chart-2', 'chart-3', 'chart-4', 'chart-5', 'chart-6', 'chart-7', 'chart-8')) {
            $jsonVal = $palette.$jsonName.$k
            $tokenVal = $map["--$k"]
            if ($jsonVal -and $tokenVal -and ($jsonVal.ToLower() -ne $tokenVal.ToLower())) {
                Add-Error ("palette.json {0}.{1}={2} 与 tokens.css --{1}={3} 不一致" -f $jsonName, $k, $jsonVal, $tokenVal)
            }
        }
    }
    if ($palette.fallback -ne 'chart-7') { Add-Error 'palette.json fallback 必须为 chart-7（未映射类型回退中性色）' }
    if ($palette.types.folder -ne 'chart-7') { Add-Error 'palette.json types.folder 必须为 chart-7（目录/容器不是文件类型）' }
    if ($palette.types.folder -eq $palette.types.video) { Add-Error '目录与视频不能共用同一分类色' }
} else {
    Add-Error '缺少 shared/ui/palette.json'
}

# ---------------------------------------------------------------- 3. 逐应用检查
foreach ($entry in $appsFound) {
    $appName = $entry[0]; $www = $entry[1]
    $indexPath = Join-Path $www 'index.html'

    # 3.1 链接顺序
    if (Test-Path $indexPath) {
        $html = Read-Text $indexPath
        $linkHrefs = @([regex]::Matches($html, '<link[^>]+href="([^"]+\.css[^"]*)"') | ForEach-Object { $_.Groups[1].Value })
        $uiOrder = @('tokens.css', 'base.css', 'components.css')
        $lastIdx = -1
        foreach ($f in $uiOrder) {
            $found = -1
            for ($i = 0; $i -lt $linkHrefs.Count; $i++) {
                if ($linkHrefs[$i] -match ("css/ui/" + [regex]::Escape($f))) { $found = $i; break }
            }
            if ($found -lt 0) { Add-Error "${appName}/index.html 缺少 css/ui/$f 链接" }
            elseif ($found -lt $lastIdx) { Add-Error "${appName}/index.html 中 css/ui/$f 顺序错误" }
            else { $lastIdx = $found }
        }
        $appCssIdx = -1
        for ($i = 0; $i -lt $linkHrefs.Count; $i++) {
            if ($linkHrefs[$i] -notmatch 'css/ui/') { $appCssIdx = $i; break }
        }
        if ($appCssIdx -ge 0 -and $lastIdx -gt $appCssIdx) {
            Add-Error "${appName}/index.html 的应用样式必须排在 css/ui/* 之后"
        }
        $scriptSrcs = @([regex]::Matches($html, '<script[^>]+src="([^"]+\.js[^"]*)"') | ForEach-Object { $_.Groups[1].Value })
        $uiJsIdx = -1; $appJsIdx = -1
        for ($i = 0; $i -lt $scriptSrcs.Count; $i++) {
            if ($scriptSrcs[$i] -match 'js/ui\.js') { $uiJsIdx = $i }
            if ($scriptSrcs[$i] -match 'js/(app|hub)\.js') { if ($appJsIdx -lt 0) { $appJsIdx = $i } }
        }
        if ($uiJsIdx -lt 0) { Add-Error "${appName}/index.html 缺少 js/ui.js" }
        elseif ($appJsIdx -ge 0 -and $uiJsIdx -gt $appJsIdx) { Add-Error "${appName}/index.html 中 ui.js 必须在 app.js/hub.js 之前" }

        # 3.2 视口缩放与主题色（C-09-02 / C-10-02）
        $metaTags = @([regex]::Matches($html, '<meta[^>]*>'))
        $viewportTag = $metaTags | Where-Object { $_.Value -match 'name="viewport"' } | Select-Object -First 1
        if (-not $viewportTag) {
            Add-Error "${appName}/index.html 缺少 viewport 声明"
        } else {
            $vc = [regex]::Match($viewportTag.Value, 'content="([^"]*)"').Groups[1].Value
            if ($vc -match 'user-scalable\s*=\s*no') {
                Add-Error "${appName}/index.html 禁止用户缩放（C-09-02）：移除 user-scalable=no"
            }
            $maxScale = [regex]::Match($vc, 'maximum-scale\s*=\s*([0-9.]+)')
            if ($maxScale.Success -and [double]$maxScale.Groups[1].Value -lt 2) {
                Add-Error ("{0}/index.html 的 maximum-scale={1} 限制 200% 放大（C-09-02）" -f $appName, $maxScale.Groups[1].Value)
            }
        }
        $themeColorCount = @($metaTags | Where-Object { $_.Value -match 'name="theme-color"' }).Count
        if ($themeColorCount -lt 2) {
            Add-Error "${appName}/index.html 需要浅色/深色两条 theme-color（C-10-02）"
        }

        # 3.2a 弹层可访问名称（C-06-11）
        foreach ($m in [regex]::Matches($html, '<dialog\b[^>]*>')) {
            if ($m.Value -notmatch 'aria-label(?:ledby)?=') {
                Add-Error ("{0}/index.html 的 <dialog> 缺少 aria-label/aria-labelledby（C-06-11）" -f $appName)
            }
        }

        # 3.2b 表单控件标签（C-06-12）：包裹在 <label> 内或 for 指向同一 id 才算有名称
        $labeledIds = @{}
        foreach ($m in [regex]::Matches($html, '<label\b[^>]*\bfor="([^"]+)"')) { $labeledIds[$m.Groups[1].Value] = $true }
        $htmlWithoutLabels = [regex]::Replace($html, '(?s)<label\b[^>]*>.*?</label>', '')
        foreach ($m in [regex]::Matches($htmlWithoutLabels, '<(?:input|select|textarea)\b[^>]*>')) {
            $tag = $m.Value
            if ($tag -match 'type="(?:hidden|submit|button|reset|image)"') { continue }
            if ($tag -match 'aria-label(?:ledby)?=') { continue }
            $id = [regex]::Match($tag, '\bid="([^"]+)"').Groups[1].Value
            if ($id -and $labeledIds.ContainsKey($id)) { continue }
            $brief = if ($tag.Length -gt 110) { $tag.Substring(0, 110) + '…' } else { $tag }
            Add-Error ("{0}/index.html 表单控件缺少 label/aria-label（C-06-12）：{1}" -f $appName, $brief)
        }

        # 3.2c 标签页语义（C-09-01）
        if ($html -match 'role="tab"') {
            if ($html -notmatch 'role="tablist"') {
                Add-Error "${appName}/index.html 使用 role=tab 但缺少 role=tablist（C-09-01）"
            }
            foreach ($m in [regex]::Matches($html, '<[^>]*role="tab"[^>]*>')) {
                if ($m.Value -notmatch 'aria-selected=') {
                    Add-Error "${appName}/index.html 的 role=tab 缺少 aria-selected（C-09-01）"
                }
            }
        }

        # 3.2d 图片 alt 与尺寸（C-09-04）
        foreach ($m in [regex]::Matches($html, '<img\b[^>]*>')) {
            if ($m.Value -notmatch '\balt=') { Add-Error "${appName}/index.html 的 <img> 缺少 alt（C-09-04）" }
            if ($m.Value -notmatch '\bwidth=' -or $m.Value -notmatch '\bheight=') {
                Add-Error "${appName}/index.html 的 <img> 缺少 width/height（C-09-04）"
            }
        }

        # 3.3 Unicode 图标
        foreach ($m in [regex]::Matches($html, '<button[^>]*>\s*([^\s<]{1,3})\s*</button>')) {
            $txt = $m.Groups[1].Value
            if ($txt -match '[\u25A6\u25CE\u25F7\u21EA\u2318\u2699\u2039\u203A\u00D7\uFF0B]') {
                Add-Error ("{0}/index.html 用 Unicode 字符充当图标：{1}" -f $appName, $txt)
            }
        }
    } else {
        Add-Error "${appName} 缺少 index.html"
    }

    # 3.3 扫描 CSS / HTML / JS
    $files = Get-ChildItem -Path $www -Recurse -File | Where-Object {
        $_.Extension -in @('.css', '.html', '.js') -and
        $_.FullName -notmatch '\\css\\ui\\' -and
        $_.FullName -notmatch '\\vendor\\' -and
        $_.Name -ne 'ui.js'
    }
    foreach ($file in $files) {
        $text = Read-Text $file.FullName
        $rel = Rel $file.FullName

        # 硬编码颜色（theme-color 是宿主窗口色，必须写具体值，单独豁免）
        $colorText = $text
        if ($file.Extension -eq '.html') {
            $colorText = [regex]::Replace($text, '<meta[^>]+name="theme-color"[^>]*>', '')
        }
        foreach ($m in [regex]::Matches($colorText, '#[0-9a-fA-F]{3,8}\b')) {
            $hex = $m.Value
            Add-Error ("{0} 出现硬编码颜色 {1}" -f $rel, $hex)
        }
        foreach ($m in [regex]::Matches($colorText, '\b(rgba?|hsla?)\(')) {
            Add-Error ("{0} 出现 {1}()，请改用 token" -f $rel, $m.Groups[1].Value)
        }

        if ($file.Extension -eq '.css') {
            # z-index 正数字面量（C-03-07：层级只用 --z-* token；局部上下文的 0/1/负值除外）
            foreach ($m in [regex]::Matches($text, 'z-index\s*:\s*(\d+)')) {
                if ([int]$m.Groups[1].Value -gt 1) { Add-Error ("{0} 使用 z-index 字面量 {1}，请改用 --z-* token（C-03-07）" -f $rel, $m.Groups[1].Value) }
            }
            # 焦点替代（C-06-13）：移除 outline 时必须提供 :focus-visible / :focus-within
            if ($text -match 'outline\s*:\s*none') {
                if ($text -notmatch ':focus-visible' -and $text -notmatch ':focus-within') {
                    Add-Error ("{0} 使用 outline:none 但缺少 :focus-visible/:focus-within 焦点替代（C-06-13）" -f $rel)
                }
            }
            # 宽度断点白名单（C-03-05：760/1100 基线，存量例外已登记 docs/31 §4.2）
            foreach ($m in [regex]::Matches($text, '@media[^{]*\((?:min|max)-width\s*:\s*(\d+)px\)')) {
                $bp = [int]$m.Groups[1].Value
                if ($bp -notin 420, 640, 760, 761, 900, 901, 1000, 1099, 1100, 1280) {
                    Add-Warning ("{0} 宽度断点 {1}px 未登记：760/1100 为基线，新增须修订 docs/31 §4.2 并同步白名单" -f $rel, $bp)
                }
            }
            # 行高/字重字面量（C-03-01：用 --leading-*/--weight-* 三元组；存量收敛）
            foreach ($m in [regex]::Matches($text, 'line-height\s*:\s*([0-9.]+)(?![a-z%])')) {
                if ([double]$m.Groups[1].Value -eq 1) { continue }
                Add-Warning ("{0} 行高字面量 {1}：请改用 --leading-*（C-03-01）" -f $rel, $m.Groups[1].Value)
            }
            foreach ($m in [regex]::Matches($text, 'line-height\s*:\s*([0-9.]+)px')) {
                Add-Warning ("{0} 行高像素值 {1}px：请改用 --leading-* 或尺寸 token（C-03-01）" -f $rel, $m.Groups[1].Value)
            }
            foreach ($m in [regex]::Matches($text, 'font-weight\s*:\s*([1-9]\d{2})')) {
                Add-Warning ("{0} 字重字面量 {1}：请改用 --weight-*（C-03-01）" -f $rel, $m.Groups[1].Value)
            }
            # 字号
            foreach ($m in [regex]::Matches($text, 'font-size\s*:\s*([^;}]+)')) {
                $val = $m.Groups[1].Value.Trim()
                if ($val -match 'var\(|inherit|initial|unset|^(0|[0-9.]+(em|rem|%))$|clamp\(|calc\(') { continue }
                foreach ($px in [regex]::Matches($val, '(\d+(?:\.\d+)?)px')) {
                    $n = [double]$px.Groups[1].Value
                    if ($fontAllowed -notcontains [int]$n) { Add-Error ("{0} 字号 {1}px 不在阶梯内：{2}" -f $rel, $n, $val) }
                }
            }
            # font 简写
            foreach ($m in [regex]::Matches($text, '(?<![-\w])font\s*:\s*([^;}]+)')) {
                $val = $m.Groups[1].Value.Trim()
                $lh = [regex]::Match($val, '/\s*([0-9.]+)')
                if ($lh.Success -and $val -notmatch 'inherit') {
                    Add-Warning ("{0} font 简写行高字面量 {1}：请拆成 --leading-*（C-03-01）" -f $rel, $lh.Groups[1].Value)
                }
                if ($val -match 'inherit|var\(') { continue }
                $px = [regex]::Match($val, '(\d+(?:\.\d+)?)px')
                if ($px.Success) {
                    $n = [double]$px.Groups[1].Value
                    if ($fontAllowed -notcontains [int]$n) { Add-Error ("{0} font 简写字号 {1}px 不在阶梯内：{2}" -f $rel, $n, $val) }
                }
            }
            # 圆角
            foreach ($m in [regex]::Matches($text, 'border-radius\s*:\s*([^;}]+)')) {
                $val = $m.Groups[1].Value.Trim()
                foreach ($px in [regex]::Matches($val, '(\d+(?:\.\d+)?)px')) {
                    $n = [double]$px.Groups[1].Value
                    if ($radiusAllowed -notcontains [int]$n) { Add-Error ("{0} 圆角 {1}px 不在 6/8/12/999 内：{2}" -f $rel, $n, $val) }
                }
            }
            # 间距（只报告，不阻断）
            foreach ($m in [regex]::Matches($text, '(?<![-\w])(padding|margin|gap|padding-top|padding-right|padding-bottom|padding-left|margin-top|margin-right|margin-bottom|margin-left)\s*:\s*([^;}]+)')) {
                $val = $m.Groups[2].Value.Trim()
                if ($val -match 'var\(|calc\(|auto|inherit|0$') { continue }
                foreach ($px in [regex]::Matches($val, '(\d+(?:\.\d+)?)px')) {
                    $n = [int][double]$px.Groups[1].Value
                    if ($n -notin @(0, 1, 2, 6) -and ($n % 4) -ne 0) {
                        Add-Warning ("{0} 间距 {1}px 不在 4px 网格：{2}" -f $rel, $n, $val)
                    }
                }
            }
            # 工具行：优先单行；放不下时按 C-06-09 整组切两行，不再一律阻断
            foreach ($m in [regex]::Matches($text, '\.([\w-]*(?:toolbar|logbar)[\w-]*)[^{}]*\{[^{}]*flex-wrap\s*:\s*wrap')) {
                Add-Warning ("{0} 工具行 .{1} 使用 flex-wrap:wrap：确认已按 C-06-09 整组两行布局，未出现孤立控件或按钮折行" -f $rel, $m.Groups[1].Value)
            }
            # 字段标签始终可见（C-06-10：窄屏只改布局，不隐藏标签）
            foreach ($m in [regex]::Matches($text, '\.ui-field[^{}]*>\s*(?:span|label)[^{}]*\{[^{}]*display\s*:\s*none')) {
                Add-Error ("{0} 隐藏了字段标签，违反 C-06-10（字段标签始终可见）" -f $rel)
            }
            # 选中态文字组合（C-02-02：--accent 在 --accent-soft 上不达 4.5，文字须用 --accent-text）
            foreach ($m in [regex]::Matches($text, '\{[^{}]*\}')) {
                $blk = $m.Value
                if ($blk -match 'var\(--accent-soft\)' -and $blk -match '(?<![-\w])color\s*:\s*var\(--accent\)(?![-\w])') {
                    Add-Error ("{0} 同一规则块内 --accent 文字配 --accent-soft 底（4.27:1），文字应改用 --accent-text（C-02-02）" -f $rel)
                }
            }
            # !important（豁免：reduced-motion 标准块、日志可选中、[hidden]）
            foreach ($m in [regex]::Matches($text, '([^;{}]+):([^;{}]*?)!important')) {
                $decl = ($m.Groups[1].Value + ':' + $m.Groups[2].Value).Trim()
                if ($decl -match 'display\s*:\s*none') { continue }
                if ($decl -match 'user-select\s*:\s*text') { continue }
                if ($decl -match '(?:animation|transition)-duration\s*:\s*\.01ms' -or $decl -match 'scroll-behavior\s*:\s*auto') { continue }
                Add-Warning ("{0} 使用 !important：{1}" -f $rel, $decl)
            }
        }

        # 就地提示图标（C-06-06：图标与文字同时提供，左边框不做唯一线索）
        if ($file.Extension -in @('.js', '.html')) {
            foreach ($line in ($text -split "`n")) {
                if ($line -match 'ui-notice' -and $line -notmatch 'ui-icon|noticeIcon|icon\(|data-icon|className|classList') {
                    Add-Error ("{0} ui-notice 未提供状态图标（C-06-06）" -f $rel)
                }
            }
            # 进度语义（C-09-01）：可视进度必须有 progressbar 角色，或用 aria-hidden 交给相邻文字
            foreach ($m in [regex]::Matches($text, 'class="[^"]*ui-progress[^"]*"')) {
                $start = [Math]::Max(0, $m.Index - 260)
                $len = [Math]::Min(520, $text.Length - $start)
                $snippet = $text.Substring($start, $len)
                if ($snippet -notmatch 'role="progressbar"' -and $snippet -notmatch 'aria-hidden="true"') {
                    Add-Error ("{0} ui-progress 缺少 role=progressbar 或 aria-hidden（C-09-01）" -f $rel)
                }
            }
        }
    }

    # 3.4 未定义的 var()
    $defined = @{}
    foreach ($css in @((Join-Path $sharedDir 'tokens.css'), (Join-Path $sharedDir 'components.css'), (Join-Path $sharedDir 'base.css'))) {
        if (Test-Path $css) { (Get-CssTokens (Read-Text $css)).Keys | ForEach-Object { $defined[$_] = $true } }
    }
    $appCss = Get-ChildItem -Path $www -Recurse -File -Filter *.css | Where-Object { $_.FullName -notmatch '\\css\\ui\\' }
    foreach ($css in $appCss) {
        (Get-CssTokens (Read-Text $css.FullName)).Keys | ForEach-Object { $defined[$_] = $true }
    }
    foreach ($css in $appCss) {
        $text = Read-Text $css.FullName
        foreach ($m in [regex]::Matches($text, 'var\(\s*(--[A-Za-z0-9-]+)\s*\)')) {
            $name = $m.Groups[1].Value
            if (-not $defined.ContainsKey($name)) { Add-Error ("{0} 引用了未定义的 {1}" -f (Rel $css.FullName), $name) }
        }
    }
    if (-not ($appCss | Where-Object { (Read-Text $_.FullName) -match '@media\s*print' })) {
        Add-Warning "${appName} 应用 CSS 缺少 @media print：打印时导航和操作区仍会输出（C-10-02）"
    }
    $aliasPattern = 'var\(--(blue|blue-dark|blue-soft|card|fg|muted|focus|control|radius|font|shadow|ok|err|control-touch)\)'
    $aliasCount = 0
    foreach ($css in $appCss) {
        $aliasCount += ([regex]::Matches((Read-Text $css.FullName), $aliasPattern)).Count
    }
    if ($aliasCount -gt 0) {
        Add-Warning ("{0} 仍使用迁移别名 {1} 处（§11 要求 v1.3.0 前清理）" -f $appName, $aliasCount)
    }
}

# ---------------------------------------------------------------- 汇总
Write-Host ''
Write-Host '== UI 检查 ==' -ForegroundColor Cyan
if ($appsFound.Count -gt 0) {
    Write-Host ("应用：{0}" -f (($appsFound | ForEach-Object { $_[0] }) -join '、'))
} else {
    Write-Host '范围：共享层（未指定 -Www，跳过逐应用检查）'
}

if ($warnings.Count -gt 0) {
    Write-Host ''
    Write-Host ("[警告] {0} 项（基线时效 / 存量收敛）" -f $warnings.Count) -ForegroundColor Yellow
    $warnings | Select-Object -First 8 | ForEach-Object { Write-Host ("  - " + $_) -ForegroundColor Yellow }
    if ($warnings.Count -gt 8) {
        Write-Host ("  … 其余 {0} 项，按文件汇总：" -f ($warnings.Count - 8)) -ForegroundColor Yellow
        $warnings | ForEach-Object { ($_ -split ' ')[0] } | Group-Object | Sort-Object Count -Descending |
            Select-Object -First 6 | ForEach-Object { Write-Host ("    {0}  {1} 项" -f $_.Name, $_.Count) -ForegroundColor DarkYellow }
    }
}

if ($Strict -and $warnings.Count -gt 0) {
    Write-Host ''
    Write-Host 'Strict 模式：存在警告，按失败处理' -ForegroundColor Red
    exit 1
}

if ($errors.Count -gt 0) {
    Write-Host ''
    Write-Host ("[错误] {0} 项" -f $errors.Count) -ForegroundColor Red
    $errors | Select-Object -First 60 | ForEach-Object { Write-Host ("  - " + $_) -ForegroundColor Red }
    if ($errors.Count -gt 60) { Write-Host ("  … 其余 {0} 项省略" -f ($errors.Count - 60)) -ForegroundColor Red }
    exit 1
}

Write-Host ''
Write-Host '检查通过：0 错误' -ForegroundColor Green
exit 0
