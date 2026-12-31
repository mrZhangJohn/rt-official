# 零依赖构建脚本（不需要 npm / Node）
# 作用：按「语言 × 页面」渲染静态站，构建期把词典文案写进 HTML，
#       并输出 <html lang> / canonical / hreflang / 语言切换器。
# 用法：pwsh -File .\build.ps1
#       pwsh -File .\build.ps1 -BasePath /rt-official/   # 部署在子路径时用（如 GitHub 项目站）
#       pwsh -File .\build.ps1 -BasePath /                # 默认，绑自有域名时用
#
# 语言与 URL 规则（由 src\data\locales.json 决定，改它不改代码）：
#   en     prefix ""        ->  /index.html          （默认语言，占根路径）
#   zh-CN  prefix "/zh-CN"  ->  /zh-CN/index.html
#   加德语：新建 src\data\i18n\de.json + 在 locales.json 加一行 {"code":"de","prefix":"/de"}

param(
  [string]$OutDir   = "dist",
  [string]$BasePath = "/"
)

$ErrorActionPreference = "Stop"
$root     = $PSScriptRoot
$srcPages = Join-Path $root "src\pages"
$partials = Join-Path $root "src\partials"
$public   = Join-Path $root "public"
$dataDir  = Join-Path $root "src\data"
$i18nDir  = Join-Path $dataDir "i18n"
$dist     = Join-Path $root $OutDir
$siteUrl  = "https://redthundergame.com"

# 规范化部署子路径：保证以 / 开头和结尾（"/" 表示根部署）
if (-not $BasePath.StartsWith("/")) { $BasePath = "/" + $BasePath }
if (-not $BasePath.EndsWith("/"))   { $BasePath = $BasePath + "/" }
$bpPrefix = $BasePath.TrimEnd("/")

