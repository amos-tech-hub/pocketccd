#!/usr/bin/env python3
"""无文字的三栏对比图：同一帧，三台机身（A7 暖 / N2 绿 / M1 银盐）。

和 make_compare_post.py 的区别：这里不出文案，只出纯图；而且三栏来自**同一帧的三种机身渲染**，
所以接缝完全连续（不是三张照片拼起来）。

    $PY scripts/make_compare_still.py

素材：store/social/2026-11-26/assets/{A7,N2,M1}-night.jpg，均由 App 管线从 pictures/1124/IMG_6807.HEIC 渲出。
"""

import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "store", "social", "2026-11-26", "assets")
OUT = os.path.join(ROOT, "store", "social", "2026-11-26")

# 栏序即机身顺序，三栏各自取该机身渲染的同一列
COLUMNS = ["A7-night.jpg", "N2-night.jpg", "M1-night.jpg"]

SIZES = [
    ("1x1", 1080, 1080, 0.66, 0.60),    # 方图：Ins 主页 / 双平台通用
    ("4x5", 1080, 1350, 0.72, 0.58),    # Ins 信息流
    ("9x16", 1080, 1920, 0.80, 0.56),   # TikTok / Reels / 视频号
]


SF = "/System/Library/Fonts/SFNS.ttf"


def _latin(px, weight="Semibold"):
    f = ImageFont.truetype(SF, int(px))
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def _tracked(draw, x_right, y, text, f, fill, tracking):
    widths = [draw.textlength(ch, font=f) for ch in text]
    total = sum(widths) + tracking * (len(text) - 1)
    x = x_right - total
    for ch, w in zip(text, widths):
        draw.text((x, y), ch, font=f, fill=fill)
        x += w + tracking


def brand_mark(img, pad_ratio=0.050, bottom_ratio=0.045):
    """右下角品牌角标：角落柔和压暗 + POCKET CCD / iOS。"""
    W, H = img.size
    corner = Image.new("L", (W, H), 0)
    cd = ImageDraw.Draw(corner)
    reach = int(W * 0.62)
    for i in range(reach):
        alpha = int(215 * (1 - i / reach) ** 2.2)
        if alpha > 0:
            cd.line([(W - i, H), (W, H - i)], fill=alpha, width=2)
    corner = corner.filter(ImageFilter.GaussianBlur(W * 0.06))
    img = Image.composite(Image.new("RGB", (W, H), (0, 0, 0)), img, corner)

    d = ImageDraw.Draw(img)
    pad = int(W * pad_ratio)
    by = H - int(H * bottom_ratio)
    big = _latin(W * 0.026, "Bold")
    small = _latin(W * 0.019, "Medium")
    top = by - int(W * 0.042)
    # 一层极淡的垫底，保证在单色那栏的高光路面上也稳
    block_w = d.textlength("POCKET CCD", font=big) + W * 0.0042 * 9
    d.rounded_rectangle([W - pad - block_w - int(W * 0.018), top - int(W * 0.014),
                         W - pad + int(W * 0.018), by + int(W * 0.030)],
                        radius=int(W * 0.012), fill=(0, 0, 0, 46))
    _tracked(d, W - pad, top + 2, "POCKET CCD", big, (0, 0, 0), W * 0.0042)
    _tracked(d, W - pad, top, "POCKET CCD", big, (255, 255, 255), W * 0.0042)
    ios_w = d.textlength("iOS", font=small)
    d.text((W - pad - ios_w, by + 2), "iOS", font=small, fill=(0, 0, 0))
    d.text((W - pad - ios_w, by), "iOS", font=small, fill=(226, 226, 220))
    return img


def frame(path, aspect, zoom=0.86, cy=0.56):
    """从一张渲染里取出与画布同比例的窗口。"""
    im = Image.open(path).convert("RGB")
    sw, sh = im.size
    win_h = sh * zoom
    win_w = win_h * aspect
    if win_w > sw:
        win_w, win_h = sw, sw / aspect
    left = (sw - win_w) / 2
    top = min(max(cy * sh - win_h / 2, 0), sh - win_h)
    return im.crop((int(left), int(top), int(left + win_w), int(top + win_h)))


def compose(W, H, zoom, cy):
    aspect = W / H
    band = [frame(os.path.join(ASSETS, f), aspect, zoom, cy) for f in COLUMNS]
    cw = band[0].width // 3
    strip = Image.new("RGB", (cw * 3, band[0].height))
    for i, im in enumerate(band):
        # 同一列位置、不同机身：接缝连续
        strip.paste(im.crop((i * cw, 0, (i + 1) * cw, im.height)), (i * cw, 0))
    return strip.resize((W, H), Image.LANCZOS)


def main():
    for slug, W, H, zoom, cy in SIZES:
        img = compose(W, H, zoom, cy)
        # 9:16 的右下角是 TikTok 的按钮区，角标往上提一点
        img = brand_mark(img, bottom_ratio=0.115 if H / W > 1.5 else 0.045)
        path = os.path.join(OUT, "still", "compare-night-a7-n2-m1-%s.jpg" % slug)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        img.save(path, quality=94, optimize=True, progressive=True)
        print("  ✓ %-56s %d×%d" % (os.path.relpath(path, ROOT), *img.size))


if __name__ == "__main__":
    main()
