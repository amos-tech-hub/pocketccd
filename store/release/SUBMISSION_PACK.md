# Aurel submission pack

| Current local release | Source |
| --- | --- |
| 1.2.1 (4), eight locales | [Release notes and submission context](ASC_1_2_1.md) |
| Product identity and capture features | [Implementation status](../../docs/IMPLEMENTATION_STATUS.md) |
| Purchase and review answers | [Review reference](APP_REVIEW_AND_PRIVACY.md) |

## Archived submission material

# Pocket CCD · 上架操作包

> Historical campaign material. For current release copy, see [Aurel 1.2.1](ASC_1_2_1.md).

生成：2026-11-18 23:25（Asia/Shanghai）
适用构建：**1.0.0 (1)** · Bundle `work.doublenine.pocketccd` · iPhone only · iOS 17+
售价：免费下载 + 一次性内购 **$9.99**

> 这份文件按 App Store Connect 的页面顺序排列。每个代码块都可以直接复制。
> 长文案的完整三语版本在 `store/release/APP_STORE_CONNECT_METADATA.md`，隐私/审核答复在 `store/release/APP_REVIEW_AND_PRIVACY.md`。

---

## 0. 提交前自检（现在就能确认的）

| 项 | 状态 |
|---|---|
| Release 配置编译 | ✅ 通过（xcodebuild Release，真机 target） |
| 单元测试 | ✅ 79 个 / 23 套件 |
| 商店截图 | ✅ 7 张 1206×2622，manifest 校验通过（第 7 屏为真机 A7 白天样张） |
| 营销 URL | ✅ `https://pocketccd.doublenine.work/` → 200 |
| 支持 URL | ✅ `.../support.html` → 307 → `.../support` → 200 |
| 隐私 URL | ✅ `.../privacy.html` → 307 → `.../privacy` → 200 |
| 内购产品 ID | `work.doublenine.pocketccd.full`（非消耗型） |
| 隐私清单 `PrivacyInfo.xcprivacy` | ✅ 已包含，UserDefaults `CA92.1`，无跟踪、无收集 |
| 头像/图标 1024 | ✅ `Assets.xcassets/AppIcon.appiconset` |

**只有你能做的三件事**：Apple Developer 团队签名有效、App Store Connect 建记录、内购记录创建并定价。

---

## 1. 新建 App（App Store Connect → 我的 App → ＋）

| 字段 | 填什么 |
|---|---|
| 平台 | iOS |
| 名称（Name） | `Pocket CCD` ← **唯一性在这一步验证**，被占就试 `Pocket CCD Camera` |
| 主要语言 | English (U.S.) |
| 套装 ID | `work.doublenine.pocketccd` |
| SKU | `pocketccd-001`（任意唯一串） |
| 用户访问权限 | 完全访问 |

建完后在「App 信息」里填：

| 字段 | 值 |
|---|---|
| 副标题（Subtitle） | `CCD Camera for Night Memories`（29/30） |
| 主要类别 | Photo & Video |
| 次要类别 | 留空 |
| 内容版权 | 不包含第三方内容（所有相机、色彩、界面为自有） |
| 年龄分级 | 见第 6 节 → 4+ |

---

## 2. 商店文案（英文，主语言）

**名称**
```
Pocket CCD
```

**副标题**
```
CCD Camera for Night Memories
```

**关键词**（99 字符，逗号后不要空格）
```
digicam,retro,vintage,y2k,flash,party,date stamp,point shoot,nostalgia,grain,disposable,analog,film
```

**推广文本**（可随时改，不用重新提审）
```
Pocket cameras with their own color, flash and noise — and new bodies keep arriving. Shoot direct-flash nights, collect a Pocket Roll, and keep every moment—processed on your iPhone.
```

