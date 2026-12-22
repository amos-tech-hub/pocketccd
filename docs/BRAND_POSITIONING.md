# Aurel 品牌定位

当前定位为 iPhone 上的 RAW、胶片与 CCD 相机。产品线覆盖 22 款机型、24P CINE 和可分享的胶片配方。以下保留 12 月 2 日以 Pocket CCD 为名的增长方案。

> **版本：** v1.0（2026-12-02）
> **目标：** 从「夜拍直闪工具」升级为长期可持续的独立相机品牌——**把真正经过色彩校准的经典口袋相机，装回你的 iPhone。**

---

## 1. 品牌顶层定位（Brand Strategy）

### 一句话核心定位
- **不是**「扔掉你的专业相机」，而是**「不用花几千块买溢价二手 CCD / GR3 / G7X，你的 iPhone 本来就是一台真正校准过的口袋相机」**。
- 抢占的心智不是单反/微单，而是 **「每天揣在兜里的经典口袋随身机（Pocket Camera）」**。

### 全平台统一 Slogan（克制 + 重复）
- **英文主 Slogan：** `Real camera color, in your pocket.`
- **英文长句（用于官网 / PH / 简介）：** `Skip the $800 digicam. 18 ColorChecker-calibrated pocket cameras, live in your iPhone viewfinder.`
- **中文主 Slogan：** `装进口袋的真相机色准。`
- **中文长句（用于小红书 / 商店页）：** `不用花几千块买溢价 CCD，你的 iPhone 就是一台实测校准的口袋相机。`

### 竞争生态位（为什么不是下一个 Dazz Cam / Halide）
- **Dazz Cam / OldRoll**：复古玩具滤镜大杂烩（好玩、偏情绪，但滤镜感重、订阅套路多）。
- **Halide / Mood.camera**：极客摄影工具（专业克制，但门槛偏高或定价贵）。
- **Pocket CCD 的空白位**：**「反滤镜的口袋直出相机」**——既有科学色准的克制与真实，又有按下快门即成片的轻松与仪式感。

### 四大品牌支柱（Brand Pillars）
1. **实测色准，拒绝廉价滤镜（Calibrated, Not Filtered）**
   18 台经典机身基于 24 色卡（ColorChecker）实测高光滚降、暗部密度与直闪肤色，解决 iPhone Smart HDR 发灰发平、过度锐化。
2. **全天候口袋机，不止夜拍直闪（Daylight to Midnight）**
   白天日常/旅行（A70 Warm Daily、NC Classic Neg、BW Silver Mono）+ 夜晚直闪聚会（IX8 Party Flash），覆盖全天 100% 拍摄场景。
3. **24 张胶卷仪式感（24-Frame Pocket Roll）**
   对抗现代人「一晚拍 200 张废片从不回看」的焦虑，选片、写注记、导出 9:16 接触印相单（Contact Sheet），形成强记忆点与自发分享资产。
4. **尊重用户的独立品牌价值观（Private & Fair）**
   100% 本地离线处理、无需注册登录、无云端上传；A7 永久免费 + 其余 17 台免费试拍 6 张全分辨率 + 透明一次买断（无强迫订阅）。

### 品牌禁忌（What We Never Do）
- 不喊浮夸口号（如「干掉单反」「全网最强滤镜」）。
- 不把自己窄化为「夜拍直闪 App」或「Y2K 滤镜包」。
- 不在商店截图里堆价格标签或第三方相机品牌 Logo。

---

## 2. App Store 元数据重构（EN + zh-Hans）

> 严格遵守 Apple 30 / 30 / 100 字符上限，避免关键词重复浪费。

### 美区 / 英文主市场（`en-US`）
- **App Name (29/30):** `Pocket CCD: Retro Film Camera`
- **Subtitle (28/30):** `18 Calibrated Pocket Cameras`
- **Promotional Text (可随时热更，不需发版):**
  `Real camera color, in your pocket. 18 ColorChecker-calibrated CCD & film bodies — from sunlit daily rolls to 2000s direct flash. 100% on-device, Lifetime available.`
- **Keywords (97/100):**
  `digicam,y2k,vintage,disposable,fuji,ricoh,gr3,g7x,35mm,analog,flash,dazz,oldroll,roll,photo,video`
- **What's New 写法模板（禁止只写 "Fixed some bugs"）：**
  ```text
  What's new in 1.1.3:
  • Refined App Icon safe-area geometry for crisp iOS display
  • Faster shutter-to-preview pipeline across all 18 calibrated cameras
  • Stability & low-light flash improvements
  ```

### 中区 / 简体中文（`zh-Hans`）
> 修复目前中区副标题为空、回退显示「摄影与录像」以及更新日志为英文的问题。

- **App Name (21/30):** `Pocket CCD - 复古CCD与胶片相机`
- **Subtitle (18/30):** `18台实测校准口袋相机，直出无滤镜感`
- **Promotional Text:**
  `不用花几千块买溢价二手 CCD。18 台经 24 色卡实测校准的经典口袋机身，白天柔和直出、夜晚直闪不发蜡，支持 24 张胶卷与 100% 本地离线。`
- **Keywords (85/100):**
  `复古相机,老数码,卡片机,直闪,富士,理光,拍立得,一次性胶卷,胶片滤镜,dazz,oldroll,nomo,y2k,千禧,人像,夜拍,微单,平替,ccd相机`