# ---- 语言清单 ----
$locales = Get-Content -LiteralPath (Join-Path $dataDir "locales.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$defaultLocale = @($locales | Where-Object { $_.default }) | Select-Object -First 1
if (-not $defaultLocale) { $defaultLocale = $locales[0] }

# ---- 词典：每语言一个文件，缺词条回落默认语言 ----
$baseDict = Get-Content -LiteralPath (Join-Path $i18nDir "$($defaultLocale.code).json") -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable
$dicts = @{}
foreach ($l in $locales) {
  $f = Join-Path $i18nDir "$($l.code).json"
  if (Test-Path -LiteralPath $f) {
    $dicts[$l.code] = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable
  } else {
    $dicts[$l.code] = @{}
    Write-Host ("  ! 语种 {0} 没有词典文件，全部回落 {1}" -f $l.code, $defaultLocale.code) -ForegroundColor Yellow
  }
}

# 取词条：当前语言 -> 默认语言 -> 空
function T([string]$lang, [string]$key) {
  $d = $script:dicts[$lang]
  if ($d -and $d.Contains($key)) {
    $v = $d[$key]
    if ($null -ne $v -and "$v".Trim() -ne "") { return "$v" }
  }
  if ($script:baseDict.Contains($key)) {
    $b = $script:baseDict[$key]
    if ($null -ne $b -and "$b".Trim() -ne "") { return "$b" }
  }
  return $null
}

# HTML 文本转义（避免 & 与 < > 破坏结构；已是实体则不重复转义）
function Esc([string]$s) {
  if ([string]::IsNullOrEmpty($s)) { return "" }
  $s = [regex]::Replace($s, '&(?![a-zA-Z#0-9]{1,8};)', '&amp;')
  $s = $s.Replace('<', '&lt;').Replace('>', '&gt;')
  return $s
}

# 把 data-i18n 元素的文本在构建期替换成词典值（纯文本元素；含内联标签的交给运行时）
function Inject-Text([string]$html, [string]$lang) {
  return [regex]::Replace($html, '<([a-zA-Z][a-zA-Z0-9]*)([^>]*?data-i18n="([^"]+)"[^>]*?)>([^<]*)</\1>', {
      param($m)
      $tag   = $m.Groups[1].Value
      $attrs = $m.Groups[2].Value
      $key   = $m.Groups[3].Value
      $val   = T $lang $key
      if ($null -eq $val) { return $m.Value }
      return "<$tag$attrs>" + (Esc $val) + "</$tag>"
    })
}

# 内链加语言前缀（共享资源与独立应用不参与）
function Add-LangPrefix([string]$html, [string]$prefix) {
  if ([string]::IsNullOrEmpty($prefix)) { return $html }
  $script:curPrefix = $prefix
  $exclude = 'assets/|img/|keyboard-center/|favicon|robots\.txt|sitemap\.xml'
  $html = [regex]::Replace($html, '((?:href|src)=")/(?![/]|' + $exclude + ')', "`$1$prefix/")
  $html = [regex]::Replace($html, 'srcset="([^"]*)"', {
      param($m)
      $segments = foreach ($seg in ($m.Groups[1].Value -split ',')) {
        $s = $seg.Trim()
        if ($s.StartsWith("/") -and -not $s.StartsWith("//") -and $s -notmatch '^/(assets|img|keyboard-center)/') {
          "$($script:curPrefix)$s"
        } else { $s }
      }
      'srcset="' + ($segments -join ', ') + '"'
    })
  return $html
}

# 部署子路径改写
function Add-BasePath([string]$html) {
  if ($script:bpPrefix -eq "") { return $html }
  $p = $script:bpPrefix
  $html = [regex]::Replace($html, '((?:href|src)=")/(?![/])', "`$1$p/")
  $html = [regex]::Replace($html, 'srcset="([^"]*)"', {
      param($m)
      $segments = foreach ($seg in ($m.Groups[1].Value -split ',')) {
        $s = $seg.Trim()
        if ($s.StartsWith("/") -and -not $s.StartsWith("//")) { $p + $s } else { $s }
      }
      'srcset="' + ($segments -join ', ') + '"'
    })
  return $html
}

# 语言切换器：指向其他语种的同一页
function Get-LangSwitch([string]$curLang, [string]$slug) {
  $out = @()
  foreach ($l in $script:locales) {
    if ($l.code -eq $curLang) { continue }
    $href = ($script:BasePath + $l.prefix + $slug) -replace '/{2,}', '/'
    $out += '<a class="lang-btn" href="' + $href + '" hreflang="' + $l.code + '" lang="' + $l.code + '">' + $l.short + '</a>'
  }
  return ($out -join "`n    ")
}

# hreflang 矩阵：每语种一条 + x-default 指向默认语言
function Get-Hreflang([string]$slug) {
  $out = @()
  foreach ($l in $script:locales) {
    $out += '<link rel="alternate" hreflang="' + $l.code + '" href="' + $script:siteUrl + $l.prefix + $slug + '">'
  }
  $out += '<link rel="alternate" hreflang="x-default" href="' + $script:siteUrl + $script:defaultLocale.prefix + $slug + '">'
  return ($out -join "`n")
}

# 1. 清空 dist
if (Test-Path $dist) { Remove-Item -LiteralPath $dist -Recurse -Force }
New-Item -ItemType Directory -Force -Path $dist | Out-Null

# 2. 复制静态资源（含 keyboard-center 独立应用）
Copy-Item -Path (Join-Path $public "*") -Destination $dist -Recurse -Force

# 3. 读 partials
$partialMap = @{}
Get-ChildItem -LiteralPath $partials -Filter *.html | ForEach-Object {
  $partialMap[$_.BaseName] = Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8
}

# 4. 逐语言 × 逐页渲染
$pages = Get-ChildItem -LiteralPath $srcPages -Filter *.html | Sort-Object Name
$built = 0
$usedKeys = @{}

foreach ($loc in $locales) {
  Write-Host ("`n[{0}]  lang={1}  prefix={2}" -f $loc.label, $loc.code, $(if ($loc.prefix) { $loc.prefix } else { "/" })) -ForegroundColor Cyan

  foreach ($page in $pages) {
    # 404 只输出一份（放根路径，默认语言）
    if ($page.BaseName -eq "404" -and $loc.code -ne $defaultLocale.code) { continue }

    $body = Get-Content -LiteralPath $page.FullName -Raw -Encoding UTF8

    # 页头元信息：<!--title: .. | desc: .. | slug: .. | og: .. -->
    $meta = @{ title = "RedThunder"; desc = ""; slug = "/" + $page.Name; og = ""; titlekey = "" }
    $m = [regex]::Match($body, "(?s)<!--\s*meta(.*?)-->")
    if ($m.Success) {
      foreach ($line in ($m.Groups[1].Value -split "`r?`n")) {
        $kv = $line -split ":", 2
        if ($kv.Count -eq 2 -and $kv[0].Trim() -ne "") { $meta[$kv[0].Trim()] = $kv[1].Trim() }
      }
      $body = $body.Remove($m.Index, $m.Length)
    }

    # 先展开 partial，再替换 token（否则 partial 内的 token 不生效）
    $body = [regex]::Replace($body, "\{\{>\s*([a-zA-Z0-9_\-]+)\s*\}\}", {
        param($mt)
        $key = $mt.Groups[1].Value
        if ($script:partialMap.ContainsKey($key)) { $script:partialMap[$key] } else { "<!-- missing partial: $key -->" }
      })

    # 页面 slug 与标题 key
    $slug = $meta.slug
    $pageKey = $(if ($page.BaseName -eq "index") { "home" } else { $page.BaseName })
    $titleKey = "title." + $pageKey
    if ($meta.titlekey) { $titleKey = $meta.titlekey }

    # 文案：优先词典，其次页面注释里的兜底值
    $titleText = T $loc.code $titleKey
    if (-not $titleText) { $titleText = $meta.title }
    $descKey = "desc." + $pageKey
    $descText = T $loc.code $descKey
    if (-not $descText) { $descText = $meta.desc }

    $body = $body.Replace("{{LANG}}",     $loc.code)
    $body = $body.Replace("{{LANGDIR}}",  $loc.dir)
    $body = $body.Replace("{{TITLE}}",    (Esc $titleText))
    $body = $body.Replace("{{DESC}}",     (Esc $descText))
    $body = $body.Replace("{{OGIMAGE}}",  $meta.og)
    $body = $body.Replace("{{YEAR}}",     (Get-Date).Year)
    $body = $body.Replace("{{TITLEKEY}}", $titleKey)
    $body = $body.Replace("{{BASEPATH}}", $BasePath)

    # 构建期把正文文案写进 HTML
    $body = Inject-Text $body $loc.code

    # 内链语言前缀 -> 部署前缀 -> 最后注入含绝对/带前缀路径的三个块
    $body = Add-LangPrefix $body $loc.prefix
    $body = Add-BasePath $body

    $canonical = $siteUrl + $loc.prefix + $(if ($slug -eq "/") { "/" } else { $slug })
    # 404 只存在一份，语言切换与 hreflang 一律指回各语种首页，避免产生死链
    $altSlug = $(if ($page.BaseName -eq "404") { "/" } else { $slug })
    $body = $body.Replace("{{CANONICAL}}", $canonical)
    $body = $body.Replace("{{HREFLANG}}",  (Get-Hreflang $altSlug))
    $body = $body.Replace("{{LANGSWITCH}}", (Get-LangSwitch $loc.code $altSlug))

    foreach ($mk in [regex]::Matches($body, 'data-i18n="([^"]+)"')) { $usedKeys[$mk.Groups[1].Value] = $true }

    # 输出路径
    $rel = $(if ($loc.prefix) { $loc.prefix.TrimStart("/") + "\" + $page.Name } else { $page.Name })
    $target = Join-Path $dist $rel
    $dir = Split-Path -Parent $target
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Set-Content -LiteralPath $target -Value $body -Encoding UTF8
    $built++
    Write-Host ("  built  {0,-24} {1,7:N1} KB" -f $rel, ((Get-Item $target).Length / 1KB))
  }
}

# 5. sitemap（含每语种 alternate）
$sm = @('<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">')
$headPages = $pages | Where-Object { $_.BaseName -ne "404" }
foreach ($page in $headPages) {
  $t = Get-Content -LiteralPath $page.FullName -Raw -Encoding UTF8
  $mm = [regex]::Match($t, "(?s)<!--\s*meta(.*?)-->")
  $slug = "/" + $page.Name
  if ($mm.Success) {
    $mg = [regex]::Match($mm.Groups[1].Value, "slug:\s*([^\|\r\n]+)")
    if ($mg.Success) { $slug = $mg.Groups[1].Value.Trim() }
  }
  foreach ($loc in $locales) {
    $sm += "  <url>"
    $sm += "    <loc>$siteUrl$($loc.prefix)$slug</loc>"
    foreach ($l in $locales) {
      $sm += '    <xhtml:link rel="alternate" hreflang="' + $l.code + '" href="' + $siteUrl + $l.prefix + $slug + '"/>'
    }
    $sm += '    <xhtml:link rel="alternate" hreflang="x-default" href="' + $siteUrl + $defaultLocale.prefix + $slug + '"/>'
    $sm += "  </url>"
  }
}
$sm += "</urlset>"
Set-Content -LiteralPath (Join-Path $dist "sitemap.xml") -Value ($sm -join "`n") -Encoding UTF8

# 6. 词典覆盖自检
$missing = @($usedKeys.Keys | Where-Object { -not $baseDict.Contains($_) })
if ($missing.Count) {
  Write-Host ("`n  ! 词典缺 {0} 个 key：{1}" -f $missing.Count, ($missing -join ', ')) -ForegroundColor Yellow
}

$totalKb = [Math]::Round(((Get-ChildItem -LiteralPath $dist -Recurse -File | Measure-Object Length -Sum).Sum / 1KB), 1)
Write-Host ""
Write-Host ("dist 完成：{0} 个语言 × {1} 个页面 = {2} 个 HTML，全部资源 {3} KB，部署路径 {4}" -f $locales.Count, $headPages.Count, $built, $totalKb, $BasePath)