**描述**
```
Pocket CCD makes direct-flash memories of friends feel like they came from a real early-2000s digital camera—not a filter added afterward.

Choose a pocket camera, frame the moment, and press the shutter. Each camera reacts differently to light, exposure and flash, with its own color, noise, bloom, date treatment and shutter character.

• FOUR DISTINCT CAMERAS
Shoot warm everyday memories on A7 · Warm 2003, crisp direct-flash nights on A8 · Party Flash, cool early-digital color on C1 · Cold Sharp, or textured no-flash scenes on N2 · Green Grain.

• BUILT FOR FRIENDS AFTER DARK
Flash Party captures a short burst and suggests a keeper on device. Flash Pair and Flash Sequence preserve every original while turning a moment into a shareable set.

• YOUR DAY, AS A POCKET ROLL
Collect 12 or 24 frames, add short notes, export a restrained contact sheet, or turn a roll into a vertical Pocket Day video.

• DIGITAL NEGATIVES
Every shot keeps the camera's untouched file, like a negative. Re-develop it with another camera later, or re-run a newer tuning on an old photo.

• A CAMERA, NOT AN EDITOR
Tap to focus, pinch to zoom, adjust exposure, switch physical lenses, use a date stamp, or import a photo. There are no beauty tools, feeds, accounts or filter marketplaces.

• PRIVATE BY DESIGN
Rendering, face and detail analysis, best-frame suggestions and roll organization happen on your iPhone. Pocket CCD does not require an account or send in-app product analytics to a developer server.

A7 and A8 are free to use. An optional one-time Pocket CCD Full purchase unlocks every other camera body, including the ones added later. There is no subscription.

Pick a camera. Press the shutter. Keep the night.

Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://pocketccd.doublenine.work/privacy.html
```

**此版本的新内容**
```
Pocket CCD's first release brings four fictional CCD cameras, direct-flash capture modes, Pocket Rolls, Pocket Moments, contact sheets and private on-device frame suggestions.
```

**支持 URL / 营销 URL / 隐私 URL**
```
https://pocketccd.doublenine.work/support.html
https://pocketccd.doublenine.work/
https://pocketccd.doublenine.work/privacy.html
```

> 简体/繁体文案（名称同、副标题、关键词、描述、新内容）见 `store/release/APP_STORE_CONNECT_METADATA.md` 的「简体中文」「繁體中文」两节，直接整段复制。

---

## 3. 截图（7 张，按顺序上传）

| 顺序 | 文件 | 这屏在讲什么 |
|---|---|---|
| 1 | `store/iphone/en/01-result.png` | 直闪成片，第一眼看到「这是相机不是滤镜」 |
| 2 | `store/iphone/en/02-camera.png` | 四台相机与名字（Warm 2003 / Party Flash / Cold Sharp / Green Grain） |
| 3 | `store/iphone/en/03-flash-party.png` | 三连闪选帧 |
| 4 | `store/iphone/en/04-roll.png` | 一卷与接触印样 |
| 5 | `store/iphone/en/05-moment.png` | 2 秒 Pocket Moment |
| 6 | `store/iphone/en/06-privacy.png` | 本机处理、无账号 |
| 7 | `store/iphone/en/07-samples.png` | 真机白天样张（A7）2×2，证明不是滤镜 |

- 规格：1206×2622、RGB、无 alpha（已校验）
- 第 7 屏素材来自 2026-11-19 真机 A7 白天样张；其中公园那张有可识别人物，上架前确认肖像授权
- 6.9 英寸槽位足够；**不需要额外尺寸**（Apple 允许只传最大尺寸）

---

## 4. 价格与销售范围

| 项 | 值 |
|---|---|
| App 价格 | 免费 |
| 内购价格 | **$9.99**（非消耗型，一次买断） |
| 销售范围 | 建议先选：美国、英国、加拿大、澳大利亚、日本、新加坡、香港 |
| 中国大陆 | **第二阶段**。中区前十门槛 2–3 万评分，纯自然量进不去，先靠内容 |
| 预购 | 不开（没有预热素材） |
| 发布方式 | 手动发布（审核通过后由你点发布） |

---

## 5. App 隐私（App Privacy）

**「此 App 是否收集数据？」→ 否**

理由（也是审核时的一致性依据）：

- 照片、视频、备注、胶卷、计数与偏好全部留在设备上；
- 定位只在用户开启 Location tag 时写进照片 EXIF，开发者不接收；
- 双机配对是设备间的直连传输，不经服务器；
- 内购状态来自 Apple，仅本地缓存；
- App 内无第三方 SDK、无广告、无跟踪。

**跟踪（Tracking）**：否。不要打开 ATT，也不要加 `NSUserTrackingUsageDescription`。
**隐私政策 URL**：见第 2 节。
**数据收集标签**：Data Not Collected。

