# v1.0.2 提交与发版说明

版本：1.0.2（build 5）· 类型：八机身画质与光学管线大版本更新 · 无需新内购、无需修改隐私标签

---

## 1. 核心更新概览

| 模块 | 更新内容 | 关键指标 / 收益 |
|---|---|---|
| **八机身完整矩阵** | 新增 **POCKET N1（彩色负片）**、**POCKET H1（中画幅中性）**、**POCKET P3（空气感柔光）**，连同 A7 / A8 / C1 / N2 / M1 共 8 台机身 | A7 / A8 维持免费，其余 6 台全部包含于既有 Full 一次性解锁，不增设二次付费 |
| **场景光自适应（P3）** | 接入 EXIF APEX `BrightnessValue` 与实时曝光三角 `ev100`，在 EV 8.5→11.5 连续淡入白天曲线并减半柔光雾化 | 室内保留奶油空气感，正午实拍亮度差由 `+6.4 L*` 收敛至 `+0.38 L*`，彻底告别白天发灰 |
| **高光保色相软肩** | `shoulderCube` 升级为线性等色相比例压缩 + 按机身向白点收色度 + 受光肤色护盾 | 消除暖橙/亮蓝高光色相扭曲与纯红衣物糊块；C1 白场 ≤248、其余 ≤251，零新增 GPU 通道 |
| **色彩门控与肤色保护** | 补齐 `tealGate`（N1 湖水减红提纯）、`magentaGate`（C1 暗部去品红杂光），并新增空间人脸软遮罩 × `18°–33.6°` 记忆肤色走廊 | 恒定明度纠偏零光圈；清除 N2 绿偏与 C1 暗部冷偏往人脸爬升，不误伤橙墙/木纹 |
| **感知空间暗部与低反差锚定** | `lumaContrast` 迁至感知 sRGB 0.46 枢轴；新增 `SceneToneAnchor` 低反差条件分支（`span < 0.74` 软介入 + 0.5s 预览平滑） | 打开暗部过渡层次（H1 ColorChecker ΔE2000 4.25→3.03）；阴天平光自动撑开中段反差，标准场景零回归 |
| **银盐颗粒与防二次锐化** | 感知 sRGB SoftLight 中灰峰值颗粒 + 降权数码锐化；直闪快门下限 1/45s 保护 | 消除人脸边缘白边光晕与暗衣白点雪花，暗光直闪防手抖拖影 |
| **渲染稳定与取景一致** | 成片串行队列 `FrameRenderQueue` + 失败回退原片保底；Moment 视频与胶卷备份流式化；50mm 等比裁剪 + 2.5″ CCD 扫描线预览 + 印样导出 | 消除快速连按峰值 OOM 与丢片风险，取景器与成片色温/帧幅/高光高度一致 |

---

## 2. App Store「此版本新增」（What's New）

**English**
> Welcome to Pocket CCD 1.0.2 — the 8-Body Film & Optics Update:
> • Three new camera bodies (included free for Full unlock owners): POCKET N1 (Color Film), POCKET H1 (Medium-Format Neutral), and POCKET P3 (Soft Glow with daylight-adaptive mist and tone).
> • Hue-preserving highlight rolloff: Bright skies, neon lights and saturated clothing now roll smoothly toward white without colour twisting or flat clipping.
> • Cleaner portraits and richer colour separation: Spatial face protection keeps skin natural under mixed and green-tinted light, while dedicated teal and magenta gates purify water and shadows.
> • Smarter flat-light contrast: Overcast and indoor frames gain subtle midtone depth automatically without crushing film blacks.
> • 2.5″ CCD LCD Preview, direct-flash anti-shake shutter guard, Contact Sheet export, and faster, more reliable capture rendering.

**简体中文**
> 欢迎体验 Pocket CCD 1.0.2 八机身与光学画质更新：
> • 新增三台机身（已购买完整版用户直接解锁）：POCKET N1（彩色负片）、POCKET H1（中画幅中性色调）与 POCKET P3（空气感柔光，支持室外强光自适应收雾与压中调）。
> • 高光保色相软滚降：亮蓝天、霓虹灯与高饱和衣物平滑向白场过渡，告别数码色相偏移与高光死色块。
> • 空间人脸肤色保护与专色提纯：在混光与绿偏夜景下自动守住自然肤色且不误伤背景，同时单独提纯湖水青色与阴影杂光。
> • 阴天平光自动去灰：低反差场景自动微调中段反差，保留胶片哑光黑位同时让画面更通透。
> • 新增 2.5″ 复古 CCD 液晶扫描线预览、直闪防抖快门保护、四比例印样排版导出，并全面加固连拍渲染稳定性。

**繁體中文**
> 歡迎體驗 Pocket CCD 1.0.2 八機身與光學畫質更新：
> • 新增三台機身（已購買完整版用戶直接解鎖）：POCKET N1（彩色負片）、POCKET H1（中片幅中性色調）與 POCKET P3（空氣感柔光，支援室外強光自適應收霧與壓中調）。
> • 高光保色相軟滾降：亮藍天、霓虹燈與高飽和衣物平滑向白場過渡，告別數位色相偏移與高光死色塊。
> • 空間人臉膚色保護與專色提純：在混光與綠偏夜景下自動守住自然膚色且不誤傷背景，同時單獨提純湖水青色與陰影雜光。
> • 陰天平光自動去灰：低反差場景自動微調中段反差，保留膠片霧面黑位同時讓畫面更通透。
> • 新增 2.5″ 復古 CCD 液晶掃描線預覽、直閃防手震快門保護、四比例印樣排版匯出，並全面加固連拍算圖穩定性。

---

## 3. 审核备注（Notes for Review）

> Pocket CCD 1.0.2 expands the camera lineup to 8 bodies (adding N1 Color Film, H1 Medium Tone, and P3 Soft Glow — all included free for existing Full unlock purchasers with no new IAPs) alongside on-device optical imaging improvements (hue-preserving highlight rolloff, adaptive daylight mist/tone for P3, spatial face colour protection, and low-contrast tone anchoring).
> All captures and Vision face-box probes remain 100% offline and processed on-device. No accounts, ads, or tracking SDKs are included.

---

## 4. 发版前核验清单

- [x] 八机身画质门禁：ColourGate / SceneToneAnchor / SpatialSkinProtection / HighlightProtection / LookCalibration / N2SkinCalibration / SkinAcrossLooks / PreviewParity / RealCaptureParity / H1 & P3 acceptance 全部通过。
- [x] 真机 P3 日光同机位验证：EV 11.4 下 P3 与 A7 亮度差 +0.38 L\*，中调收住、高光通透。
- [x] 多语言完整性：`Localizable.xcstrings` 692 个键值完整覆盖英、简、繁三语。
- [x] 付费权限一致性：免费机身（A7, A8）保持可用，其余 6 台机身（C1, N2, M1, N1, H1, P3）受 Full 权限保护。
- [ ] 真机最终确认拍摄：安装 Release 签名包，补拍一组阴天/平光与混光人像样张复核 P0 / P1b / P2 表现。
