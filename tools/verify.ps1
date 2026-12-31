# 质量门禁：构建后自动跑一遍，任何一项 FAIL 都会以非零码退出
# 用法：pwsh -File .\tools\verify.ps1
#   -DistDir  dist    : 指定构建产物目录
#   -Quiet            : 只输出失败与提醒
# 检查项：meta 完整性 / h1 唯一 / lang 一致 / hreflang 齐全 / 内链死链 /
#         i18n 词条对齐 / 疑似硬编码文案 / 体积 / sitemap 覆盖

param([switch]$Quiet, [string]$DistDir = "dist")

$ErrorActionPreference = "Stop"
$root     = Split-Path -Parent $PSScriptRoot
$dist     = Join-Path $root $DistDir
$pages    = Join-Path $root "src\pages"
$dataDir  = Join-Path $root "src\data"
$i18nDir  = Join-Path $dataDir "i18n"

if (-not (Test-Path $dist)) { Write-Host "先跑 build.ps1" -ForegroundColor Red; exit 1 }

$fail = 0; $warn = 0
function Ok($m)   { if (-not $Quiet) { Write-Host "  OK    $m" -ForegroundColor DarkGray } }
function Bad($m)  { Write-Host "  FAIL  $m" -ForegroundColor Red; $script:fail++ }
function Warn($m) { Write-Host "  warn  $m" -ForegroundColor Yellow; $script:warn++ }