---

## 6. 年龄分级问卷（结果应为 4+）

所有项目选 **无 / 否**：

- 暴力、武器、恐怖、性内容、裸体、粗口、酒精烟草毒品、赌博、抽奖箱、医疗建议
- 无限网页访问、用户间通信、公开聊天/社交信息流、公开用户生成内容、广告

两条 App 内说明（被问到时这样答）：

- 用户在本机生成照片，但 Pocket CCD 不托管、不发布公开 UGC；
- Paired Capture 是用户主动发起的设备直连，不是开放社交系统。

---

## 7. 内购（Monetization → In-App Purchases → ＋）

| 字段 | 值 |
|---|---|
| 类型 | Non-Consumable |
| 产品 ID | `work.doublenine.pocketccd.full` |
| 参考名称（内部） | `Pocket CCD Full` |
| 价格 | $9.99（其余地区用 Apple 自动换算） |
| 家庭共享 | **开启** |
| 审核显示名（EN，≤30） | `Pocket CCD Full` |
| 审核描述（EN，≤45） | `Unlock every camera body forever.` |
| 简体中文显示名 / 描述 | `Pocket CCD 完整版` / `永久解锁全部相机机身。` |
| 繁體中文显示名 / 描述 | `Pocket CCD 完整版` / `永久解鎖全部相機機身。` |

**审核截图**：`store/review/iap-paywall.png`（1206×2622，含 A7/A8 免费说明、C1/N2 锁定、`UNLOCK FOREVER · US$9.99`、`RESTORE PURCHASES`）。

**内购审核备注**
```
This non-consumable unlocks every other camera body permanently. A7 and A8 remain free.

To locate the purchase:
1. Complete onboarding and allow Camera access.
2. On the camera screen, tap the C1 or N2 camera card; or open Camera Setup → Pocket CCD.
3. The Pocket CCD Full paywall shows the localized App Store price and an UNLOCK FOREVER button.
4. Restore Purchases is visible on the paywall and in Camera Setup while locked.

No login is required. The app uses StoreKit 2 and recognizes only verified, non-revoked entitlements for product ID work.doublenine.pocketccd.full.
```

---

## 8. 审核备注（App Review Information）

联系信息用你自己的；备注粘贴这段：

```
Pocket CCD is an iPhone-only camera app with no login or account.

Core review path:
1. Launch the app and complete the three onboarding pages.
2. Allow Camera access to reach the live viewfinder.
3. A7 and A8 are free. Tap any locked camera card to open the Pocket CCD Full paywall.
4. Pocket CCD Full is the non-consumable StoreKit 2 product work.doublenine.pocketccd.full; it permanently unlocks every other camera body. Restore Purchases is available from the paywall and Camera Setup → Pocket CCD.
5. Capture a photo, then use Save to Photos or Share. Photos permission is add-only.
6. Open Pocket Roll from the top-right roll control to review local roll, contact-sheet and backup features.

Hardware notes:
- Simulator camera capture is unavailable; please review capture behavior on a physical iPhone.
- Available lenses, flash, manual exposure values and simultaneous front/rear Dual Memory depend on the device. Unsupported Dual Memory devices show a clearly labeled guided sequential fallback.
- Pocket Moment requests microphone access only when recording its optional two-second clip with sound.
- Paired Capture requests local-network access only when the reviewer opens the nearby-device feature.
- Location is off by default and is requested only if Location tag is enabled.

The app has no external purchase link, subscription, advertising SDK, account, social feed or developer-operated cloud photo service.
```

---

## 9. 出口合规（Export Compliance）

- App 只用 Apple 系统框架（含 MultipeerConnectivity 的加密会话），**没有自研加密算法**；
- 通常答案：**豁免**（仅使用操作系统内置加密）；
- 这只是经验判断，最终以归档包的实际情况和你账号下的声明为准。

---

## 10. 上传构建（Xcode）

1. 打开 `PocketCCD.xcodeproj`，Scheme 选 `PocketCCD`，设备选 **Any iOS Device (arm64)**；
2. `Product → Archive`（配置必须 Release）；
3. Organizer → `Distribute App → App Store Connect → Upload`；
4. 版本确认：**1.0.0 / build 1**（`MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`）；
5. 上传后在 ASC 的 TestFlight 里等处理完成（通常 5–15 分钟），先跑一次内部测试；
6. 回到 App Store 页面，把构建选为 1.0.0 (1)，填完第 2–9 节，提交审核。

