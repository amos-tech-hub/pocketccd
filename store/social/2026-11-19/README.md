# 2026-11-19 · A7 白天社媒包

> Historical campaign material. For current release copy, see [Aurel 1.2.1](../../release/ASC_1_2_1.md).

四张 4:5 帖图 + 一条 9:16 Reel，全部来自同一天同一台 iPhone 16 Plus 的 A7（Warm 2003）白天直出。

| 文件 | 规格 | 用途 |
|---|---|---|
| `posts/01-lake-1136.jpg` | 1080×1350 · RGB · q94 | 4:5 帖图 / 轮播第 1 张 |
| `posts/02-park-1139.jpg` | 1080×1350 · RGB · q94 | 轮播第 2 张 |
| `posts/03-kayaks-1256.jpg` | 1080×1350 · RGB · q94 | 轮播第 3 张 |
| `posts/04-beach-1402.jpg` | 1080×1350 · RGB · q94 | 轮播第 4 张 |
| `reel-pocketccd-11s.mp4` | 1080×1920 · 30fps · 11.2s · H.264 · 无声 | Reels / Shorts / 视频号 |
| `reel-cover.jpg` | 1080×1920 · RGB | Reel 封面（也可以在 App 里另选帧） |

## 生成

```bash
PY=/Users/adam/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3
$PY scripts/make_social_posts.py          # 四张 4:5
$PY scripts/make_reel.py                  # Reel + 封面
```

- 帖图版式：奶油纸底 + 墨黑标题 + 琥珀短横线，照片整幅不裁切、白边投影，日期戳原样保留。
- Reel：开头四张缩略图 + 一句「Four frames. One afternoon.」，随后四张整幅推进（1.8–2.1s/张），
  白闪换场，尾卡 icon + 价格 + NO SUBSCRIPTION + On the App Store。
- 换图/改文案：`scripts/make_social_posts.py` 顶部的 `POSTS`、`scripts/make_reel.py` 顶部的 `SHOTS`。

## 注意

- **肖像**：公园那张有可识别人物，发之前确认她本人同意；不想露脸就换 `pictures/IMG_5659.JPG`（城市天际线）。
- **音频**：视频是无声的，发布时在 IG / TikTok / 视频号里直接挂平台热门音乐，不要在导出时烧音乐（版权）。
- **首帧**：Reels 封面已导出 `reel-cover.jpg`；若平台强制取首帧，把视频拖到 1.0s 处再选封面。
- 四张帖图建议按 01→04 顺序做一次轮播（IG/小红书），单发也可以：每张的标题和照片都能独立成立。