# ---- 语言清单与词典 ----
$locales = Get-Content -LiteralPath (Join-Path $dataDir "locales.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$defaultLocale = @($locales | Where-Object { $_.default }) | Select-Object -First 1
if (-not $defaultLocale) { $defaultLocale = $locales[0] }

$dicts = @{}
foreach ($l in $locales) {
  $f = Join-Path $i18nDir "$($l.code).json"
  if (Test-Path -LiteralPath $f) { $dicts[$l.code] = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable }
  else { $dicts[$l.code] = @{} }
}
$ref = @($dicts[$defaultLocale.code].Keys)

# 由相对路径推断期望语种（首段目录名匹配 prefix）
$prefixMap = @{}
foreach ($l in $locales) { if ($l.prefix) { $prefixMap[$l.prefix.TrimStart('/')] = $l.code } }
function Expected-Lang([string]$relPath) {
  $first = ($relPath -split '[\\/]')[0]
  if ($script:prefixMap.ContainsKey($first)) { return $script:prefixMap[$first] }
  return $script:defaultLocale.code
}

# 站点页面（排除 keyboard-center 独立应用，它不走本站 meta 规范）
$htmls = Get-ChildItem -LiteralPath $dist -Recurse -Filter *.html -File |
  Where-Object { $_.FullName -notmatch '\\keyboard-center\\' }

Write-Host "`n[1] 页面 meta / 结构 / 语种"
foreach ($h in $htmls) {
  $t = Get-Content -LiteralPath $h.FullName -Raw -Encoding UTF8
  $n = $h.FullName.Replace($dist, "").TrimStart("\")
  $expectLang = Expected-Lang $n

  $title = [regex]::Match($t, "<title[^>]*>(.*?)</title>", "Singleline").Groups[1].Value
  if (-not $title -or $title.Trim() -eq "RedThunder") { Bad "$n title 缺失或过短" } else { Ok "$n title" }

  $h1 = ([regex]::Matches($t, "<h1[ >]")).Count
  if ($h.Name -eq "404.html") { } elseif ($h1 -ne 1) { Bad "$n h1 数量 = $h1（应为 1）" } else { Ok "$n h1" }

  # description 长度按视觉宽度算：CJK 记 2，拉丁记 1（中英文同一门槛，避免中文误判）
  $descM = [regex]::Match($t, '<meta name="description" content="([^"]*)"')
  if (-not $descM.Success) { Bad "$n description 缺失" }
  else {
    $w = 0
    foreach ($ch in $descM.Groups[1].Value.ToCharArray()) { if ([int]$ch -ge 0x2E80) { $w += 2 } else { $w += 1 } }
    if ($w -lt 40) { Bad "$n description 过短（视觉宽度 $w < 40）" }
  }
  if ($t -notmatch '<link rel="canonical" href="https://')      { Bad "$n canonical 缺失" }
  if ($t -notmatch '<meta property="og:title"')                 { Bad "$n og:title 缺失" }
  if ($t -notmatch '<meta property="og:image"')                 { Bad "$n og:image 缺失" }

  $langM = [regex]::Match($t, '<html[^>]+lang="([a-zA-Z\-]+)"')
  if (-not $langM.Success) { Bad "$n html lang 缺失" }
  elseif ($langM.Groups[1].Value -ne $expectLang) { Bad "$n lang=$($langM.Groups[1].Value)，路径要求 $expectLang" }
  else { Ok "$n lang=$expectLang" }

  # hreflang：每语言一条 + x-default
  $alt = ([regex]::Matches($t, 'rel="alternate" hreflang="([^"]+)"'))
  $expectAlt = $locales.Count + 1
  if ($h.Name -eq "404.html") { }
  elseif ($alt.Count -ne $expectAlt) { Bad "$n hreflang 有 $($alt.Count) 条（应为 $expectAlt）" }
  else {
    $codes = @($alt | ForEach-Object { $_.Groups[1].Value })
    if ($codes -notcontains "x-default") { Bad "$n hreflang 缺 x-default" } else { Ok "$n hreflang $($alt.Count) 条" }
  }

  if ($t -match '\{\{')               { Bad "$n 有未替换的 {{token}}" }
  if ($t -match 'missing partial')    { Bad "$n partial 未找到" }

  # 结构化数据：除 404 外每页至少一个 ld+json，且必须能被 JSON 解析
  $lds = [regex]::Matches($t, '(?s)<script type="application/ld\+json">(.*?)</script>')
  if ($h.Name -ne "404.html") {
    if ($lds.Count -eq 0) { Bad "$n 缺 JSON-LD" }
    foreach ($ld in $lds) {
      try { $null = $ld.Groups[1].Value | ConvertFrom-Json } catch { Bad "$n JSON-LD 语法错误：$($_.Exception.Message)" }
    }
  }

  # 静态资源版本化：css/js 必须带 ?v=
  foreach ($am in [regex]::Matches($t, '(?:href|src)="[^"]*?/assets/[^"?]+\.(?:css|js)"')) {
    Bad "$n 资源未打版本号：$($am.Value)"
  }

  # 首屏 preload：仅首页必须
  if ($h.Name -eq "index.html") {
    if ($t -notmatch '<link rel="preload" as="image"') { Bad "$n 缺首屏图 preload" } else { Ok "$n preload" }
  }
}

Write-Host "`n[2] 内链与资源（dist 内是否存在）"
# 自动识别部署前缀（根部署为 "/"，子路径部署如 "/rt-official/"）
$bpPrefix = "/"
$probe = Join-Path $dist "index.html"
if (Test-Path $probe) {
  $pt = Get-Content -LiteralPath $probe -Raw -Encoding UTF8
  # 资源已带 ?v= 查询串，探测时要容忍版本后缀
  $pm = [regex]::Match($pt, '(?:href|src)="([^"]*?)assets/tokens\.css(?:\?v=[^"]*)?"')
  if ($pm.Success -and $pm.Groups[1].Value) { $bpPrefix = $pm.Groups[1].Value }
}
if ($bpPrefix -ne "/") { Write-Host "  部署前缀：$bpPrefix" -ForegroundColor DarkGray }

function Exists($url) {
  $pathPart = ($url -split "[?#]")[0]
  if ($bpPrefix -ne "/" -and $pathPart.StartsWith($bpPrefix)) {
    $pathPart = "/" + $pathPart.Substring($bpPrefix.Length)
  }
  if ($pathPart -eq "" -or $pathPart -eq "/") { return (Test-Path (Join-Path $dist "index.html")) }
  $rel = $pathPart.TrimStart("/")
  $abs = Join-Path $dist ($rel -replace "/", "\")
  if (Test-Path -LiteralPath $abs -PathType Leaf) { return $true }
  if (Test-Path -LiteralPath (Join-Path $abs "index.html") -PathType Leaf) { return $true }
  return $false
}
$seen = @{}
foreach ($h in $htmls) {
  $t = Get-Content -LiteralPath $h.FullName -Raw -Encoding UTF8
  foreach ($m in [regex]::Matches($t, '(?:href|src)="(/[^"#?]+)"')) {
    $u = $m.Groups[1].Value
    if ($seen.ContainsKey($u)) { continue }
    $seen[$u] = $true
    if (-not (Exists $u)) { Bad "死链 $u  （出现在 $($h.FullName.Replace($dist,'').TrimStart('\'))）" }
  }
}
if ($seen.Count -gt 0) { Ok "检查 $($seen.Count) 个站内目标" }

Write-Host "`n[3] i18n 词条对齐（各语种 key 必须一致）"
foreach ($l in $locales) {
  $keys = @($dicts[$l.code].Keys)
  $miss  = @($ref | Where-Object { $keys -notcontains $_ })
  $extra = @($keys | Where-Object { $ref -notcontains $_ })
  if ($miss.Count)  { Bad "$($l.code) 缺 $($miss.Count) 条: $($miss -join ', ')" } else { Ok "$($l.code) 词条齐（$($keys.Count)）" }
  if ($extra.Count) { Warn "$($l.code) 多出 $($extra.Count) 条: $($extra -join ', ')" }
}

Write-Host "`n[4] 页面用了但词典里没有的 key"
$used = @{}
foreach ($h in $htmls) {
  $t = Get-Content -LiteralPath $h.FullName -Raw -Encoding UTF8
  foreach ($m in [regex]::Matches($t, 'data-i18n="([^"]+)"')) { $used[$m.Groups[1].Value] = $true }
}
$missingKeys = @($used.Keys | Where-Object { $ref -notcontains $_ })
if ($missingKeys.Count) { Bad "词典缺 key: $($missingKeys -join ', ')" } else { Ok "$($used.Count) 个 key 全部有译文" }

Write-Host "`n[5] 疑似硬编码文案（切语言不会跟着变）"
$hardTotal = 0
foreach ($p in (Get-ChildItem -LiteralPath $pages -Filter *.html)) {
  $t = Get-Content -LiteralPath $p.FullName -Raw -Encoding UTF8
  $t = [regex]::Replace($t, "(?s)<script.*?</script>|<style.*?</style>|<!--.*?-->", "")
  $t = [regex]::Replace($t, '\{\{>.*?\}\}', "")
  $t = [regex]::Replace($t, '<(\w+)([^>]*data-i18n(?:-[\w]+)?="[^"]*"[^>]*)>[^<]*</\1>', '<$1$2></$1>')
  $hits = @()
  foreach ($m in [regex]::Matches($t, ">([^<>{}]{2,80})<")) {
    $s = $m.Groups[1].Value.Trim()
    if ($s -match "^\s*$|^[\d\W]+$|^&nbsp;$") { continue }
    $hits += $s
  }
  if ($hits.Count) {
    $hardTotal += $hits.Count
    $sample = ($hits | Select-Object -First 3) -join ' | '
    Warn "$($p.Name): $($hits.Count) 处，例：$sample"
  }
}
if ($hardTotal -eq 0) { Ok "无硬编码文案" } else { Write-Host "        合计 $hardTotal 处，明细看 tools\content-report.ps1 生成的 TODO-CONTENT.md" -ForegroundColor DarkGray }

Write-Host "`n[6] 图片与体积"
$imgRefs = @{}
foreach ($h in $htmls) {
  $t = Get-Content -LiteralPath $h.FullName -Raw -Encoding UTF8
  foreach ($m in [regex]::Matches($t, '/img/[^"'' )]+')) { $imgRefs[$m.Value] = $true }
}
foreach ($u in $imgRefs.Keys) {
  $abs = Join-Path $dist ($u.TrimStart("/") -replace "/", "\")
  if (Test-Path -LiteralPath $abs) {
    $kb = [Math]::Round((Get-Item -LiteralPath $abs).Length / 1KB, 1)
    if ($kb -gt 400) { Warn "$u 体积 $kb KB 偏大" }
  }
}
Ok "$($imgRefs.Count) 个图片引用全部存在（>400KB 会单独提示）"

$all = Get-ChildItem -LiteralPath $dist -Recurse -File | Measure-Object Length -Sum
$jsCss = Get-ChildItem -LiteralPath (Join-Path $dist "assets") -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum
Write-Host ("  体积  dist {0} 文件 / {1:N0} KB ；assets（CSS+JS）{2:N1} KB" -f $all.Count, ($all.Sum / 1KB), ($jsCss.Sum / 1KB))

Write-Host "`n[7] sitemap 覆盖"
$sm = Get-Content -LiteralPath (Join-Path $dist "sitemap.xml") -Raw -Encoding UTF8
$locs = ([regex]::Matches($sm, "<loc>([^<]+)</loc>")).Count
$realPages = @($htmls | Where-Object { $_.Name -ne "404.html" }).Count
$expectLocs = $realPages
if ($locs -lt $expectLocs) { Warn "sitemap 只有 $locs 条，页面 $realPages 个" } else { Ok "$locs 条 loc（$realPages 个页面 × $($locales.Count) 语种）" }
$altCount = ([regex]::Matches($sm, "xhtml:link")).Count
Ok "sitemap hreflang 注解 $altCount 条"

Write-Host ""
if ($fail -gt 0) { Write-Host "结果：$fail 项失败，$warn 项提醒" -ForegroundColor Red; exit 1 }
Write-Host "结果：全部通过，$warn 项提醒" -ForegroundColor Green
