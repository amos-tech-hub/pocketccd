# 首页改版 · 2026-11-25

> Design reference for the prototype in this directory. See the [current app specification](../../docs/PRODUCT_SPEC.md) for shipped scope.

用户选定方向 **B「一张照片，八种性格」**（原话选项：「B + 直接进相机（推荐）」），已落地到 Swift。
`before-img-6958.jpg` 是改版前的首启页（用户截图），`implemented/` 是三台模拟器的真机截图。

- 改版前：`before-img-6958.jpg`
- 改版后：`implemented/iphone-17.png`（402 × 874）、`iphone-17e.png`（390 × 844）、`iphone-17-a11y-xxl.png`（辅助功能大字号）
- 宽屏：`implemented/wide-landscape-1024x768.png`、`implemented/wide-portrait-834x1194.png`
- 三方向初稿：`board.png` 总览；`A-viewfinder.png` / `B-proof.png` / `C-cabinet.png`（HTML 在同名文件，双击可开）

第一屏（首次打开看到的那一屏）的三个真实初稿。尺寸锁定 430 × 932 pt，按 3× 渲染成 1290 × 2796（与用户手机同尺寸）。
样片全部来自本 App 自己的管线（`.tmp/compare/` 里同一张夜间原片的 A7 / N2 / M1 渲染），机身就是 `Assets.xcassets/CameraBody*` 的真机素材，没有用占位图或生成图。

## 落地结果（方向 B）

一页替代原来的三页引导：同一张夜片切成三栏（A7 暖 / N2 绿颗粒 / M1 银盐黑白），标题「一张照片，八种性格。」
＋ 三项事实（8 台机身 / 2 台免费 / 本地处理），底部固定一个 CTA「用 A7 拍第一张」，点一下直接进取景框。

改动：

- `ProductInfrastructure.swift`：`PocketOnboardingView` 重写为单页；删除 `OnboardingArtwork`（三页插图）。
  - 布局用 `ScrollView` + `safeAreaInset` 固定 CTA，小屏/大字号滚动而不裁字（旧版正是被裁的）。
  - 辅助功能字号下样片条只占 34% 高度，保证标题、正文、三项事实都在 CTA 之上。
  - 宽屏（`horizontalSizeClass == .regular` 或宽度 ≥ 700）走左右分栏：左边样片 + 说明，右边标题、三项事实、CTA；
    整个块垂直居中，样片保持自身比例（不裁切，三栏与标签始终对齐）。iPhone 是竖屏限定，
    所以这条路径只在折叠屏内屏 / 平板类宽面上出现。
  - 宽屏快照用 `ImageRenderer` 在 1024 × 768 与 834 × 1194 两个尺寸上渲出确认（临时测试渲完即删）。
- `Assets.xcassets/OnboardingProof.imageset`：1x/2x/3x 三档 JPEG 共 405 KB（一张已拼好的三栏图，
  运行时只贴一张，栏缝不可能错位）。
- `Localizable.xcstrings`：新增 15 个 key，en / zh-Hans / zh-Hant 三语齐全；同时清掉旧三页的 9 个死 key
  （三页标题/正文、`SKIP`、`CONTINUE`，以及旧插图里的 `AMBIENT   FLASH   REACTION` / `POCKET ROLL 01` / `06 / 24`），
  catalog 676 → 667；`START SHOOTING` 保留（`CameraScreen` 仍在用）。`LocalizationCoverageTests` 通过。
  另按 [`docs/LOCALIZATION_AUDIT_2026-11-25.md`](../../docs/LOCALIZATION_AUDIT_2026-11-25.md) 给 22 个
  只有英文/没有条目的用户可见串补齐了三语（选择、删除、保存、内购失败、多处无障碍标签等），
  日期水印格式串与品牌串保留英文。
- CTA 仍记 `ProductMetrics.record(.onboardingCompleted)`；首启默认机身就是 A7（`ShootingIdentity.defaultLook`），
  所以「用 A7 拍第一张」与真实取景框一致。

