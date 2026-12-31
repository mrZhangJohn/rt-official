# 待填内容清单（自动生成，随时可重新跑）

> 生成方式：`pwsh -File .\tools\content-report.ps1`
> 每一条「硬编码文案」= 现在写死在页面里、切换语言时不会跟着变。
> 处理办法：给它加 data-i18n 属性（值为词条 key），再到 `src\data\i18n\<语种>.json` 里补同 key 的译文——构建时自动写进 HTML。
> 语种清单见 `src\data\locales.json`；加语种 = 新建一个 json + 加一行，不改代码。

## 一、必须替换的占位内容

| 项 | 现在 | 位置 | 说明 |
| --- | --- | --- | --- |
| 产品型号 | RTK-90 / RTK-75 / RTK-65 / RTM-* / RTA-* / RTC-* | keyboards / mice / audio / controllers | 我按配列起的占位名 |
| 产品规格 | 各产品卡下方参数行 | 同上 | 需要真实参数 |
| 产品图 | 3 张通用场景图复用 | img\ | 每个 SKU 一张 |
| 联系方式表单 | action=mailto | contact.html | 已指向 support@redthunder.online；建议换 Formspree 或 Worker+Resend 做服务端收信 |
| 欧盟合规页 | 无 Impressum / Privacy / Terms | 全站 footer | 开德语/法语站前必须补 |

已完成：客服邮箱（support@redthunder.online，域名 MX 已挂阿里云企业邮箱）、公司地址（龙岗区坂田街道万科城社区百瑞达大厦 C 座 2215 室）、Organization 结构化数据（含 email / PostalAddress / contactPoint）。

## 二、各页硬编码文案（需接 data-i18n）

### about.html（5 处）

- [ ] Engineering
- [ ] Firmware in-house
- [ ] Distribution
- [ ] Ten marketplaces
- [ ] Company

### audio.html（15 处）

- [ ] Headset · 50 mm
- [ ] RTA-50
- [ ] USB / 3.5 mm
- [ ] Detachable mic
- [ ] Inline volume + mute
- [ ] Headset · ultra-light
- [ ] RTA-Air
- [ ] 3.5 mm only
- [ ] Fabric ear pads
- [ ] Fold-flat cups
- [ ] Desktop
- [ ] RTA-Desk
- [ ] USB / AUX / BT
- [ ] Headphone jack on front
- [ ] Volume knob

### contact.html（8 处）

- [ ] support@redthunder.online
- [ ] support@redthunder.online
- [ ] redthundergame.com
- [ ] Name
- [ ] Email
- [ ] Store / order number
- [ ] Message
- [ ] Send

### controllers.html（15 处）

- [ ] Pro · wireless
- [ ] RTC-Pro
- [ ] PC / Android / Switch
- [ ] Back buttons + trigger locks
- [ ] 1000 mAh, USB-C
- [ ] Standard
- [ ] RTC-One
- [ ] USB-C braided cable
- [ ] Hall-effect sticks
- [ ] Gyro on Switch
- [ ] Mobile
- [ ] RTC-Grip
- [ ] Bluetooth / 2.4G
- [ ] Fits 6.1–7.1 inch phones
- [ ] Pass-through USB-C

### downloads.html（6 处）

- [ ] Recommended
- [ ] Chrome / Edge / Opera · Windows · macOS · Linux
- [ ] Firmware
- [ ] Utility
- [ ] Why a web tool
- [ ] No 200 MB installer, no admin rights

### index.html（1 处）

- [ ] RedThunder

### keyboards.html（14 处）

- [ ] K84 Wireless Combo
- [ ] RTK-75 Wireless
- [ ] Hot-swap · ISO/ANSI
- [ ] USB-C / 2.4G / Bluetooth
- [ ] QMK-compatible firmware
- [ ] Firmware &gt;&gt;
- [ ] RTK-65 Low-profile
- [ ] Low-profile hot-swap
- [ ] USB-C wired
- [ ] White / black
- [ ] Ask support &gt;&gt;
- [ ] Common to every board
- [ ] Same firmware, same configurator
- [ ] Open Keyboard Center

### mice.html（13 处）

- [ ] Wireless · 58 g
- [ ] RTM-Pro
- [ ] 26,000 DPI · 650 IPS
- [ ] 80 M click switches
- [ ] USB-C fast charge
- [ ] Wired · 62 g
- [ ] RTM-Lite
- [ ] 26,000 DPI
- [ ] 1 kHz polling
- [ ] Matte / gloss finish
- [ ] Coming next
- [ ] Next release
- [ ] Ask support &gt;&gt;

### product-k84.html（12 处）

- [ ] K84 Wireless Combo
- [ ] K84 Wireless Combo
- [ ] Layout
- [ ] Connection
- [ ] Battery
- [ ] Runtime
- [ ] Sleep
- [ ] Keyboard light
- [ ] Mouse light
- [ ] Key lifetime
- [ ] Keycaps
- [ ] Mouse weight

### support.html（2 处）

- [ ] Still stuck?
- [ ] Send the details, get a real answer

---

硬编码合计：**91 处**；词典现有词条：**181 条 × 2 语种**（en / zh-CN）。