---

## 11. 提交前最后 10 项

- [ ] 名称 `Pocket CCD` 已保存（若被占，用 `Pocket CCD Camera`）
- [ ] 内购记录存在、$9.99、已关联到该版本
- [ ] 沙盒账号在真机上完成一次购买 + 恢复购买
- [ ] 7 张截图按顺序上传，首屏是直闪成片；第 7 屏有可识别人物，确认肖像授权
- [ ] 隐私标签 = Data Not Collected；无 ATT
- [ ] 年龄分级 4+
- [ ] 审核备注已粘贴（含「模拟器没有相机」说明）
- [ ] 支持 URL 与隐私 URL 在浏览器无登录可打开
- [ ] 出口合规已答
- [ ] 发布方式：手动

---

## 12. 可能被拒的高频点（已规避，知道即可）

| 条款 | 常见原因 | 我们的状态 |
|---|---|---|
| 2.1 | 审核员无法验证功能 | 备注里给了完整路径；模拟器无相机已说明 |
| 2.3.1 | 隐藏功能/未说明的付费 | 免费/付费相机在首屏与描述里写明 |
| 3.1.1 | 站外支付链接 | 无 |
| 4.2 | 功能过于简单 | 四相机 + 卷 + 配对 + 本机渲染，描述已展开 |
| 5.1.1 | 权限说明不清 | 5 条 usage string 都写了具体用途 |
| 2.3.7 | 名称蹭词 | 名称无他人商标，关键词不含竞品名 |

---

## 13. 这份包里没有的东西

- 简体/繁体完整描述 → 在 `APP_STORE_CONNECT_METADATA.md`
- 审核与隐私逐条答复 → 在 `APP_REVIEW_AND_PRIVACY.md`
- Header / 搜索结果创意图（3840×1646 / 1920×1280）→ `store/creative/`，用于 Custom Product Page 或站外投放，**不是**提审必需


---

## 14. 简体 / 繁体文案（第二阶段用，可整段复制）

> 中区不放进首发；等英文区跑通后再开。这三块内容与 `APP_STORE_CONNECT_METADATA.md` 后半段一致，已按 ASC 字段整理。

## 简体中文

**名称 — 10/30**  
Pocket CCD

**副标题 — 11/30**  
复古数码相机与直闪回忆

**关键词 — 57/100 字符**  
`千禧,y2k,夜拍,派对,日期戳,颗粒,胶卷,朋友,怀旧,闪光灯,口袋机,直闪,夜景,直出,氛围感,胶片感,老相机`

**宣传文本**  
口袋相机各有自己的色彩、闪光与噪点性格，而且还在持续增加。拍下直闪夜晚，装进 Pocket Roll；所有处理都在你的 iPhone 上完成。

**描述**

Pocket CCD 让朋友间的直闪回忆，真正像来自一台 2000 年代初的数码相机，而不是拍完后盖上一层滤镜。

选一台口袋相机，构图，然后按下快门。每台相机都会随光线、曝光与闪光产生不同反应，拥有自己的色彩、噪点、高光光晕、日期样式和快门性格。

• 不断增加的相机机身
每台机身对光线、曝光与闪光的反应都不同，拥有各自的色彩、噪点、高光光晕与日期样式——从温暖日常、直闪夜晚、冷调早期数码、颗粒无闪，到中性黑白。新机身在后续更新中陆续加入。

• 为朋友的夜晚而生
Flash Party 连拍并在本机推荐一张好照片；Flash Pair 与 Flash Sequence 保留所有原片，也把一个瞬间整理成可分享的组合。

• 把一天装进 Pocket Roll
收集 12 或 24 张照片，写下短备注，导出克制的联系表，或生成竖屏 Pocket Day 视频。

• 数字底片
每张照片都保留相机未处理的原始文件，像一卷底片。之后可以换一台相机重新冲洗，也能用新的调校重跑旧照片。

• 是相机，不是编辑器
点按对焦、捏合变焦、调整曝光、切换实体镜头、添加日期戳，也可以导入照片。没有美颜工具、社交动态、账号体系或滤镜商店。