## 现状的问题（来自用户截图 IMG_6958）

1. 上半屏是一大片纯黑，唯一的视觉是 8 张卡片；标题和卡片之间的空关系不成立。
2. 标题「选择一台相机，而不是滤镜」在窄屏/大字号下横向溢出被裁掉，副标题同样被裁。
3. 三页引导 + 「继续」，用户要点 3 次才见到快门；相机类 App 的第一诉求是马上能拍。
4. 卡片只有色环和代号，看不出「这台相机拍出来什么样」——最该被看见的样片完全缺席。
5. 卡片把 8 台平铺，却没有说清免费 2 台 / 其余买断的商业模式。

## 六个候选，三个做实

做实的三个（上面三张图）：

| | 方向 | 主屏形态 | 签名处 | 数据/内容的形状 | 颜色回答什么 |
|---|---|---|---|---|---|
| A | 打开就是相机 | 取景框 | 压在灯光上的 8 环机身条 | 机身序号「第 1 台 / 8」 | 环的颜色＝机身性格 |
| B | 一张照片，八种性格 | 一张照片切三块 | 三块之间只有调色在变 | 同一曝光 / 三种机身 | 暖 / 绿 / 银盐，就是论点本身 |
| C | 先挑一台相机 | 机身陈列柜 | 选中那台亮起 + 它的样片 | 8 格货架 + 一句性格 | 选中态橙线＝正在用的机身 |

备选三个（一两句话，没做实）：**D 一天一卷** 把 Pocket Roll 的 24 格时间轴当首页；**E 样片墙** 用成片滑流替代说明文字；**F 开箱动画** 把机身装进卡槽的动效首页。

form 来自内容哪里：这台 App 卖的不是滤镜，是「8 台机身各自的性格」——所以 A 把机身条当取景框的一部分，B 把性格差异做成同一张照片的三块，C 把收藏做成柜子。

## 打磨记录（两轮，逐轮看原图）

**第一轮看到的最伤三处**
1. A：机身条和快门之间有一大块空洞，照片最亮的桥被压暗带盖住了。
2. B：三块只切到天空，三个机身的差别在暗部里看不出来；底部「8 台机身」块和 CTA 撞在一起。
3. C：机身柜和 CTA 之间空了 1/3 屏；副标题写成「六种性格」，与实际 8 台不符。

**改了什么**
- A：底部改成一条 flex 列（当前机身 → 8 环机身条 → 快门 → 微文案），机身条压到亮着的桥面上；渐变改到 62% 才压暗。
- B：取景上下移，只露灯光与桥面；三栏背景位移改成 0 / -143.4 / -286.8 精确切片；底部收成一行三项事实，CTA 独立在底部。
- C：柜子每格 142→150，样片 118→150，加一行「点机身换一台」的真提示填掉空洞；「八种性格」改对。

**第二轮**：三屏都不再有空洞，标题不再溢出，8 台机身/免费 2 台/本地处理三个事实都在首屏可读。

## 落地成本（SwiftUI）

- A：在 `CameraScreen` 上加首次进入的遮罩（`@AppStorage` 首启标记），机身条复用 `LookSelector` 的环样式；不需要新素材。
- B：新增单页 `PocketOnboardingView` 内容 + 随包 3 张样片（取景同机位，约 3 × 120 KB）；CTA 直接进相机并预选 A7。
- C：机身格用现有 `CameraBody*` imageset（8 个都在），样片同 B。

## 关键约束（实现时别丢）

- 中文字号：标题 ≥ 30 pt、正文 ≥ 12.5 pt，行宽 ≤ 330 pt；不允许 `fixedSize(horizontal:)` 导致溢出。
- 免费策略文案必须与 `ProductAccess` 一致（A7 / A8 免费，其余一次买断）。
- 样片必须来自真实管线渲染，不拿商店图的近似调色冒充。
