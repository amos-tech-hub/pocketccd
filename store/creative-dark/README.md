# Pocket CCD 创意图 · 深色 2000s 版（1.1.0）

从旧版深色创意图（8 CCD cameras · 3 free saves）复刻并更新到 1.1.0 现状。

## 文件

| 文件 | 画布 | 用途 |
|---|---|---|
| `header-3840x1646.png` / `.jpg` | 3840×1646 | 标题创意，文字全部在 1646×661 安全区内 |
| `search-1920x1280.png` / `.jpg` | 1920×1280 | 搜索结果创意，图标 + 名称 + 一句话 + 三台设备 |
| `preview.html` | — | 本地预览页，两个 tab（标题 / 搜索结果），`#search` 可直达 |
| `deck.json` | — | 文案与素材路径，改文案只动这里 |
| `make_dark_creative.py` | — | 生成器（2× 渲染 + LANCZOS + 安全区断言 + manifest） |
| `manifest.json` | — | 尺寸、色彩模式、sha256 |

## 本次文案（1.1.0 现状）

**标题图**

- 标题：Real 2000s Digicam Flash.（沿用，仍是第 1 屏截图的主张）
- 副标题：18 cameras · Film, cinema, instant.（旧文案「8 CCD cameras」已不成立；1.1.0 共 18 台机身）
- 胶囊：3-DAY FREE TRIAL OR LIFETIME（年付 3 天试用 + 一次性买断，仍准确）

**搜索结果**

- 名称：Pocket CCD
- 副标题：Real 2000s Digicam Flash.
- 胶囊：18 CAMERAS · 6 FREE SHOTS（1.1.0 起 `FreeTrialAllowance.totalFreeShots = 6`，全局 6 张；旧版是按机身各 3 张）

## 重新生成

```bash
cd store/creative-dark
python3 make_dark_creative.py --print-copy   # 只打印文案
python3 make_dark_creative.py               # 出图 + 重写 manifest
```

脚本内断言：header 文字 / 照片卡不越出 1097–2743 × 492–1154；输出 RGB、无 alpha；尺寸固定，没有 `--width/--height`。

## 注意

- 胶囊里的试用信息属于促销向文案。ASC 素材规范对价格 / 优惠较敏感，真上传前按当期规则复核；不想露出就把 `deck.json` 的 `pill` 换成 `18 CAMERAS · ON-DEVICE` 重跑。
- `6 FREE SHOTS` 同理；也可以换成 `18 CAMERAS · ON-DEVICE`。
- 照片来自 `store/samples-us/nyc-flash-hero.jpg`，手机画面来自 `store/captures/iphone/`（1.1.0 截图，含 18 台机身选择器）。
- 深色版与 `store/creative/` 的浅色版并存，二选一上传，不要混传。