• 隐私优先
成像、面部与清晰度分析、最佳帧建议和胶卷整理都在 iPhone 本地完成。Pocket CCD 不要求注册账号，也不会把 App 内产品分析发送到开发者服务器。

A7 与 A8 永久免费。可通过一次性购买 Pocket CCD 完整版解锁 C1 与 N2；没有订阅。

选一台相机，按下快门，留下今晚。

---

## 繁體中文

**名稱 — 10/30**  
Pocket CCD

**副標題 — 11/30**  
復古數位相機與直閃回憶

**關鍵字 — 57/100 字元**  
`千禧,y2k,夜拍,派對,日期戳,顆粒,底片,朋友,懷舊,閃光燈,口袋機,直閃,夜景,直出,氛圍感,膠片感,老相機`

**宣傳文字**  
口袋相機各有自己的色彩、閃光與雜訊性格，而且還在持續增加。拍下直閃夜晚，裝進 Pocket Roll；所有處理都在你的 iPhone 上完成。

**描述**

Pocket CCD 讓朋友間的直閃回憶，真正像來自一台 2000 年代初的數位相機，而不是拍完後加上一層濾鏡。

選一台口袋相機，構圖，然後按下快門。每台相機都會隨光線、曝光與閃光產生不同反應，擁有自己的色彩、雜訊、高光光暈、日期樣式和快門性格。

• 不斷增加的相機機身
每台機身對光線、曝光與閃光的反應都不同，擁有各自的色彩、雜訊、高光光暈與日期樣式——從溫暖日常、直閃夜晚、冷調早期數位、顆粒無閃，到中性黑白。新機身在後續更新中陸續加入。

• 為朋友的夜晚而生
Flash Party 連拍並在本機推薦一張好照片；Flash Pair 與 Flash Sequence 保留所有原片，也把一個瞬間整理成可分享的組合。

• 把一天裝進 Pocket Roll
收集 12 或 24 張照片，寫下短備註，匯出克制的聯絡表，或產生直式 Pocket Day 影片。

• 數位底片
每張照片都保留相機未處理的原始檔，像一卷底片。之後可以換一台相機重新沖洗，也能用新的調校重跑舊照片。

• 是相機，不是編輯器
點按對焦、捏合變焦、調整曝光、切換實體鏡頭、加入日期戳，也可以匯入照片。沒有美顏工具、社群動態、帳號系統或濾鏡商店。

• 隱私優先
成像、臉部與清晰度分析、最佳影格建議和膠卷整理都在 iPhone 本機完成。Pocket CCD 不要求註冊帳號，也不會把 App 內產品分析傳送到開發者伺服器。

A7 與 A8 永久免費。可透過一次性購買 Pocket CCD 完整版解鎖 C1 與 N2；沒有訂閱。

選一台相機，按下快門，留下今晚。

---

## Ownership / final ASC fields

- Copyright: confirm the exact legal seller name before entering, for example `2026 DoubleNine`.
- SKU: suggested internal value `pocketccd-ios-1` (not customer-visible).
- Primary language: English (U.S.).
- Availability: decide countries/regions and release method in App Store Connect.
- License agreement: Apple Standard EULA unless a custom EULA is intentionally supplied.

## ASO rationale and first checkpoint

- Visibility: `CCD Camera for Night Memories` occupies the subtitle with the core category and use case while the keyword field targets adjacent intent (`digicam`, `retro`, `y2k`, `flash`, `party`, `date stamp`, `point shoot`, `disposable`, `analog`). No spaces after commas: Apple counts the whole field in characters, so stray spaces only burn budget.
- Conversion: the first sentence contrasts scene-responsive capture with post-applied filters; the first three screenshot messages prove direct-flash identity, multiple cameras, then Pocket Roll retention.
- Evidence: current competitor pages repeatedly use `retro`, `vintage`, `disposable`, `digicam`, `2000s`, `flash`, and `point-and-shoot`. Pocket CCD should own the narrower “CCD + direct-flash memories” promise rather than claim generic film emulation.
- Validation: after 2–4 weeks, review Search Ads search-term reports, product-page conversion and screenshot drop-off; replace low-impression keywords rather than changing all fields at once.

