# 本地化审计 · 2026-11-25

> Historical project reference. Its observations and figures apply to the revision studied. See [current implementation status](IMPLEMENTATION_STATUS.md) for Aurel 1.2.1.

起因：清完旧三页引导的死 key 后，发现 `Localizable.xcstrings` 里有一批 key 只有 en 值或完全没有
localizations。逐个查了源码里的用法，按「技术串 / 真该翻译」分开，该补的补齐。

复现方式：读 `Localizable.xcstrings`，筛 `localizations` 为空的 key，再对每个 key 在 `*.swift` 里查调用点
（跳过 `.review/`、`.tmp/`、`.build*/`）。

## A. 真该翻译：已补 22 个（en / zh-Hans / zh-Hant 齐全）

| key | 出处 | zh-Hans |
|---|---|---|
| `ALL` / `NONE` | 胶卷选择头「全选 / 全不选」 | 全部 / 全不选 |
| `SELECT` | 进入多选 | 选择 |
| `EXPORT` | 导出预设 sheet 标题 | 导出 |
| `FILL` | 闪光模式读数（与 `OFF`→关闭 配对） | 补光 |
| `DELETE PHOTO?` | 删除确认 sheet 标题 | 删除照片？ |
| `Delete photo` | 操作行 + 无障碍标签 | 删除照片 |
| `This removes the photo from the roll on this iPhone.` | 删除确认说明 | 这张照片会从这台 iPhone 的胶卷里删除。 |
| `Photo deleted` | 删除完成的提示条 | 已删除 |
| `SAVE TO PHOTOS (%lld)` | 多选后的保存按钮 | 保存到相册（%lld） |
| `Saved %lld photos to Photos` | 保存完成提示 | 已保存 %lld 张到相册 |
| `Video saved.` | 视频保存提示 | 视频已保存。 |
| `%lld SELECTED` | 多选计数 | 已选 %lld |
| `TAP PHOTOS TO SELECT` | 空态提示 | 点击照片选择 |
| `Select photos` / `Cancel selection` | 多选按钮的无障碍标签 | 选择照片 / 取消选择 |
| `Aspect ratio, %@` | 画幅按钮的无障碍标签 | 画幅比例，%@ |
| `Screen fill light, %@` | 屏幕补光的无障碍标签（与 `Flash, %@`→闪光 %@ 配对） | 屏幕补光，%@ |
| `Double tap to switch aspect ratio` | 画幅按钮的无障碍提示 | 轻点两下切换画幅比例 |
| `AE/AF LOCK` | 取景框上的锁定状态牌 | AE/AF 锁定 |
| `The purchase couldn't be completed.` | 内购失败 | 购买未完成。 |
| `The purchase couldn't be completed. Check your connection and try again.` | 内购异常 | 购买未完成，请检查网络后重试。 |

术语沿用已有译法：相册 / 膠卷（zh-Hans）/ 相簿（zh-Hant）、保存 / 儲存、闪光 %@、画幅、补光。

## B. 保留英文：4 类共 6 个 key，不补翻译

| key | 为什么不翻 |
|---|---|
| `’26 11 20` / `11 20 ’26` / `20 11 ’26` / `20 11 21:34` | 日期水印的格式串，不是文案；`DateStampFormat` 由用户选样式，数字和 ’ 分隔符是构图的一部分 |
| `POCKETCCD` | 品牌名，作 `PocketAlert` 的标题 |
| `Pocket %@` | 机身命名（Pocket A7），品牌名的一部分 |
| `''` | 空 key，历史残留，没有调用点 |

## C. 没动的存量问题

- 目录里还有 **175 个 `extractionState: stale` 的 key**（Xcode 在源码里已找不到对应字面量的旧串）。
  本次只清理了与首页改版直接相关的 9 个，其余没批量删——stale 不等于可以删：有一部分是
  `LocalizedStringKey` 变量拼出来的，Xcode 的静态提取看不见它们。
- `%@ — %@` 只有 en 值，是元数据拼接格式，不是文案。

## 验证

- `xcodebuild build` 通过。
- `LocalizationCoverageTests`（简中/繁中覆盖全部英文串）2 项通过。
- 编译产物里已确认能查到新译文：
  `.build-xcode/Build/Products/Debug-iphonesimulator/PocketCCD.app/zh-Hans.lproj/Localizable.strings`
  中有 `"ALL" = "全部"`、`"AE/AF LOCK" = "AE/AF 锁定"`、`"%lld SELECTED" = "已选 %lld"` 等。
