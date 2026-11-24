# v1.0.2 提交与发版说明

版本：1.0.2（build 1）· 类型：功能与画质大版本更新 · 无需新内购、无需修改隐私标签

---

## 1. 核心更新概览

| 模块 | 更新内容 | 关键指标 / 收益 |
|---|---|---|
| **第 5 台新机身** | 新增 **POCKET N1（Color Film 彩色负片）** | Portra/Vision3 风格，微青暗部（Teal base lift）、暖奶油高光肩部；包含于 Full 解锁，不增设二次付费 |
| **高光肩部** | Smoothstep $C^1$ 连续三次曲线高光滚降替换非光滑阶段 | 拐点 0.60 斜率 1 衔接，白场斜率 0 软切，消除烈日天空与白衬衫断阶 |
| **防二次锐化** | 各机身 `sharpening` (0.05~0.14) 与 `noiseReductionSharpness` (0.06~0.10) 大幅降权 | 消除人脸、发丝反差边缘的生硬白色描边光晕 |
| **银盐颗粒重塑** | 基于亮度的三阶偏态颗粒模型 $f(L) = 0.10 + 3.70L - 3.80L^2$ | 峰值精确落在中灰区（$L \approx 0.49$），极亮区归零无灰雾，深暗部保留 10% 银盐质感 |
| **色彩分离** | 3D Foliage Separation Cube | 绿色植被（$g > \max(r,b)$）向青翠偏移，暖色皮肤（$r > g$）100% 保护，解决暗光人脸绿灰 |
| **直闪快门保护** | 闪光拍摄时强制快门曝光时间不慢于 $1/45\text{s}$ | 彻底根治暗光直闪人手抖动拖影问题 |
| **50mm 取景等比** | 取景管线中心裁剪实时对齐成片 | 50mm 模式下取景框预览与最终成像颗粒、光晕尺度等比一致 |
| **零分配 LUT 预热** | `LivePreviewPipeline` 初始化全量预热 3D 色彩查找表 | 取景器首帧零分配、无卡顿丢帧；Latest-only Mailbox 保证流畅 |
| **复古液晶仿真** | 设置新增「2.5″ CCD 液晶取景」模式 | 实时渲染细腻低分扫描线（Scanline），重现千禧年初经典卡片机 LCD 质感 |
| **电容充电啸叫** | 闪光拍摄物理合成回充高频啸叫音频（$2400 \to 7200\text{Hz}$） | 搭配两段式震动反馈，零外部音频资源依赖 |
| **印样排版闭环** | Contact Sheet 4 格式印样（Square / Story / Feed / TikTok） | 自动留出平台安全区，带机身编号与拍摄日期戳 |
| **CI 品质门禁** | 新增 `ImagingQualityGateTests` 自动化门禁 | 148 项测试全量通过，真实运行时间 85 秒，保证防假绿 |

---

## 2. App Store「此版本新增」（What's New）

**English**
> Welcome to Pocket CCD 1.0.2 — the Film & Optics Update:
> • Introducing POCKET N1 (Color Film): Our 5th camera body inspired by classic color negative stocks. Features creamy highlight latitude, cool teal shadow bias, and rich daylight depth (included for Full unlock owners).
> • Softer, halo-free rendering: Smoother highlight roll-off and refined edge rendering eliminate digital harshness and white halos.
> • Midtone film grain: Restructured grain density peaks naturally in midtones, keeping bright skies clean.
> • 2.5″ CCD LCD Preview: Optional vintage low-res scanline preview mode in Camera Setup.
> • Direct flash anti-shake clamp: Prevents slow shutter blur when shooting in dark environments.
> • Contact Sheet Export: Easily share your completed roll in classic 4-ratio contact sheet layouts.

**简体中文**
> 欢迎体验 Pocket CCD 1.0.2 胶片与光学更新：
> • 全新第 5 台机身 POCKET N1（彩色负片）：灵感源于经典负片胶卷，呈现温润奶油高光、微青冷调暗部与丰富层次（已购买完整版用户直接解锁）。
> • 去锐化与软高光：消除数码锐化白边，高光过渡更自然连续，烈日反光不再生硬断阶。
> • 真实银盐颗粒：重新构建胶片颗粒分布，主要集中在中灰调，纯净高光不再附着浮灰。
> • 2.5″ 复古 CCD 液晶取景模式：设置中可开启复古低分液晶扫描线，感受千禧年卡片机的液晶屏幕质感。
> • 闪光防抖快门保护：暗光直闪时限制快门下限，防止手抖重影。
> • 印样排版导出：拍满胶卷后一键生成经典底片冲印印样单（支持小红书、朋友圈等多种比例）。

**繁體中文**
> 歡迎體驗 Pocket CCD 1.0.2 膠片與光學更新：
> • 全新第 5 台機身 POCKET N1（彩色負片）：靈感源自經典負片膠卷，呈現溫潤奶油高光、微青冷調暗部與豐富層次（已購買完整版用戶直接解鎖）。
> • 去銳化與軟高光：消除數位銳化白邊，高光過渡更自然連續，烈日反光不再生硬斷階。
> • 真實銀鹽顆粒：重新構建膠片顆粒分佈，主要集中在中灰調，純淨高光不再附著浮灰。
> • 2.5″ 復古 CCD 液晶取景模式：設定中可開啟復古低分液晶掃描線，感受千禧年卡片機的液晶螢幕質感。
> • 閃光防手震快門保護：暗光直閃時限制快門下限，防止手抖重影。
> • 印樣排版導出：拍滿膠卷後一鍵生成經典底片沖印印樣單（支援多種社群分享比例）。

---

## 3. 审核备注（Notes for Review）

> Pocket CCD 1.0.2 adds a new camera body ("POCKET N1 Color Film") included free for existing Full unlock purchasers with no new IAPs, along with optical imaging refinements (smoother highlight shoulder curve, natural midtone grain, and de-sharpening adjustments).
> All captures remain completely offline and processed on-device. No accounts, ads, or tracking SDKs are included.

---

## 4. 发版前核验清单

- [x] 全机型渲染回归：`CCDLook.allCases` 6 款机身全部通过 148 项测试。
- [x] 门禁执行时长：85.035 秒，严格防假绿。
- [x] 多语言完整性：英、简、繁三语在 `Localizable.xcstrings` 中全部补齐。
- [x] 付费权限一致性：免费机身（A7, A8）保持可用，付费机身（C1, N2, M1, N1）受 Full 权限保护。
- [ ] 真机最终确认拍摄：安装 Release 签名包，实拍样张检验。