- **What's New 写法模板：**
  ```text
  1.1.3 更新内容：
  • 优化应用图标圆角安全区，桌面与商店显示更精致
  • 提升 18 台校准机身的实时取景与快门成片速度
  • 修复若干细节问题，夜拍直闪更稳定
  ```

---

## 3. App Store 6 张截图叙事重排（对照 `store/copy-deck.json`）

**现有问题：** 当前 [copy-deck.json](file:///Users/adam/code/apple/PocketCCD/store/copy-deck.json) 的第 1、2 张全都在讲 `Direct Flash`，导致用户进页面第一眼以为 Pocket CCD 只是个「夜拍直闪工具」。

**新版品牌叙事顺序（先立品牌全天候定位，再用直闪做视觉爆点）：**

| 顺序 | 定位角色 | 英文 Title / Subtitle | 中文 Title / Subtitle | 画面建议 |
| :--- | :--- | :--- | :--- | :--- |
| **01** | **品牌定调（全天候真相机）** | **18 Calibrated Pocket Cameras.**<br>`Real CCD & film color, straight out of shutter.` | **18 台实测校准的口袋相机**<br>`CCD、胶片、中画幅，按下快门即成片` | 实体感取景器界面 + 白天高质量人像/街拍成片（一眼建立「天天都能用的相机品牌」心智） |
| **02** | **最强视觉钩子（直闪破冰）** | **2000s Direct Flash, Perfected.**<br>`Warm skin, soft bloom — Original vs. IX8.` | **告别发蜡直闪，还原 2003 CCD 质感**<br>`iPhone 原图 vs IX8 派对直闪直出对比` | 合并现有前两张的精华：经典夜拍人像前后对比（保留最强转化的视觉杀招） |
| **03** | **多场景广度（证明不止夜拍）** | **One Shot. Four Classic Bodies.**<br>`A70 Warm Daily · IX8 Flash · NC Film · BW Mono.` | **同一瞬间，四种经典机身色彩**<br>`白天扫街、夜景直闪、负片、银盐黑白` | 现有 `04-develop-looks` 2×2 网格，突出全天候可切换 + 保留原图无损重洗 |
| **04** | **信任壁垒（反滤镜差异化）** | **Measured. Not Generic Filters.**<br>`Calibrated against 24-patch ColorChecker charts.` | **24 色卡实测校准，拒绝廉价滤镜感**<br>`还原真实高光滚降与暗部胶片密度` | 18 台机身选择器或 ColorChecker 实测对照视觉（把技术护城河具象化） |
| **05** | **品牌仪式感（留存记忆点）** | **24-Shot Pocket Roll.**<br>`Curate your roll, add notes, export a 9:16 sheet.` | **24 张口袋胶卷，找回拍照仪式感**<br>`选片、写下日记，一键导出 9:16 接触印相单` | 现有 `05-pocket-roll` 真实照片墙 + 9:16 分享排版 |
| **06** | **价值观收口（降低付费阻力）** | **100% On-Device. No Subscription Trap.**<br>`Photos, Live Photos & video. No account needed.` | **100% 本地离线，无订阅绑架**<br>`支持照片、实况与视频，无需登录、支持买断` | 刚修好安全区的新拉丝钛金属图标 + 4 张隐私/买断信任卡 |

---

## 4. 全渠道分发策略（顶层统一，底层出尖刀）

所有渠道最终都导向同一个心智：**「装进口袋的真相机」**，但开场钩子按平台用户习惯拆分：

- **TikTok / Instagram Reels / 小红书（流量破圈层）：**
  - **钩子 1（直闪对比）：** `iPhone night flash vs. 2003 CCD shutter`（高完播、高评论）。
  - **钩子 2（盲测平替）：** `Before you spend $800 on a G7X or GR3...`（精准打中想买二手 CCD/卡片机的人群）。
  - **钩子 3（24 张胶卷 Vlog）：** `POV: bringing a 2003 pocket camera to dinner`（建立生活方式品牌感）。
- **Product Hunt / Reddit（口碑与种子用户层）：**
  - 主打 **ColorChecker 24 色卡校准 + 零云端隐私 + 透明买断制**，把产品头像同步更新为新版钛金属相机图标。
- **App 内自传播（长期免费增长飞轮）：**
  - **Pocket Roll 9:16 接触印相单** 与 **配方卡（Recipe Cards）** 保持克制、极简的「Pocket CCD · 机身代号」底边落款，让用户发小红书/IG Story 时自带高级品牌识别度，而不是丑陋的大水印。

---

## 5. 下一步执行清单（按优先级）

1. **立即执行（零开发成本）：**
   - 把 Product Hunt 产品头像换成新版 [PocketCCD-Icon-1024.png](file:///Users/adam/code/apple/PocketCCD/brand/PocketCCD-Icon-1024.png)，发布第一篇预热 Thread。
   - 在 App Store Connect 补全 **中区副标题 + 关键词 + 中英文 What's New**。
2. **随 1.1.3 发版同步上线：**
   - 带上已修复圆角安全区的新 [AppIcon-1024.png](file:///Users/adam/code/apple/PocketCCD/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png)。
   - 按第 3 节更新 [copy-deck.json](file:///Users/adam/code/apple/PocketCCD/store/copy-deck.json) 并重新生成中英双语 6 张 App Store 截图。
3. **持续沉淀品牌：**
   - 每月围绕 1 台经典机身做一次「实测校准故事 + 真实样张」内容，把 18 台机身沉淀成 Pocket CCD 独有的「口袋相机博物馆」内容资产。
