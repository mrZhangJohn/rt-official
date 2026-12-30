# 零依赖构建脚本（不需要 npm / Node）
# 作用：合并 partials、注入每页 meta、把文案词典打成 JS、复制静态资源到 dist\
# 用法：pwsh -File .\build.ps1
#       pwsh -File .\build.ps1 -BasePath /rt-official/   # 部署在子路径时用（如 GitHub 项目站）
#       pwsh -File .\build.ps1 -BasePath /                # 默认，绑自有域名时用

param(
  [string]$OutDir   = "dist",
  [string]$BasePath = "/"
)

$ErrorActionPreference = "Stop"
$root     = $PSScriptRoot
$srcPages = Join-Path $root "src\pages"
$partials = Join-Path $root "src\partials"
$public   = Join-Path $root "public"
$strings  = Join-Path $root "src\data\strings.json"
$dist     = Join-Path $root $OutDir
$siteUrl  = "https://redthundergame.com"

# 规范化子路径：保证以 / 开头和结尾（"/" 表示根部署，不做改写）
if (-not $BasePath.StartsWith("/")) { $BasePath = "/" + $BasePath }
if (-not $BasePath.EndsWith("/"))   { $BasePath = $BasePath + "/" }
$bpPrefix = $BasePath.TrimEnd("/")            # 例如 "/rt-official"，根部署时为空串

# 把页面里的根路径链接改写到子路径下（根部署时原样返回）
function Add-BasePath([string]$html) {
  if ($script:bpPrefix -eq "") { return $html }
  $p = $script:bpPrefix
  # href/src 以单个 / 开头（排除 //example.com 协议相对地址）
  $html = [regex]::Replace($html, '((?:href|src)=")/(?![/])', "`$1$p/")
  # srcset 可能有多段，逐段判断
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

# 1. 清空 dist
if (Test-Path $dist) { Remove-Item -LiteralPath $dist -Recurse -Force }
New-Item -ItemType Directory -Force -Path $dist | Out-Null

# 2. 复制静态资源
Copy-Item -Path (Join-Path $public "*") -Destination $dist -Recurse -Force

# 3. 文案词典 -> dist\assets\strings.js（供 i18n.js 直接读取，免 fetch）
$json = Get-Content -LiteralPath $strings -Raw -Encoding UTF8
New-Item -ItemType Directory -Force -Path (Join-Path $dist "assets") | Out-Null
$js = "window.STRINGS = $json;"
Set-Content -LiteralPath (Join-Path $dist "assets\strings.js") -Value $js -Encoding UTF8

# 4. 读 partials
$partialMap = @{}
Get-ChildItem -LiteralPath $partials -Filter *.html | ForEach-Object {
  $partialMap[$_.BaseName] = Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8
}

# 5. 逐页渲染
$pages = Get-ChildItem -LiteralPath $srcPages -Filter *.html
foreach ($page in $pages) {
  $body = Get-Content -LiteralPath $page.FullName -Raw -Encoding UTF8

  # 页头元信息：<!--title: .. | desc: .. | slug: .. | og: .. -->
  $meta = @{ title = "RedThunder"; desc = ""; slug = "/" + $page.Name; og = "" }
  $m = [regex]::Match($body, "(?s)<!--\s*meta(.*?)-->")
  if ($m.Success) {
    foreach ($line in ($m.Groups[1].Value -split "`r?`n")) {
      $kv = $line -split ":", 2
      if ($kv.Count -eq 2 -and $kv[0].Trim() -ne "") { $meta[$kv[0].Trim()] = $kv[1].Trim() }
    }
    $body = $body.Remove($m.Index, $m.Length)
  }

  # 先展开 {{> partial}}，再替换 token —— 否则 partial 里的 {{TITLE}}/{{YEAR}} 不会被替换
  $body = [regex]::Replace($body, "\{\{>\s*([a-zA-Z0-9_\-]+)\s*\}\}", {
    param($mt)
    $key = $mt.Groups[1].Value
    if ($partialMap.ContainsKey($key)) { $partialMap[$key] } else { "<!-- missing partial: $key -->" }
  })

  # 注入 token
  $body = $body.Replace("{{TITLE}}",     $meta.title)
  $body = $body.Replace("{{DESC}}",      $meta.desc)
  $body = $body.Replace("{{OGIMAGE}}",   $meta.og)
  $body = $body.Replace("{{CANONICAL}}", $siteUrl + ($(if ($meta.slug -eq "/") { "/" } else { $meta.slug })))
  $body = $body.Replace("{{YEAR}}",      (Get-Date).Year)

  # 每页标题的 i18n key：默认 title.<页面名>（index -> title.home），可在 meta 里用 titlekey: 覆盖
  $titleKey = "title." + $(if ($page.BaseName -eq "index") { "home" } else { $page.BaseName })
  if ($meta.titlekey) { $titleKey = $meta.titlekey }
  $body = $body.Replace("{{TITLEKEY}}", $titleKey)
  $body = $body.Replace("{{BASEPATH}}",  $BasePath)

  $body = Add-BasePath $body

  $target = Join-Path $dist $page.Name
  Set-Content -LiteralPath $target -Value $body -Encoding UTF8
  Write-Host ("  built  {0,-22} {1,7:N1} KB" -f $page.Name, ((Get-Item $target).Length / 1KB))
}

# 6. sitemap
$slugs = @("/")
$pages | ForEach-Object {
  $txt = Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8
  $mm = [regex]::Match($txt, "(?s)<!--\s*meta(.*?)-->")
  if ($mm.Success) {
    $mg = [regex]::Match($mm.Groups[1].Value, "slug:\s*([^\|\r\n]+)")
    if ($mg.Success) { $slugs += $mg.Groups[1].Value.Trim() }
  }
}
$sm = @('<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">')
foreach ($s in ($slugs | Select-Object -Unique)) { $sm += "  <url><loc>$siteUrl$s</loc></url>" }
$sm += "</urlset>"
Set-Content -LiteralPath (Join-Path $dist "sitemap.xml") -Value ($sm -join "`n") -Encoding UTF8

$totalKb = [Math]::Round(((Get-ChildItem -LiteralPath $dist -Recurse -File | Measure-Object Length -Sum).Sum / 1KB), 1)
Write-Host ""
Write-Host ("dist 完成：{0} 个页面，全部资源 {1} KB，部署路径 {2}" -f $pages.Count, $totalKb, $BasePath)
