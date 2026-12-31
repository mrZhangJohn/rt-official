# 进度与交接

> 这份文件解决一个问题：**换电脑 / 隔几天回来，怎么一眼接上**。
> 工程怎么建、怎么加页面、怎么发布，看 `README.md`；这里只记「做到哪、下一步、卡在哪」。

最后更新：2026-12-31

---

## 一、现在是什么状态

官网（`src/` → `dist/` → gh-pages）已经是**可以给客户看的样子**：中英双语 8 个页面、1 个真实产品详情页、亮色/暗色两套主题随系统切换。
工具（`public/keyboard-center/`）是**能连上设备、握手成功、读到首键**的程度，改键 UI 还没做。

线上：
- 英文 <https://mrZhangJohn.github.io/rt-official/>
- 中文 <https://mrZhangJohn.github.io/rt-official/zh-CN/>
- 键盘中心 <https://mrZhangJohn.github.io/rt-official/keyboard-center/>
  - 没有真机时加 `?mock=1` 用模拟设备，可跑完握手（会明确标注「非真机数据」）

---

## 二、已完成（按时间）

| 内容 | 说明 |
|---|---|
| 工程基线 | 零依赖静态站，`build.ps1` 构建、`publish.ps1` 发布、`tools/verify.ps1` 门禁；不用 npm |
| 多语种 | `src/data/i18n/{en,zh-CN}.json` 各 170 条，严格对齐；en 占根路径，zh-CN 走 `/zh-CN` |
| SEO | canonical / hreflang / JSON-LD / sitemap（16 条 loc，48 条 hreflang 注解） |
| 公司法定信息 | 中英公司名、地址、`support@redthunder.online`、`redthundergame.com` |
| K84 产品页 | 面包屑 + 左图右栏 + 四组原生 `<details>` 抽屉 + 六条卖点；`assets/swatch.js` 配色切换（黑/白） |
| 删除音频与手柄品类 | 两个品类页、导航、页脚、首页卡片、词典 10 条 key 全部清掉 |
| 亮色主题 | 跟随系统 `prefers-color-scheme`，无 JS；`tokens.css` 用 `light-dark()` 双端，旧浏览器退回暗色基线 |
| 对比度合规 | 亮/暗各 13 项实测全部过 AA；`tools/contrast.py` 可回归 |
| 品牌字 | 去掉闪电图标，`RedThunder` 纯红字 19px（19px/800 才够 WCAG 大字号档） |
| 键盘中心协议层 | `keyboard-center/via.js`：VIA 命令码 + 32 字节报文 + 串行队列 + Mock 传输 |

最近几个提交：`079db9e`（协议层）、`11348b2`（品牌字）、`d0f9abc`（亮色主题）。

---

## 三、下一步（等拍板）

**键盘中心，二选一：**

1. **矩阵调试视图**（推荐，零前提下就能做）
   按 `rows × cols` 网格铺出原始 keymap，每格显示十六进制键值，可切层。
   对固件调试直接有用：能一眼看矩阵扫描的 row/col 顺序、有没有错位、EEPROM 存得对不对。

2. **改键 UI**
   卡在一个前提：需要 K84 的**矩阵定义**——rows、cols，以及每个物理键对应的 `(row, col)`。
   VIA 靠键盘定义文件做这个映射，不能靠视觉布局猜，猜错会改到隔壁键上。

**官网，可选：**

- 首页目前只有键盘、鼠标两张品类卡，是否补第三个品类（键鼠套装？）未定
- `redthunder.online` 要不要 301 到 `redthundergame.com` 未答复
- `keyboard-center` 现在还是单文件 42 KB，继续加功能前应拆成 `index.html + app.js + center.css`

---

## 四、挂起项（等外部输入）

| 项目 | 卡在什么 |
|---|---|
| 图片 WebP 转码 + 400w 档 | 等设计部图样，不能先转 |
| K84 细节图（键帽特写/背光全亮/接收器收纳位） | 待拍或待设计部产出，详情页图库位还空着 |
| 店铺国旗圆标 | 现用 200×200 透明 PNG 偏淡，亮色主题下几乎看不见，等设计部换 |
| 阿里云部署 | 路线已定：先在 GitHub Pages 跑成功，最后全切替换旧站；`redthundergame.com` 现在 CDN 上还指旧站 |
| hero / 卖点图里的耳机与手柄实物 | 品类已删但图里还有实物，访客会误以为卖这些，待决定「修图 / 重裁 / 等新场景图」 |
| `tools/i18n-status.ps1` | 词条使用情况与过期检测，一直没做 |

---

## 五、换电脑怎么接上

**代码和素材都在仓库里，丢不了**：`src/`（源码、文案、词典）、`src/assets/orig/`（16 个产品原图）、`public/`、`tools/`、脚本全入库。
`dist/`、`shots/`、`*.zip` 是本地产物，重新跑就有。

```powershell
# 1. 取代码（先用 HTTPS，免配密钥）
git clone https://github.com/mrZhangJohn/rt-official.git
cd rt-official

# 2. 装两个 Python 包（截图 tools/shot.py、对比度 tools/contrast.py 要用）
pip install websocket-client pillow

# 3. 本地构建 + 预览
.\build.ps1 -OutDir dist -BasePath "/rt-official/"
python tools\serve.py --dir dist --base /rt-official/ --port 8097
```

**发布需要推送权限**，二选一：

- 生成 SSH key 并加到 GitHub（一次配好，之后 `publish.ps1` 直接能用）：
  ```powershell
  ssh-keygen -t ed25519 -C "your@email"
  Get-Content $env:USERPROFILE\.ssh\id_ed25519.pub   # 贴到 GitHub → Settings → SSH keys
  ```
- 或改用 HTTPS + Personal Access Token：
  ```powershell
  git remote set-url origin https://github.com/mrZhangJohn/rt-official.git
  ```

依赖版本（本机实测可用）：PowerShell 7.6.4、Python 3.13.16、websocket-client 1.9.2。
PowerShell 7 是必须的，Windows 自带的 5.1 跑不了脚本。

**注意目录不同**：本机工程在 `D:\RAY\Projects\DouBao\site`，换机器路径可能不同，脚本里都用 `$PSScriptRoot`，不写死绝对路径，放哪都行。

---

## 六、新会话怎么让我接上

登录同一个豆包账号，长期偏好（回复风格、技术结论要可核查等）会跟着账号走；
但**这次对话的具体细节不会自动带到新会话**。所以到新电脑后，第一句话这样说就行：

> 读一下仓库里的 PROGRESS.md，接着做

我会读这份文件 + `README.md`，然后从「下一步」继续，不需要你重新交代背景。

---

## 七、几条已经踩过的坑（别再踩）

- **headless Edge 的 `--screenshot` / `--dump-dom` 无输出**，必须走 CDP；用 `tools/shot.py`（已封装，支持 `--full`、`--eval`、`--scheme`）
- **子路径部署**下 `data-img` / `data-imgset` 要加前缀，`build.ps1` 的 `Add-BasePath` 已处理，新增带图的属性记得同步加进去
- **色卡切图**靠 `load` 事件恢复不透明可能卡在半透明，`swatch.js` 里有 700ms 兜底定时器
- **WebHID 的 `inputreport` 是异步事件**，多个请求并发会互相吃报文，`via.js` 里是串行队列 + 1.2s 超时
- **`npm install` 已明确否决**，全站零依赖，不要引入构建链
- **不要整块重绘已认可的视觉**，改外观前先小样确认
