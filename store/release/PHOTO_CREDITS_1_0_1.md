# 商店截图照片来源与许可

> Historical campaign material. For current release copy, see [Aurel 1.2.1](ASC_1_2_1.md).

2026-11-22 · 用于 Pocket CCD 1.0.1 (3) 商店截图与搜索创意图

## 使用的照片

| 用途 | 文件 | 作者 | 许可 | 来源 |
|---|---|---|---|---|
| 01 成片页（A8 调色） | `Sunset at Times Square, New York City (2017).jpg` | Luca Bravo | CC0 1.0 | https://commons.wikimedia.org/wiki/File:Sunset_at_Times_Square,_New_York_City_(2017).jpg |
| 02 Flash Party（A7 调色） | `Warm street lights glow along a narrow city street ... rainy night.jpg` | Shixart1985 | CC BY 2.0 | https://commons.wikimedia.org/wiki/File:Warm_street_lights_glow_along_a_narrow_city_street_filled_with_parked_cars_on_a_rainy_night.jpg |
| 03 Pocket Roll（界面） | 我自己的 iPhone 16 Plus 真机截屏 | — | 自有 | — |
| 03 Pocket Roll（格子里的照片） | 雨夜街道、Cambridge 车站、Times Square 三张，重复排布 | 见上表 | CC BY 2.0 / CC BY 2.0 / CC0 | 同上 |
| 04 隐私页 | 真机截屏（无照片） | — | 自有 | — |

标题创意（3840×1646）用雨夜街道满幅按 A7 调色；搜索创意（1920×1280）以同一张街道做虚化底，中间放 Pocket Roll 真机屏。Times Square 仅用于 01 成片页。

## 许可说明

- **CC0**：可商用、免署名、可修改。
- **CC BY 2.0**：可商用、可修改，**必须署名**。署名文字见上表；商店截图本身不显示署名，按 CC 条款应在 App Store 描述、官网或本文件等随附材料中保留署名信息。本文件即署名记录，建议把这一段同步到 `APP_STORE_CONNECT_METADATA.md` 或站点致谢页。
- 未使用任何 CC BY-SA 素材（避免 share-alike 传导到截图）。

## 调色方法（重要，如实说明）

截图里的照片按机身特性做了近似调色，**不是走 App 的实时管线**：

| 机身 | 用于 | 手法 |
|---|---|---|
| A8 Party Flash | Times Square | 提对比、压黑、轻微冷高光、强暗角、颗粒 0.045、高光 bloom |
| A7 Warm 2003 | 雨夜街道 | 暖白平衡、轻抬阴影、暖高光、颗粒 0.030、柔高光 |

参数取自 `CCDLook.swift` 各机身的档位（对比、饱和、阴影/高光染色、颗粒、bloom、暗角），在 Python 里复现为等效操作。若要像素级一致，需要在 App 内用真实管线重渲这些照片。

## 人物与肖像权

Times Square 那张有远处人群但无清晰面部；雨夜街道那张人物很小。若法务要求更保守，可换成纯风景（如 `Jokulsarlon lake` CC BY 2.0）。
