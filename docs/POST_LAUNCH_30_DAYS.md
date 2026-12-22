# 上线后 30 天：把「上线」变成「可决策」

> Historical project reference. Its observations and figures apply to the revision studied. See [current implementation status](IMPLEMENTATION_STATUS.md) for Aurel 1.2.1.

日期：2026-11-19 · 前提：v1.0 已上线（$9.99 一次性，A7/A8 免费，C1/N2 属 Full）

---

## 0. 下一个目标是什么

不是「做更多相机」，也不是「买量」。是**用 30 天拿到三个数，决定加码还是收窄**：

| 要看 | 从哪来 | 现在 |
|---|---|---|
| 付费转化率（下载 → 付款） | ASC App Analytics + Sales and Trends | 未知 |
| 自然流量结构（搜索 / 浏览 / 推荐） | ASC App Analytics 的来源拆分 | 未知 |
| 口碑信号（评分数量、评分值） | App Store 评论区 | 0 条 |

没有这三个数，后面的定价、素材、功能全都只能靠猜。`docs/GO_TO_MARKET.md` 的 90 天计划已经写明：
每安装 LTV ≈ $0.10，美区 CPI $1.5–3.0，**买量亏 15–30 倍**，所以 30 天里唯一的增长引擎是
「自然搜索 + 分享」。这也是为什么第一优先级是**把分享回路补上**，而不是加功能。

---

## 1. 三件事，按顺序

### A. v1.0.1：质量 + 评分 + 分享（第 1 周）

| 项 | 为什么是现在 |
|---|---|
| C1/A8 调参（已改，待真机验收） | 上线版仍带着 8.19% 裁切与偏品红的皮肤；差评最可能来自这里 |
| 评分提示 | 已有：`ProductMetrics` 在第 5、20 次拍摄完成后 `requestReview()`（CameraScreen.swift:945），v1.0.1 不动它，只在提交前确认它没被静音 |
| 重新打开 IG Story 入口 | 代码还在（`SocialSharing.InstagramStoriesSharer`），只是结果页按钮被拿掉了；这是唯一能直接产出的分享回路 |
| 07-samples 商店截图 | 已在 `store/iphone/en/`，走 ASC 网页就能换，不用发版 |

验收：长椅+白衣、A8 高架、N2 夜拍四张跑过门槛（见 `docs/LOOK_TUNING_2026-11-19.md` §5–6）。

### B. 数据基线（今天就能开始，零代码）

1. **ASC App Analytics**：每天记一行——展示量、产品页浏览、下载、转化率、proceeds、来源占比。
   建一个 `docs/ASC_DAILY.csv`，14 天后才有判断价值。
2. **Search Ads $50 探针**（GTM 已批准的唯一直投）：只投 `flash camera`、`digital camera 2000s`、
   `ccd camera` 三个词，看真实 CPI 与安装→付费，跑满 $50 就停，不扩量。
3. **不引入 SDK**：App 的隐私页写的是「不发送产品分析到服务器」。要 D1/D7 就只能上
   TelemetryDeck 这类无个人数据的方案，但那样必须同步改 About/隐私文案——**这是产品决策，不是一个星期能顺手做的**，先不改。

### C. 内容与 ASO 引擎（第 2 周起）

| 渠道 | 30 天目标 | 素材 |
|---|---|---|
| Reel / Shorts / 视频号 | 同一条 11s 片三发；1 条 ≥2 万播放 | `store/social/2026-11-19/reel-pocketccd-11s.mp4` |
| IG / 小红书 | 4 张 4:5 轮播 + 单图拆发 | `store/social/2026-11-19/posts/` |
| 创作者寄送 | 10 个 5k–50k 粉小号履约 | 兑换码 + 寄样预算 ≤$100 |
| Apple Featuring | 提交 2 次（本月额度 4 次） | 一句话：直闪人像 + 接触印样 |
| PPO 截图测试 | 1 组 A/B：现有 01 首屏 vs 07 样张前置 | ASC 里建，不占发版 |

---

## 2. 判定线（Day 14 / Day 30）

| 指标 | Day 14 观察 | Day 30 决策 |
|---|---|---|
| 产品页转化率 | <1.5% 记下来 | <0.8% → **收紧免费层**（A8 也锁），而不是降价 |
| 下载量 | <500 → 流量问题，不是转化问题 | >3,000 → 内容引擎有效，加码同类素材 |
| 评分 | <5 条 | ≥20 条且 ≥4.6 → 进 ASO 文案；<4.3 → 先修体验再推广 |
| 收入 | — | 按 $9.99 与转化率反推，若 30 天 <$100，优先做分享回路而不是降价 |

`docs/REVENUE_MODEL.md` 的 Base 场景是 12 个月累计净收入 ≈ $11k；30 天看绝对值没意义，看**趋势斜率**。

---

## 3. v1.1 候选（第 3–6 周，按性价比）

1. **IG Story 完整回路**（已有一半代码）：分享出去的图带 App 水印 + 商店链接，这是唯一的免费获客环。
2. **接触印样长图/PDF 导出**：`MemoryFeatures.contactSheet` 已有渲染，缺一个「导出到相册/分享」入口。
3. **iCloud 备份**（backlog 未做）：换机不丢卷，直接影响留存与评分。
4. **第 5 台相机**：对 $9.99 买断的价值感提升最小，放最后。

明确不做：导入相册照片（Gloam 也不做，实拍是我们的纯度声明）、任意滤镜叠加、美颜。

---

## 4. 本周我能直接交付的

- [x] IG Story 开关（结果页第三个入口，仅当 Instagram 已安装时显示）
- [x] 版本号 1.0.1 / build 2
- [x] v1.0.1 提交包：`store/release/V1_0_1_NOTES.md`（三语更新说明 + 审核备注 + 提交清单）
- [x] `docs/ASC_DAILY.csv` 模板 + `scripts/asc_report.py`（周报与门槛判定）
- [x] Featuring 提名文案（英/中）+ 创作者外联 10 人画像与 DM 模板：`docs/marketing/FEATURING_AND_OUTREACH.md`
- [ ] 评分提示：已存在（第 5/20 次拍摄后触发），无需改动
- [ ] 真机四张验收 → 拿到数据即发 1.0.1
