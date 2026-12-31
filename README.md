# RedThunder 官网工程说明

零依赖静态站。只要 PowerShell 7 和 Python（仅用于本地预览），不需要 npm、不需要 Node 包。

- 线上预览：<https://mrZhangJohn.github.io/rt-official/>（GitHub Pages，`gh-pages` 分支，子路径部署）
- 仓库：<https://github.com/mrZhangJohn/rt-official>（源码在 `main`，产物在 `gh-pages`）

## 一、日常命令

```powershell
cd D:\RAY\Projects\DouBao\site

pwsh -File .\build.ps1                    # 构建 -> dist\
pwsh -File .\tools\verify.ps1             # 质量门禁，失败会红字并返回非零码
pwsh -File .\tools\content-report.ps1     # 生成 TODO-CONTENT.md（还有哪些文案没接词典）

python -m http.server 8099 --directory dist   # 本地预览 http://127.0.0.1:8099/
```

验收小工具：任意页面加 `?selftest=1`，左下角浮层显示当前语种、访问路径、页面标题、i18n 节点数与「未注入」清单。
语种由 URL 路径决定：`/` 是英文，`/zh-CN/` 是中文。切换语言就是点导航里的语言按钮——真实 URL，可分享、可收藏、可被搜索引擎索引。

## 二、目录

```
site\
├─ build.ps1              # 构建：合并 partials + 注入 meta + 打包词典 + 生成 sitemap
├─ tools\
│  ├─ verify.ps1          # 门禁：meta / h1 / 死链 / 词条对齐 / 图片 / sitemap / 体积
│  └─ content-report.ps1  # 未接词典的文案清单
├─ src\
│  ├─ partials\           # head.html  header.html  footer.html
│  ├─ pages\              # 一个文件 = 一个页面（含 meta 注释块）
│  ├─ data\
│  │  ├─ locales.json     # 语言清单（code / prefix / dir / default），构建循环的唯一依据
│  │  └─ i18n\            # 每语种一个词典文件：en.json、zh-CN.json，key 完全对齐
│  └─ assets\orig\        # 原始大图（压缩前的源）
├─ public\                # 原样复制进 dist
│  ├─ assets\             # tokens.css  site.css  i18n.js  favicon.svg
│  ├─ img\                # 压缩后的多尺寸图
│  ├─ keyboard-center\    # RT-LINE 键盘中心（独立单文件应用）
│  ├─ _redirects          # 旧站 301 规则（Cloudflare / Netlify 格式）
│  └─ robots.txt
└─ dist\                  # 构建产物，部署的就是它
```

## 三、加一个页面

