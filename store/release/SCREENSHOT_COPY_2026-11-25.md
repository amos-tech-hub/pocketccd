# 商店截图 · 2026-11-25（en，3 屏 · 三机身对比）

> Historical campaign material. For current release copy, see [Aurel 1.2.1](ASC_1_2_1.md).

画布 1206 × 2622（iPhone 6.3"）。三张都沿用 App 首启页的语言：同一晚同一机位的三张真机成片
并排成三栏，栏内是机身代号 + 性格名，下面是标题。
生成：`$PY store/tools/make_compare_screens.py --out store/iphone/en`

| # | 标题 | 副标题 | 三栏 |
|---|---|---|---|
| 01 | Warm, green, or silver. | A7 warm 2003 · N2 green grain · M1 silver mono | A7 / N2 / M1 |
| 02 | Flash, cold, or glow. | A8 party flash · C1 cold sharp · P3 soft glow | A8 / C1 / P3 |
| 03 | Film, medium, or silver. | N1 colour film · H1 medium tone · M1 silver mono | N1 / H1 / M1 |

8 张原片全部用上：A7 / A8 / C1 / N2 / M1 / N1 / H1 / P3（M1 出现两次）。机身与照片的对应
是按每张右下角日期戳的 accent 色对出来的，不是猜的。

## 素材

- 原始：`pictures/test2/IMG_6959…6966.HEIC`（2026-11-25 夜，同一机位，八台机身各一张）
- 出图读：`store/samples-1125/*.jpg`（1600 px 长边，q88）
- 画面全部是 App 内真实成片，没有合成夜景、没有替换、没有二次调色；日期戳是照片自带的。

## 边界

- 只出英文 3 屏。旧的 7 屏（harness 合成夜景那套）已从 `store/iphone/en/` 移除，
  素材留在 `store/iphone-1_0_1/`、`store/creative-1_0_1/`。
- `store/copy-deck.json` 里仍保留 6 屏那版的配置（供参考）；它和这套不是同一个生成器。
- 这三张依赖上架版本包含 8 台机身（H1 / P3 在工作区已实现，尚未提交）。
