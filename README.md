# RedThunder 官网工程说明

零依赖静态站。只要 PowerShell 7 和 Python（仅用于本地预览），不需要 npm、不需要 Node 包。

## 一、日常命令

```powershell
cd D:\RAY\Projects\DouBao\site

pwsh -File .\build.ps1                    # 构建 -> dist\
pwsh -File .\tools\verify.ps1             # 质量门禁，失败会红字并返回非零码
pwsh -File .\tools\content-report.ps1     # 生成 TODO-CONTENT.md（还有哪些文案没接词典）

python -m http.server 8099 --directory dist   # 本地预览 http://127.0.0.1:8099/
```

验收小工具：任意页面加 `?selftest=1`，左下角浮层显示当前语言、页面标题、i18n 节点数、缺词条清单。
`?lang=en` / `?lang=zh-CN` 可直接锁定语言（会记进 localStorage），方便发给同事看某一语种版本。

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
│  ├─ data\strings.json   # 词典：en / zh-CN 两套，key 完全对齐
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
4. 文案节点写成 `<h1 data-i18n="xxx.title">Keyboards</h1>`，再到 `strings.json` 两个语种里各补一条；
5. 跑 `build.ps1` + `verify.ps1`，标题的 i18n key 会自动生成为 `title.xxx`（首页是 `title.home`）。

## 四、加一个语种

1. 打开 `src\data\strings.json`，复制 `"en"` 那一整段，改成 `"ja"`（或 `fr`、`de`），把 value 换成译文；
   **key 一字不改**，`verify.ps1` 会检查各语种 key 是否完全对齐。
2. 想让它出现在语言按钮循环里：改 `assets\i18n.js` 里的 `var ORDER = ['en','zh-CN']`（加 `'ja'`）。
3. 若要让搜索引擎真正收录该语种（而不只是运行时切换），后续再加“构建期多语种”：给 `build.ps1` 补一个循环，
   按语种渲染到 `dist\ja\...` 并互相加 `<link rel="alternate" hreflang>`。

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

产物是纯静态 `dist\`，两条路：

1. **Cloudflare Pages（境外，不用备案）**：Dashboard → Workers & Pages → Create → Pages → Upload assets → 拖 `dist` 进去 → 拿到 `xxx.pages.dev` → 绑 `redthundergame.com`。
   注意 `_redirects` 只有 Cloudflare/Netlify 认；同时把 404 页面设为 `404.html`（Pages 默认就找根目录的 404.html）。
2. **阿里云 OSS + CDN（境内，需在现有备案下接入）**：OSS 开静态网站托管（默认首页 `index.html`、错误页 `404.html`），CDN 回源 OSS 并绑定域名。
   `_redirects` 无效，需要在 CDN 里配 URL 重写规则（老的 `/cpzs`、`/QA`、`/gsjj`、`/lxwm`）。

## 八、当前占位（等真实资料）

- 客服邮箱 `redthundergame@gmail.com`、公司地址 `To be confirmed`；
- 产品型号 `RTK-90/75/65`、`RTM-*`、`RTA-*`、`RTC-*` 与各卡参数行；
- 每个 SKU 的产品图（现在 3 张通用图复用）；
- 联系表单仍是 `mailto:`，正式上线换 Formspree 或 Cloudflare Worker + Resend；
- 波兰店铺卡缺国旗（`flag-pl.png`），暂时复用购物车图标。
