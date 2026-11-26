#!/usr/bin/env python3
"""「同一张夜景，三台机身」社媒对比图（Ins 4:5 / TikTok·Reels 9:16）。

版式照搬 App 首启页：三栏真机成片 + 色点/代号/性格名 + 「同一张照片，只换了机身」
+ 「一张照片，八种性格。」。素材是 pictures/test2 的 A7 / N2 / M1 三张。

    $PY scripts/make_compare_post.py
"""

import json
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAMPLES = os.path.join(ROOT, "store", "samples-1125")
OUT = os.path.join(ROOT, "store", "social", "2026-11-26")

BG = (11, 12, 10)
INK = (241, 240, 233)
MUTED = (138, 141, 133)
AMBER = (240, 174, 61)

SF = "/System/Library/Fonts/SFNS.ttf"
CJK = "/System/Library/Fonts/Hiragino Sans GB.ttc"

COLUMNS = [
    ("A7", "暖调 2003", "WARM 2003", AMBER, "IMG_6959.jpg", 0.48),
    ("N2", "绿影颗粒", "GREEN GRAIN", (87, 214, 166), "IMG_6962.jpg", 0.50),
    ("M1", "银盐黑白", "SILVER MONO", (216, 216, 210), "IMG_6963.jpg", 0.38),
]

COPY = {
    "zh": {
        "brand": "POCKET CCD",
        "tagline": "一台相机 · 一种颜色",
        "caption_l": "同一张照片 · 只换了机身",
        "caption_r": "样片",
        "h1": "一张照片，",
        "h2": "八种性格。",
        "footer_l": "8 台机身 · A7 / A8 免费",
        "footer_r": "POCKET CCD",
        "suffix": "-zh",
    },
    "en": {
        "brand": "POCKET CCD",
        "tagline": "ONE CAMERA, ONE COLOR",
        "caption_l": "SAME PHOTO · ONLY THE BODY CHANGED",
        "caption_r": "SAMPLE FRAME",
        "h1": "One photo,",
        "h2": "eight temperaments.",
        "footer_l": "8 BODIES · A7 & A8 FREE",
        "footer_r": "POCKET CCD",
        "suffix": "-en",
    },
}


def latin(px, weight="Semibold"):
    f = ImageFont.truetype(SF, int(px))
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def cjk(px, bold=False):
    f = ImageFont.truetype(CJK, int(px), index=1 if bold else 0)
    return f


def tracked(draw, x, y, text, f, fill, tracking):
    for ch in text:
        draw.text((x, y), ch, font=f, fill=fill)
        x += draw.textlength(ch, font=f) + tracking


def crop_column(path, box, cx, cy=0.58, zoom=0.74):
    x, y, w, h = box
    src = Image.open(path).convert("RGB")
    sw, sh = src.size
    ratio = w / h
    win_h = sh * zoom
    win_w = win_h * ratio
    if win_w > sw:
        win_w, win_h = sw, sw / ratio
    left = min(max(cx * sw - win_w / 2, 0), sw - win_w)
    top = min(max(cy * sh - win_h / 2, 0), sh - win_h)
    return src.crop((int(left), int(top), int(left + win_w), int(top + win_h))).resize(
        (int(w), int(h)), Image.LANCZOS)


