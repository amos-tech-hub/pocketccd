# H1 / P3 新增机身审查

> Historical project reference. Its observations and figures apply to the revision studied. See [current implementation status](IMPLEMENTATION_STATUS.md) for Aurel 1.2.1.

- 日期：2026-11-25
- 范围：`POCKET H1`（medium / "Medium Tone"）与 `POCKET P3`（glow / "Soft Glow"）两个新机身的配方、UI、素材、付费门禁、测试与文档
- 工作树状态：这两个机身的改动**尚未提交**（另一会话写入），审查基于当前工作树
- 结论：**集成完整、构建与现有测试通过，没有 P0**；但有两个发布前必须先处理的风险（未做参考图校准、机身素材来源/授权未记录）和一组本地化/文档/测试缺口

---

## 1. 验证结果

| 项 | 结果 |
|---|---|
| Debug 构建 | ✅ BUILD SUCCEEDED |
| Release 构建 | ✅ BUILD SUCCEEDED |
| 与 look 相关的 12 个 suite | ✅ 36 个用例通过 |
| `LookRenderCheck`（真实样本 × 全部 8 个 look） | ✅ 2 个用例通过（修掉一个测试断言后） |
| 新机身素材 | ✅ `CameraBodyH1` / `CameraBodyP3` 的 2x/3x PNG 均被 `UIImage(named:)` 命中，无 Asset Catalog 警告 |
| 样本目测 | H1 比 A7 更中性、绿色更收敛；P3 更亮、略冷、柔光更明显；两者可区分 |

