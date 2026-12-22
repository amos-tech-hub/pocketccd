# 2026-11-26 · 同一张夜景，三台机身（对比图）

> Historical campaign material. For current release copy, see [Aurel 1.2.1](../../release/ASC_1_2_1.md).

一张对比图，两种尺寸、两种语言，全部来自 `pictures/test2` 的真实成片：
A7（暖调 2003）/ N2（绿影颗粒）/ M1（银盐黑白），同一晚同一机位。

| 文件 | 规格 | 用途 |
|---|---|---|
| `posts/compare-night-a7-n2-m1-4x5-zh.jpg` | 1080×1350 · q94 | Ins 信息流（中文） |
| `posts/compare-night-a7-n2-m1-4x5-en.jpg` | 1080×1350 · q94 | Ins 信息流（英文） |
| `reels/compare-night-a7-n2-m1-9x16-zh.jpg` | 1080×1920 · q94 | TikTok 图文 / Reels / 视频号（中文） |
| `reels/compare-night-a7-n2-m1-9x16-en.jpg` | 1080×1920 · q94 | TikTok 图文 / Reels（英文） |

版式照搬 App 首启页：三栏成片 + 色点/代号/性格名 + 「同一张照片 · 只换了机身」+「一张照片，八种性格。」。
9:16 的页脚避开了 TikTok 底部操作区（画面下 16.5% 不放内容）。

## 无文字版（同一帧，三台机身）

`still/` 里是纯图、没有任何文字，接缝完全连续：三栏取自**同一帧的三种机身渲染**，
不是三张照片拼的。

| 文件 | 规格 | 用途 |
|---|---|---|
| `still/compare-night-a7-n2-m1-1x1.jpg` | 1080×1080 | Ins 主页 / 通用方图 |
| `still/compare-night-a7-n2-m1-4x5.jpg` | 1080×1350 | Ins 信息流 |
| `still/compare-night-a7-n2-m1-9x16.jpg` | 1080×1920 | TikTok / Reels / 视频号 |

右下角有角标：`POCKET CCD` + `iOS`（白字、极淡垫底，角落做了柔和压暗，亮部也读得清）。
9:16 的角标提到画面 88.5% 高度，避开 TikTok 底部的文案/按钮区；4:5 与 1:1 贴到底部 95.5%。

素材：`assets/{A7,N2,M1}-night.jpg`（App 管线从 `pictures/1124/IMG_6807.HEIC` 渲出的同一帧，
和 App 首启页那张对比图同源）。生成：`$PY scripts/make_compare_still.py`；
角标位置改 `brand_mark(img, pad_ratio=..., bottom_ratio=...)`。

## 生成

```bash
PY=/Users/adam/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3
$PY scripts/make_compare_post.py
```

换机身/换文案：改 `scripts/make_compare_post.py` 顶部的 `COLUMNS` 与 `COPY`。
样片读 `store/samples-1125/*.jpg`。

## 配文

**Instagram（中文）**
> 同一张照片，三台机身。A7 暖、N2 绿、M1 黑白 —— 不是滤镜，是相机。
> 八台机身，A7 / A8 永久免费。
> #PocketCCD #CCD #ccdcamera #digicam #nightphotography #ccd相机

**Instagram (EN)**
> Same photo, three bodies. A7 warm, N2 green grain, M1 silver mono — not a filter, a camera.
> Eight bodies. A7 and A8 are free.
> #PocketCCD #CCD #ccdcamera #digicam #nightphotography

**TikTok / Reels（中文）**
> 同一张夜景，换三台机身的区别有多大？#ccd #ccd相机 #夜景 #摄影

**TikTok (EN)**
> Same night. Three camera bodies. #ccd #ccdcamera #nightphotography #digicam
