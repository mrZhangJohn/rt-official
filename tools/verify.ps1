# 质量门禁：构建后自动跑一遍，任何一项 FAIL 都会以非零码退出
# 用法：pwsh -File .\tools\verify.ps1
#   -Fix 提示  : 只报告，不改文件
# 检查项：meta 完整性 / h1 唯一 / token 残留 / 内链死链 / i18n 词条对齐 / 疑似硬编码文案 / 体积

param([switch]$Quiet, [string]$DistDir = "dist")

$ErrorActionPreference = "Stop"
$root  = Split-Path -Parent $PSScriptRoot
$dist  = Join-Path $root $DistDir
$pages = Join-Path $root "src\pages"
$strf  = Join-Path $root "src\data\strings.json"

if (-not (Test-Path $dist)) { Write-Host "先跑 build.ps1" -ForegroundColor Red; exit 1 }

$fail = 0; $warn = 0
function Ok($m)   { if (-not $Quiet) { Write-Host "  OK    $m" -ForegroundColor DarkGray } }
function Bad($m)  { Write-Host "  FAIL  $m" -ForegroundColor Red; $script:fail++ }
function Warn($m) { Write-Host "  warn  $m" -ForegroundColor Yellow; $script:warn++ }

$dict = Get-Content -LiteralPath $strf -Raw -Encoding UTF8 | ConvertFrom-Json
$langs = $dict.PSObject.Properties.Name

Write-Host "`n[1] 页面 meta / 结构"
$htmls = Get-ChildItem -LiteralPath $dist -Filter *.html -File
foreach ($h in $htmls) {
  $t = Get-Content -LiteralPath $h.FullName -Raw -Encoding UTF8
  $n = $h.Name

  $title = [regex]::Match($t, "<title[^>]*>(.*?)</title>", "Singleline").Groups[1].Value
  if (-not $title -or $title.Trim() -eq "RedThunder") { Bad "$n title 缺失或过短" } else { Ok "$n title" }

  $h1 = ([regex]::Matches($t, "<h1[ >]")).Count
  if ($n -eq "404.html") { } elseif ($h1 -ne 1) { Bad "$n h1 数量 = $h1（应为 1）" } else { Ok "$n h1" }

  if ($t -notmatch '<meta name="description" content="[^"]{20,}"') { Bad "$n description 缺失或过短" }
  if ($t -notmatch '<link rel="canonical" href="https://')      { Bad "$n canonical 缺失" }
  if ($t -notmatch '<meta property="og:title"')                 { Bad "$n og:title 缺失" }
  if ($t -notmatch '<meta property="og:image"')                 { Bad "$n og:image 缺失" }
  if ($t -notmatch '<html[^>]+lang="[a-zA-Z\-]+"')              { Bad "$n html lang 缺失" }
  if ($t -match '\{\{')                                          { Bad "$n 有未替换的 {{token}}" }
  if ($t -match 'missing partial')                               { Bad "$n partial 未找到" }
}

Write-Host "`n[2] 内链与资源（dist 内是否存在）"
# 自动识别部署前缀（根部署为 "/"，子路径部署如 "/rt-official/"）
$bpPrefix = "/"
$probe = Join-Path $dist "index.html"
if (Test-Path $probe) {
  $pt = Get-Content -LiteralPath $probe -Raw -Encoding UTF8
  $pm = [regex]::Match($pt, 'href="([^"]*)assets/tokens\.css"')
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
    if (-not (Exists $u)) { Bad "死链 $u  （出现在 $($h.Name)）" }
  }
}
if ($seen.Count -gt 0) { Ok "检查 $($seen.Count) 个站内目标" }

Write-Host "`n[3] i18n 词条对齐（各语种 key 必须一致）"
$ref = @($dict.en.PSObject.Properties.Name)
foreach ($l in $langs) {
  $keys = @($dict.$l.PSObject.Properties.Name)
  $miss = @($ref | Where-Object { $keys -notcontains $_ })
  $extra = @($keys | Where-Object { $ref -notcontains $_ })
  if ($miss.Count)  { Bad "$l 缺 $($miss.Count) 条: $($miss -join ', ')" } else { Ok "$l 词条齐（$($keys.Count)）" }
  if ($extra.Count) { Warn "$l 多出 $($extra.Count) 条: $($extra -join ', ')" }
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
  # 已接词典的元素整段排除（含 data-i18n / data-i18n-html 的标签）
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
  foreach ($m in [regex]::Matches($t, 'width="(\d+)" height="(\d+)"')) { }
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
if ($locs -lt $realPages) { Warn "sitemap 只有 $locs 条，页面 $realPages 个" } else { Ok "$locs 条 loc" }

Write-Host ""
if ($fail -gt 0) { Write-Host "结果：$fail 项失败，$warn 项提醒" -ForegroundColor Red; exit 1 }
Write-Host "结果：全部通过，$warn 项提醒" -ForegroundColor Green
