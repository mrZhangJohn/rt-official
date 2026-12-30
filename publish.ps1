# 一键发布：构建 -> 门禁 -> 把 dist 推到 gh-pages 分支（GitHub Pages 从该分支根目录发布）
# 用法：pwsh -File .\publish.ps1
#       pwsh -File .\publish.ps1 -Message "更新产品参数"   # 自定义发布说明
#       pwsh -File .\publish.ps1 -SkipVerify             # 跳过门禁（不推荐）
# 前提：已建好远端仓库并把 origin 指过去（见 README「发布」一节）

param(
  [string]$Remote        = "origin",
  [string]$DeployBranch  = "gh-pages",
  [string]$Message       = "deploy",
  [string]$BasePath      = "",
  [switch]$SkipVerify
)

$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
Set-Location -LiteralPath $root

# 0. 确认远端，并按仓库类型自动决定部署子路径
$remoteUrl = $null
try { $remoteUrl = (git remote get-url $Remote) } catch { }
if (-not $remoteUrl) {
  Write-Host "还没有配置远端仓库。先执行：" -ForegroundColor Yellow
  Write-Host "  git remote add origin https://github.com/<你的用户名>/<仓库名>.git" -ForegroundColor Yellow
  exit 1
}
Write-Host "远端：$remoteUrl"

$user = ""
$repo = ""
if ($remoteUrl -match "github\.com[:/]([^/]+)/([^/.]+)") { $user = $Matches[1]; $repo = $Matches[2] }
if (-not $BasePath) {
  # <user>.github.io 仓库发布在域名根路径，其余仓库发布在 /<repo>/ 子路径
  $BasePath = if ($repo -eq "$user.github.io") { "/" } else { "/$repo/" }
}
Write-Host "部署路径：$BasePath"

# 1. 构建（单独输出到 dist-deploy，不覆盖本地预览用的 dist）
Write-Host "`n[1/3] 构建" -ForegroundColor Cyan
$deployDir = "dist-deploy"
& (Join-Path $root "build.ps1") -OutDir $deployDir -BasePath $BasePath | Select-Object -Last 1

# 2. 门禁
if (-not $SkipVerify) {
  Write-Host "[2/3] 质量门禁" -ForegroundColor Cyan
  $v = & (Join-Path $root "tools\verify.ps1") -DistDir $deployDir 6>&1 | Out-String
  if ($LASTEXITCODE -ne 0) {
    Write-Host $v
    Write-Host "门禁未通过，已停止发布。" -ForegroundColor Red
    exit 1
  }
  Write-Host "  门禁通过" -ForegroundColor Green
} else {
  Write-Host "[2/3] 跳过门禁" -ForegroundColor Yellow
}

# 3. 产物推到发布分支（每次独立提交，不带源码历史，仓库干净）
Write-Host "[3/3] 推送 $DeployBranch 分支" -ForegroundColor Cyan
$stage = Join-Path $env:TEMP ("rt-deploy-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Path $stage | Out-Null
Copy-Item -Path (Join-Path $root "$deployDir\*") -Destination $stage -Recurse -Force
# Pages 需要 .nojekyll，否则下划线开头的文件会被 Jekyll 吞掉
New-Item -ItemType File -Path (Join-Path $stage ".nojekyll") -Force | Out-Null

Push-Location $stage
try {
  git init -q -b $DeployBranch
  git add -A
  git -c user.name="RedThunder Deploy" -c user.email="deploy@redthundergame.com" commit -q -m "$Message ($(Get-Date -Format 'yyyy-MM-dd HH:mm'))"
  git remote add origin $remoteUrl
  git push -f origin "$DeployBranch" 2>&1 | ForEach-Object { "  $_" }
  $ok = ($LASTEXITCODE -eq 0)
} finally {
  Pop-Location
  Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath (Join-Path $root $deployDir) -Recurse -Force -ErrorAction SilentlyContinue
}

if (-not $ok) {
  Write-Host "推送失败。若是首次向该仓库推送，Windows 会弹出 GitHub 登录窗口，登录后重新执行本脚本即可。" -ForegroundColor Red
  exit 1
}

# 4. 提示访问地址
Write-Host ""
Write-Host "已推送。访问地址（Pages 首次生效约需 1 分钟）：" -ForegroundColor Green
Write-Host "  https://$user.github.io/$repo/"
Write-Host ""
Write-Host "首次发布还需在 GitHub 仓库 Settings -> Pages 里把 Source 设为 $DeployBranch 分支 / root，之后每次只需跑本脚本。" -ForegroundColor DarkGray
