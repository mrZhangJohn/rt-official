# 内容清单生成器：把每页还没接词典的文案列成清单，填文案时按表逐条处理
# 用法：pwsh -File .\tools\content-report.ps1     → 生成 TODO-CONTENT.md（工程根目录）

$ErrorActionPreference = "Stop"
$root    = Split-Path -Parent $PSScriptRoot
$pages   = Join-Path $root "src\pages"
$out     = Join-Path $root "TODO-CONTENT.md"
$i18nDir = Join-Path $root "src\data\i18n"
$dataDir = Join-Path $root "src\data"

$locales = Get-Content -LiteralPath (Join-Path $dataDir "locales.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$defaultLocale = @($locales | Where-Object { $_.default }) | Select-Object -First 1
if (-not $defaultLocale) { $defaultLocale = $locales[0] }

$base = Get-Content -LiteralPath (Join-Path $i18nDir "$($defaultLocale.code).json") -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable
$have = @($base.Keys)

$lines = @()
$lines += "# 待填内容清单（自动生成，随时可重新跑）"
$lines += ""
$lines += "> 生成方式：``pwsh -File .\tools\content-report.ps1``"
$lines += "> 每一条「硬编码文案」= 现在写死在页面里、切换语言时不会跟着变。"
$lines += "> 处理办法：给它加 data-i18n 属性（值为词条 key），再到 ``src\data\i18n\<语种>.json`` 里补同 key 的译文——构建时自动写进 HTML。"
$lines += "> 语种清单见 ``src\data\locales.json``；加语种 = 新建一个 json + 加一行，不改代码。"
$lines += ""
$lines += "## 一、必须替换的占位内容"
$lines += ""
$lines += "| 项 | 现在 | 位置 | 说明 |"
$lines += "| --- | --- | --- | --- |"
$lines += "| 产品型号 | RTK-90 / RTK-75 / RTK-65 / RTM-* / RTA-* / RTC-* | keyboards / mice / audio / controllers | 我按配列起的占位名 |"
$lines += "| 产品规格 | 各产品卡下方参数行 | 同上 | 需要真实参数 |"
$lines += "| 产品图 | 3 张通用场景图复用 | img\ | 每个 SKU 一张 |"
$lines += "| 联系方式表单 | action=mailto | contact.html | 已指向 support@redthunder.online；建议换 Formspree 或 Worker+Resend 做服务端收信 |"
$lines += "| 欧盟合规页 | 无 Impressum / Privacy / Terms | 全站 footer | 开德语/法语站前必须补 |"
$lines += ""
$lines += "已完成：客服邮箱（support@redthunder.online，域名 MX 已挂阿里云企业邮箱）、公司地址（龙岗区坂田街道万科城社区百瑞达大厦 C 座 2215 室）、Organization 结构化数据（含 email / PostalAddress / contactPoint）。"
$lines += ""
$lines += "## 二、各页硬编码文案（需接 data-i18n）"
$lines += ""
$total = 0
foreach ($p in (Get-ChildItem -LiteralPath $pages -Filter *.html | Sort-Object Name)) {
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
  if (-not $hits.Count) { continue }
  $total += $hits.Count
  $lines += "### $($p.Name)（$($hits.Count) 处）"
  $lines += ""
  foreach ($h in $hits) { $lines += "- [ ] $h" }
  $lines += ""
}
$lines += "---"
$lines += ""
$lines += "硬编码合计：**$total 处**；词典现有词条：**$($have.Count) 条 × $($locales.Count) 语种**（$((($locales | ForEach-Object { $_.code }) -join ' / '))）。"

Set-Content -LiteralPath $out -Value ($lines -join "`n") -Encoding UTF8
Write-Host "已生成 $out（$total 处待处理）" -ForegroundColor Green