1. 在 `src\pages\` 新建 `xxx.html`；
2. 文件头写 meta 块（构建脚本读它注入标题/描述/OG/canonical/sitemap）：

```
<!--
meta
title: 页面标题 | RedThunder
desc: 用于搜索引擎和分享卡片的一段描述
slug: /xxx.html
og: https://redthundergame.com/img/xxx-1600.jpg
-->
```

3. 正文用 `{{> head}}` / `{{> header}}` / `{{> footer}}` 包住；
4. 文案节点写成 `<h1 data-i18n="xxx.title">Keyboards</h1>`，再到 `src\data\i18n\` 每个语种文件里各补一条同 key 的译文（构建时直接写进 HTML）；
5. 跑 `build.ps1` + `verify.ps1`，标题的 i18n key 会自动生成为 `title.xxx`（首页是 `title.home`）。

## 四、加一个语种

两步，不改任何代码：

1. 复制 `src\data\i18n\en.json` 为 `de.json`，把 value 换成译文（**key 一字不改**）；
2. 在 `src\data\locales.json` 末尾加一行：

```json
{"code":"de","label":"Deutsch","short":"DE","prefix":"/de","dir":"ltr"}
```

跑 `build.ps1`，`dist\de\` 下全部页面自动产出，`<html lang="de">`、canonical、hreflang 矩阵、语言切换器一并生成，内链自动带 `/de/` 前缀。

`verify.ps1` 会检查各语种 key 是否对齐、每页 hreflang 条数是否等于「语言数 + 1」、`lang` 与目录前缀是否一致。

规则：`"default": true` 的语种占根路径（不需要 prefix）；404 只输出一份，跟随默认语言。缺词条自动回落默认语言，构建时会在末尾提示。

> 德语、法语、西班牙语等要面向欧盟市场前，先补 Impressum / Privacy / Terms 三页（德国 DDG 第 5 条强制），见 `TODO-CONTENT.md`。

## 五、换图

产品图放 `src\assets\orig\`，命名 `产品名-原图.jpg`，然后按现有命名产出两档到 `public\img\`：

| 用途 | 文件名 | 建议尺寸 | 质量 |
| --- | --- | --- | --- |
| 首屏主视觉 | `hero-1600.jpg` / `hero-800.jpg` | 1600 / 800 宽 | q82 |
| 卖点图 | `gasket-1400.jpg` / `gasket-700.jpg` | 1400 / 700 宽 | q82 |
| 产品卡 | `keyboard-1400.jpg` / `keyboard-700.jpg` | 1400 / 700 宽 | q80 |
| 国旗 | `flag-xx.png` | 64×64 | — |

HTML 里用 `srcset` + `sizes` 两档就够，卡片图统一 `aspect-ratio:16/10` + `object-fit:cover`，不会因为原图比例不同而错位。

## 六、换主题色与字体

全部在 `public\assets\tokens.css` 的 `:root`：`--brand`、`--brand-hover`、`--bg`、`--panel`、`--text`、`--muted`、
`--font`、`--font-mono`、`--r-lg`、`--header-h` 等。改一处，全站生效；`site.css` 里不允许再写硬编码色值。

## 七、发布

一条命令：

```powershell
pwsh -File .\publish.ps1                  # 构建 -> 门禁 -> 推送发布分支
pwsh -File .\publish.ps1 -Message "改产品型号"
```

脚本会自己判断部署路径：仓库名是 `<用户名>.github.io` 就是根路径（`/`），其他仓库名自动变成子路径（`/<仓库名>/`），并把页面里所有 `href`/`src`/`srcset` 的根路径引用改写成带前缀。

### GitHub Pages（当前方案）

1. 建空仓库（Public，不勾 README/.gitignore/license），`git remote add origin https://github.com/<用户名>/<仓库名>.git`；
2. `pwsh -File .\publish.ps1`；
3. 首次去仓库 **Settings → Pages**，Source 选 **Deploy from a branch → `gh-pages` → `/ (root)`**。

访问地址 `https://<用户名>.github.io/<仓库名>/`。源码在 `main` 分支，产物在 `gh-pages` 分支（每次发布是一条独立提交，不带源码历史）。

**限制**：GitHub Pages 不读 `_redirects`，旧站的 `/cpzs`、`/QA`、`/gsjj`、`/lxwm` 靠 `404.html` 里的客户端跳转兜底（已实现）。要做真正的 301，得换 Netlify 或阿里云 CDN 层重写。

### 绑自有域名（redthundergame.com）

两种做法，任选：

1. **继续用 GitHub Pages**：仓库里放 `CNAME` 文件（内容 `redthundergame.com`），阿里云 DNS 加 `A` 记录到 GitHub Pages 的 4 个 IP，或 `CNAME www → <用户名>.github.io`；然后在 `build.ps1` 用根路径重新构建发布（`-BasePath "/"`，绑域名后是根路径）。
2. **换 Netlify / 阿里云 OSS+CDN**（境内需在现有备案下接入）：Netlify 直接吃 `_redirects`；阿里云要在 CDN 配 URL 重写规则替代 `_redirects`。

### 阿里云 OSS + CDN（境内方案）

OSS 开静态网站托管（默认首页 `index.html`、错误页 `404.html`），CDN 回源 OSS 并绑定域名；`_redirects` 无效，需在 CDN 里配 URL 重写规则。

## 八、当前占位（等真实资料）

- 客服邮箱 `redthundergame@gmail.com`、公司地址 `To be confirmed`；
- 产品型号 `RTK-90/75/65`、`RTM-*`、`RTA-*`、`RTC-*` 与各卡参数行；
- 每个 SKU 的产品图（现在 3 张通用图复用）；
- 联系表单仍是 `mailto:`，正式上线换 Formspree 或 Cloudflare Worker + Resend；
- 波兰店铺卡缺国旗（`flag-pl.png`），暂时复用购物车图标。