测试期间发现并修正了一个**测试自身的断言 bug**：`LookRenderCheck` 原本要求渲染结果一定是 4:3，但竖拍样本的输出是 3:4，导致 104 条假失败（所有 look 都中招，不是新机身的问题）。已改为接受 4:3 或 3:4（[ProductInfrastructureTests.swift:2184](https://github.com/amos-tech-hub/pocketccd/blob/6b221de8165d7b21c643b1782ea745b80694739e/ProductInfrastructureTests.swift#L2184)）。这条修正目前也在工作树里、未提交。

---

## 2. P1：发布前必须处理

### P1-1 两个新机身没有参考图校准，也没有验收样本

- **证据**：
  - `calibration/color-science-report.json` 只有 `PocketCCD-A7/A8/C1/N2/N1/M1` 六台，没有 H1/P3。
  - `calibration/manifest.json` 的 charts/cube 也只覆盖旧机身。
  - [`CalibrationLab.swift:112-142`](https://github.com/amos-tech-hub/pocketccd/blob/6b221de8165d7b21c643b1782ea745b80694739e/CalibrationLab.swift#L112-L142) 的 `suggestedLook` 不会返回 `.medium` 或 `.glow`，即使用户打开 Pocket Lab，也没有任何场景会引导他用新机身拍校准片。
  - 测试只更新了付费列表和名字断言（[ProductInfrastructureTests.swift:23](https://github.com/amos-tech-hub/pocketccd/blob/6b221de8165d7b21c643b1782ea745b80694739e/ProductInfrastructureTests.swift#L23)、[:152](https://github.com/amos-tech-hub/pocketccd/blob/6b221de8165d7b21c643b1782ea745b80694739e/ProductInfrastructureTests.swift#L152)），没有 H1/P3 的专项验收。
- **影响**：H1/P3 的色温、tone knots、肤色/植被/天空偏移、红护强度、白点都是手调数字，没有经过旧机身那套「白卡 / 灰卡 / 肤色 / 钠灯 / 闪光 / 绿叶」的实测回归。通用测试只能证明「没有越界」，不能证明「和 A7/C1 一样达到可发布水准」。这是付费机身的核心卖点，属于发布风险。
- **建议**：
  1. 用现有 `calibration/` 图表矩阵跑 H1/P3 的白卡、肤色、绿叶、钠灯、闪光五类；
  2. 把结果写进 `color-science-report.json`，与旧机身并排；
  3. 在 `CalibrationLab.suggestedLook` 里给 H1/P3 各分配 2–3 个目标场景；
  4. 补 H1/P3 的验收阈值（白点、肤色 R/G、暗部色偏、高光裁切）；
  5. 在完成前，考虑把两个机身标为 experimental，而不是直接放进付费解锁。

### P1-2 机身素材的来源与授权没有记录

- **证据**：`Assets.xcassets/CameraBodyH1.imageset`、`CameraBodyP3.imageset` 是新增的 2x/3x PNG；`brand/README.md`、`docs/` 没有任何素材来源、生成方式或授权记录。H1 的外形接近 Leica Q（橙色快门、固定镜头），P3 接近 Fujifilm X100 类机身（顶部红色装饰环）。
- **影响**：如果这些图不是自研/自制或已获授权，存在 trade dress / 商标风险；App Store 审核也可能要求说明素材权利。旧机身也有同样问题，但新素材是这次新增的，应该在提交前补齐。
- **建议**：记录每张机身图的来源/生成方式/授权（或替换为自研渲染）；确认画面中没有品牌 logo、型号字样；在 `brand/` 下建一个 asset provenance 表。

---

## 3. P2：质量与一致性

### P2-1 H1 的「中画幅」定位与机身图不一致

- 文案写的是 “medium-format natural colour / 中画幅自然色彩”，但 `CameraBodyH1` 的机身图是一台固定镜头的紧凑机（更像 Leica Q），不是中画幅机身。P3 的 “portrait compact” 与机身图一致。
- 两种处理：把 H1 文案改成「中画幅色彩风格」而不是「中画幅机身」；或换一张真正中画幅形态的机身图。当前容易让用户和审核觉得名不副实。

### P2-2 SensorPassport 的新增文案没有本地化

- [`ExperienceViews.swift:1174-1207`](https://github.com/amos-tech-hub/pocketccd/blob/6b221de8165d7b21c643b1782ea745b80694739e/ExperienceViews.swift#L1174-L1207) 新增的 10 条 trait 全是硬编码英文（“Clean deep neutral shadows”、“Silky medium-format roll-off” 等），没有走 `String(localized:)`；中文界面会出现中英混排。
- 旧机身的同类文案也有这个问题，但新机身又增加了 10 条。建议统一包 `String(localized:)` 并补 zh-Hans/zh-Hant。

### P2-3 文档与注释过期

- [`README.md:10`](../README.md#L10) 仍写 “Five CCD cameras”，且只列了 A7/A8/C1/N2/M1（连 N1 都没列），现在实际是 8 台。
- [`CCDLook.swift:661`](https://github.com/amos-tech-hub/pocketccd/blob/6b221de8165d7b21c643b1782ea745b80694739e/CCDLook.swift#L661) 注释仍写 “all six looks”。
- `docs/LOOK_TUNING_2026-11-19.md`、`docs/FEATURE_INVENTORY_AND_MARKET_2026-11.md` 没有 H1/P3 的定位、卖点或验收记录。

### P2-4 两个新增本地化键为空

- `Localizable.xcstrings` 里 `"Couldn't restore purchases. Check your connection and try again."`（[:2916](https://github.com/amos-tech-hub/pocketccd/blob/6b221de8165d7b21c643b1782ea745b80694739e/Localizable.xcstrings#L2916)）和 `"Live Photo saved."`（[:6018](https://github.com/amos-tech-hub/pocketccd/blob/6b221de8165d7b21c643b1782ea745b80694739e/Localizable.xcstrings#L6018)）只有 key、没有 zh 翻译；中文用户会看到英文。和这次新机身无关，但同属当前未提交改动，顺手补掉。

### P2-5 强调色重复

- `CCDLook.accent` 里 H1 用 `.amber`（与 A7 相同），P3 用 `.pink`（与 N2 相同）。机身条上的圆点、付费墙卡片强调色会重复，削弱「8 台不同机身」的识别度。建议给 H1/P3 各自一个独特色（例如 H1 用暖铜、P3 用玫粉）。

### P2-6 缺专项测试与素材存在性测试

- 现有 `ProductAccessTests` / `CameraCopyTests` 已覆盖付费门禁和名字，但没有：
  - H1/P3 的校准/验收测试；
  - 8 个 `bodyAssetName` 都能被 `UIImage(named:)` 命中的测试（素材漏提交时 UI 会静默回退到矢量图）；
  - 新机身在 `lookDescription`/`sceneTag`/`proofMark` 的本地化断言。
- 建议至少补一条 `allCases.allSatisfy { UIImage(named: $0.bodyAssetName) != nil }`，防止素材没进包。

### P2-7 机身图的 360px 宽度一致

- H1/P3 都是 360×236/222，和其它机身一致；2x/3x 齐全，没有发现尺寸或透明通道问题。这条是确认项，不是问题。

---

## 4. 建议的上线顺序

1. **P1-1 校准**：H1/P3 进图表矩阵 + 报告 + `suggestedLook` + 验收阈值；不通过就不要进付费。
2. **P1-2 素材授权**：补齐 provenance，确认无品牌标识。
3. **P2-2 / P2-4 本地化**：SensorPassport 10 条 + 两个空 key。
4. **P2-1 / P2-3**：统一 H1 的「中画幅」文案与机身图，更新 README/注释/文档。
5. **P2-6**：补素材存在性测试和 H1/P3 专项验收。
6. **P2-5**：区分 H1/P3 强调色。
7. 提交新机身代码与素材（当前全部未提交），并跑一次全量测试 + 真机样本对比。

---

## 5. 结论

两个机身的代码集成是完整的：枚举、配方、红护、tone curve、UI 卡片、付费门禁、快门声、机身图、付费墙渐变、本地化名字/场景/描述都已接上，构建和 38 个相关测试通过，样本渲染肉眼可区分。

**但它们是「未校准的新配方」而不是「已验证的新机身」**。在完成 P1-1 的参考图校准和 P1-2 的素材授权确认之前，不建议直接作为付费机身发布。

---

## 6. 处理结果（2026-11-25 晚）

| 项 | 状态 | 证据 |
|---|---|---|
| P1-1 未校准 | ✅ 已处理 | H1/P3 已用标准 ColorChecker 实测并写入 `color-science-report.json`（H1 ΔE 4.25、P3 5.47；白平衡 0.998/0.998、0.998/1.011；白点 241.2/248.5）。`CalibrationLab.suggestedLook` 新增 4 个目标场景；新增 `NewLookAcceptanceTests` 六条门禁。细节见 [`LOOK_H1_P3_2026-11-25.md`](LOOK_H1_P3_2026-11-25.md)。**注意**：仍没有 H1/P3 对应的参考相机图表，当前是标准图表校准，不是「匹配某台中画幅」的校准。 |
| P1-2 素材授权 | ⚠️ 无法在仓库内解决 | 新增 [`brand/ASSET_PROVENANCE.md`](../brand/ASSET_PROVENANCE.md)，H1/P3 标为 **BLOCKED**，要求补来源/授权；PNG 无 tEXt/iTXt 元数据，无法从文件恢复生成方式。需要素材所有者确认后才能解除。 |
| P2-1 H1 定位/机身图 | ✅ 已处理 | 文案改为 “Medium-format-inspired colour / 中画幅风格色彩”，不再暗示机身是中画幅。 |
| P2-2 SensorPassport 未本地化 | ✅ 已处理 | 10 条新文案改为 `String(localized:)`，补 zh-Hans/zh-Hant。 |
| P2-3 文档/注释过期 | ✅ 已处理 | README 写为八台机身；`CCDLook` 注释改为 “every look”；新增 H1/P3 look notes。 |
| P2-4 空本地化 key | ✅ 已处理 | 两条 key 已补 zh-Hans/zh-Hant。 |
| P2-5 强调色重复 | ✅ 已处理 | 新增 `.copper`（H1）与 `.rose`（P3），不再复用 A7/N2 的颜色。 |
| P2-6 缺专项测试 | ✅ 已处理 | `NewLookAcceptanceTests`：ColorChecker 门禁、8 个机身素材存在性、H1/P3 肤色/中性色带。 |
| P2-7 素材尺寸 | ✅ 确认 | 360×236 / 360×222，与既有六台一致。 |
| 测试断言 bug | ✅ 已修 | `LookRenderCheck` 接受 4:3 或 3:4，不再对竖拍样本假失败。 |

**验证**：Debug / Release 构建通过；look 相关 30 个用例通过；`NewLookAcceptanceTests` / `CameraCopyTests` / `ProductAccessTests` / `LocalizationCoverageTests` 12 个用例通过；`LookRenderCheck` 2 个用例通过。

**仍待外部确认**：H1/P3 机身图的来源与授权（P1-2）。
