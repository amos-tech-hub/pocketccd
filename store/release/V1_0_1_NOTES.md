# v1.0.1 提交说明

版本：1.0.1（build 2）· 类型：维护更新 · 无需新内购、无需改隐私标签

---

## 1. 改了什么

| 区域 | 改动 | 证据 |
|---|---|---|
| C1 · Cold Sharp | 白点 0.97→0.94、曲线顶点 0.965→0.945、EV +0.10→+0.04、色温 7200→6800、tint −7→−2、饱和 1.04→0.98、对比 1.22→1.18 | 真机白天样张高光裁切 8.19%（门槛 <2%）、肤色 R/G 1.84 |
| A8 · Party Flash | 曲线 toe (0.12, 0.05)→(0.12, 0.075)、`lumaContrast` 1.18→1.12 | 真机白天暗部 blk4 最高 14.1%（A7 同场景 0.3%） |
| 引擎 | 修掉 `lumaContrasted` 忽略 strength 的 bug（立方体曾硬编码 1.18，改参数无效） | 探针：改强度输出零变化 |
| 结果页 | 重新打开 Instagram Story 入口（仅当 Instagram 已安装时显示） | 代码一直保留，上线后按计划开启 |
| 商店截图 | 新增第 7 屏「Straight out of camera」真机样张 | `store/iphone/en/07-samples.png` |

未改：价格、免费层（A7/A8 免费、C1/N2 属 Full）、隐私标签、权限文案、Bundle ID。

## 2. App Store「此版本新增」文案

**English**

> Sharper whites and truer skin on Cold Sharp, deeper shadows on Party Flash. Instagram Stories sharing is back on the result screen. Your photos and purchases are unchanged.

**简体中文**

> 冷峻（C1）的白点与肤色重新校准，派对闪（A8）的暗部不再糊成一片；结果页重新支持分享到 Instagram 快闪。原有照片与购买不受影响。

**繁體中文**

> 冷峻（C1）的白點與膚色重新校準，派對閃（A8）的暗部不再糊成一片；結果頁重新支援分享到 Instagram 快閃。原有照片與購買不受影響。

## 3. 审核备注（Notes for Review）

> This is a maintenance update. Two camera profiles were re-tuned for daylight
> captures, and the Instagram Stories handoff on the result screen is enabled
> again. The handoff uses `instagram-stories://share` with our Meta app ID and
> only appears when Instagram is installed; nothing else changed, and no new
> data is collected.

## 4. 提交前检查

- [ ] 真机验收四张：C1 长椅+白衣（裁切 <2%）、C1 阴影肤色（R/G 1.15–1.5）、A8 高架（blk4 <6%）、N2 夜拍两张（`scripts/n2_night_acceptance.py` 全 PASS）
- [ ] Archive（Release，Distribution 签名），确认 1.0.1 (2)
- [ ] ASC 里换 6+1 张截图，第 7 屏排最后或按需前置
- [ ] App Store Connect「此版本新增」粘贴上面三语文案
- [ ] 审核备注粘贴 §3
- [ ] 出口合规：仍为「不需要」
- [ ] 发布方式：手动发布（发版当天再点，便于错开发帖）

---

## 5. 构建产物（2026-11-19 16:36）

| 产物 | 路径 | 校验 |
|---|---|---|
| Archive | `.build/PocketCCD-1.0.1.xcarchive` | `ARCHIVE SUCCEEDED`（Release，Distribution） |
| IPA | `.build/export/PocketCCD.ipa`（2.2 MB） | `CFBundleShortVersionString 1.0.1`、`CFBundleVersion 2`、`work.doublenine.pocketccd` |
| Debug 真机包 | 已 `devicectl` 安装 | `devicectl info apps` 显示 1.0.1 / 2 |
| 本地化 | IPA 内 `zh-Hans.lproj/Localizable.strings` | `"IG STORY" => "IG 快拍"` 已随包 |

上传两条路，任选：

1. **Transporter**（最快）：打开 Transporter → 拖入 `.build/export/PocketCCD.ipa` → 交付。
2. **Xcode Organizer**：Window → Organizer → Archives → 选 `PocketCCD-1.0.1` → Distribute App → App Store Connect → Upload。

> 本机没有 App Store Connect API Key（`~/.appstoreconnect/private_keys` 为空），所以命令行无法代传；
> 需要你登录的 Transporter 或 Xcode 走一次。

上传后：ASC → 该版本 → 粘贴 §2 三语文案、§3 审核备注、换 7 张截图 → 提交审核。