def compose(W, H, lang):
    c = COPY[lang]
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)

    pad = int(W * 0.06)
    head_f, tag_f = latin(int(W * 0.030)), cjk(int(W * 0.026), bold=False)
    tracked(d, pad, int(H * 0.030), c["brand"], head_f, INK, W * 0.0042)
    tw = d.textlength(c["tagline"], font=tag_f)
    d.text((W - pad - tw, int(H * 0.031)), c["tagline"], font=tag_f, fill=MUTED)

    # 三栏
    band_top = int(H * 0.088)
    band_h = int((H - band_top) * 0.62)
    gap = max(6, int(W * 0.008))
    col_w = (W - pad * 2 - gap * 2) // 3
    for i, (code, zh_name, en_name, color, file, cx) in enumerate(COLUMNS):
        x = pad + i * (col_w + gap)
        img.paste(crop_column(os.path.join(SAMPLES, file), (x, band_top, col_w, band_h), cx),
                  (x, band_top))
        # 底部压暗，保证标签可读
        scrim = Image.new("RGBA", (col_w, int(band_h * 0.30)), (0, 0, 0, 0))
        sd = ImageDraw.Draw(scrim)
        for yy in range(scrim.height):
            sd.line([(0, yy), (col_w, yy)], fill=(0, 0, 0, int(206 * yy / scrim.height)))
        img.paste(Image.alpha_composite(
            img.crop((x, band_top + band_h - scrim.height, x + col_w, band_top + band_h)).convert("RGBA"),
            scrim).convert("RGB"), (x, band_top + band_h - scrim.height))
        d = ImageDraw.Draw(img)

        code_px = int(W * 0.030)
        code_f = latin(code_px, "Bold")
        name_f = cjk(int(W * 0.025), bold=False) if lang == "zh" else latin(int(W * 0.024), "Medium")
        ly = band_top + band_h - int(W * 0.086)
        r = int(W * 0.0055)
        pad_x = int(W * 0.016)
        cy_dot = ly + code_px * 0.42
        d.ellipse([x + pad_x, cy_dot - r, x + pad_x + r * 2, cy_dot + r], fill=color)
        tracked(d, x + pad_x + r * 2 + int(W * 0.008), ly, code, code_f, INK, W * 0.0025)
        d.text((x + pad_x, ly + int(code_px * 1.35)), zh_name if lang == "zh" else en_name,
               font=name_f, fill=(206, 204, 196))

    # 说明行
    cap_f = latin(int(W * 0.022), "Semibold")
    cap_cjk = cjk(int(W * 0.022), bold=False)
    cap_y = band_top + band_h + int(H * 0.012)
    if lang == "zh":
        d.text((pad, cap_y), c["caption_l"], font=cap_cjk, fill=MUTED)
    else:
        tracked(d, pad, cap_y, c["caption_l"], cap_f, MUTED, W * 0.0018)
    rw = d.textlength(c["caption_r"], font=cap_cjk if lang == "zh" else cap_f)
    d.text((W - pad - rw, cap_y), c["caption_r"], font=cap_cjk if lang == "zh" else cap_f,
           fill=(104, 106, 100))

    # 标题
    h_font = cjk(int(W * 0.092), bold=True) if lang == "zh" else latin(int(W * 0.085), "Heavy")
    hy = cap_y + int(H * 0.030)
    d.text((pad, hy), c["h1"], font=h_font, fill=INK)
    bbox = d.textbbox((0, 0), c["h1"], font=h_font)
    line_h = bbox[3] - bbox[1]
    d.text((pad, hy + line_h + int(W * 0.014)), c["h2"], font=h_font, fill=AMBER)

    # 页脚
    foot_f = latin(int(W * 0.021), "Semibold")
    foot_cjk = cjk(int(W * 0.021), bold=False)
    fy = H - int(H * (0.055 if H / W < 1.5 else 0.165))
    d.text((pad, fy), c["footer_l"], font=foot_cjk if lang == "zh" else foot_f, fill=MUTED)
    rw = d.textlength(c["footer_r"], font=foot_f)
    tracked(d, W - pad - rw - (W * 0.0042) * (len(c["footer_r"]) - 1), fy, c["footer_r"],
            foot_f, (96, 98, 92), W * 0.0042)

    return img


def main():
    sizes = [("4x5", 1080, 1350), ("9x16", 1080, 1920)]
    os.makedirs(os.path.join(OUT, "posts"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "reels"), exist_ok=True)
    made = []
    for name, W, H in sizes:
        for lang in ("zh", "en"):
            img = compose(W, H, lang)
            sub = "posts" if name == "4x5" else "reels"
            path = os.path.join(OUT, sub, "compare-night-a7-n2-m1-%s%s.jpg" % (name, COPY[lang]["suffix"]))
            img.save(path, quality=94, optimize=True, progressive=True)
            made.append((path, img.size))
            print("  ✓ %-58s %d×%d" % (os.path.relpath(path, ROOT), *img.size))
    with open(os.path.join(OUT, "manifest.json"), "w") as f:
        json.dump([{"path": os.path.relpath(p, ROOT), "width": s[0], "height": s[1]}
                   for p, s in made], f, indent=1)


if __name__ == "__main__":
    main()
