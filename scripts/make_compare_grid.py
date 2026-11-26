#!/usr/bin/env python3
"""四机身对比图（Ins 4:5 / TikTok·Reels 9:16）：白天的街景 与 蓝天四宫格。

版式与 `make_compare_post.py`（夜景三栏）同一套视觉语言：
深底、色点 + 代号 + 性格名、标题两行、9:16 底部避开 TikTok 操作区。
区别是 2×2 宫格 + 标签放在照片下方，照片本身不裁切（4:3 原样）。

素材：`pictures/1126/` 的 A7/H1/C1/P3（侧光街景）与 P3/H1/N1/M1（蓝天路口），
已转成 `store/samples-1126/*.jpg`（1600 px，q90）。

    $PY scripts/make_compare_grid.py
"""

import json
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAMPLES = os.path.join(ROOT, "store", "samples-1126")
OUT = os.path.join(ROOT, "store", "social", "2026-11-26-daylight")

BG = (11, 12, 10)
INK = (241, 240, 233)
MUTED = (138, 141, 133)
DIM = (104, 106, 100)
AMBER = (240, 174, 61)

SF = "/System/Library/Fonts/SFNS.ttf"
CJK = "/System/Library/Fonts/Hiragino Sans GB.ttc"

# 点色 = 成片日期印章色（DateStampRenderer.stampColor），让图和机身上的色标对得上
SETS = {
    "street": {
        "slug": "compare-street-4bodies",
        "columns": [
            ("A7", "暖调 2003", "Warm 2003", (240, 173, 61), "IMG_6977.jpg"),
            ("H1", "中画自然", "Medium Tone", (209, 133, 77), "IMG_6983.jpg"),
            ("C1", "冷调锐利", "Cold Sharp", (102, 184, 245), "IMG_6979.jpg"),
            ("P3", "清透柔光", "Soft Glow", (240, 140, 161), "IMG_6984.jpg"),
        ],
        "copy": {
            "zh": {
                "brand": "POCKET CCD",
                "tagline": "一台相机 · 一种颜色",
                "caption_l": "同一张街景 · 只换了机身",
                "caption_r": "样片",
                "h1": "同一条街，",
                "h2": "四种颜色。",
                "footer_l": "8 台机身 · A7 / A8 免费",
                "footer_r": "POCKET CCD",
            },
            "en": {
                "brand": "POCKET CCD",
                "tagline": "ONE CAMERA, ONE COLOR",
                "caption_l": "SAME STREET · ONLY THE BODY CHANGED",
                "caption_r": "SAMPLE FRAME",
                "h1": "One street,",
                "h2": "four colors.",
                "footer_l": "8 BODIES · A7 & A8 FREE",
                "footer_r": "POCKET CCD",
            },
        },
    },
    "sky": {
        "slug": "compare-sky-4bodies",
        "columns": [
            ("P3", "清透柔光", "Soft Glow", (240, 140, 161), "IMG_6985.jpg"),
            ("H1", "中画自然", "Medium Tone", (209, 133, 77), "IMG_6986.jpg"),
            ("N1", "彩色胶片", "Color Film", (46, 184, 179), "IMG_6987.jpg"),
            ("M1", "银盐黑白", "Silver Mono", (214, 214, 214), "IMG_6988.jpg"),
        ],
        "copy": {
            "zh": {
                "brand": "POCKET CCD",
                "tagline": "一台相机 · 一种颜色",
                "caption_l": "同一刻的天空 · 只换了机身",
                "caption_r": "样片",
                "h1": "同一片天，",
                "h2": "四种蓝。",
                "footer_l": "8 台机身 · A7 / A8 免费",
                "footer_r": "POCKET CCD",
            },
            "en": {
                "brand": "POCKET CCD",
                "tagline": "ONE CAMERA, ONE COLOR",
                "caption_l": "SAME SKY · ONLY THE BODY CHANGED",
                "caption_r": "SAMPLE FRAME",
                "h1": "One sky,",
                "h2": "four blues.",
                "footer_l": "8 BODIES · A7 & A8 FREE",
                "footer_r": "POCKET CCD",
            },
        },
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
    return ImageFont.truetype(CJK, int(px), index=1 if bold else 0)


def tracked(draw, x, y, text, f, fill, tracking):
    for ch in text:
        draw.text((x, y), ch, font=f, fill=fill)
        x += draw.textlength(ch, font=f) + tracking


def compose(spec, W, H, lang):
    c = spec["copy"][lang]
    cols = spec["columns"]
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)

    tall = H / W > 1.6
    pad = int(W * (0.030 if tall else 0.062))
    gap = max(8, int(W * 0.010))

    # 顶栏
    head_f = latin(int(W * 0.030))
    tag_f = cjk(int(W * 0.026)) if lang == "zh" else latin(int(W * 0.024), "Medium")
    head_y = int(H * 0.030 if not tall else H * 0.028)
    tracked(d, pad, head_y, c["brand"], head_f, INK, W * 0.0042)
    tw = d.textlength(c["tagline"], font=tag_f)
    d.text((W - pad - tw, head_y + int(W * 0.004)), c["tagline"], font=tag_f, fill=MUTED)

    # 2×2 宫格（照片 4:3 原样，不裁切）
    tile_w = (W - pad * 2 - gap) // 2
    tile_h = int(round(tile_w * 0.75))
    label_h = int(W * 0.060)
    row_h = tile_h + label_h
    grid_h = 2 * row_h + gap

    h_px = int(W * (0.105 if tall else 0.082))
    h_font = cjk(h_px, bold=True) if lang == "zh" else latin(h_px, "Heavy")
    bbox = d.textbbox((0, 0), c["h1"], font=h_font)
    h1_h = bbox[3] - bbox[1]
    h_gap = int(h_px * 0.22)
    cap_h = int(W * 0.030)

    grid_top = int(H * 0.075)
    foot_f_px = int(W * 0.021)
    fy = H - int(H * (0.040 if not tall else 0.165))
    if tall:
        # 竖屏把「宫格 + 说明 + 标题」整块在顶栏与页脚之间居中，避免下半幅空一块
        block_h = grid_h + cap_h + h1_h * 2 + h_gap
        grid_top = max(int(H * 0.062),
                       (fy - block_h - int(H * 0.020)) // 2)

    for i, (code, zh_name, en_name, color, file) in enumerate(cols):
        col, row = i % 2, i // 2
        x = pad + col * (tile_w + gap)
        y = grid_top + row * (row_h + gap)
        photo = Image.open(os.path.join(SAMPLES, file)).convert("RGB")
        img.paste(photo.resize((tile_w, tile_h), Image.LANCZOS), (x, y))

        code_px = int(W * 0.030)
        code_f = latin(code_px, "Bold")
        name_f = cjk(int(W * 0.026)) if lang == "zh" else latin(int(W * 0.024), "Medium")
        r = max(4, int(W * 0.0052))
        ly = y + tile_h + int(W * 0.014)
        cy = ly + code_px * 0.46
        d.ellipse([x, cy - r, x + r * 2, cy + r], fill=color)
        tracked(d, x + r * 2 + int(W * 0.009), ly, code, code_f, INK, W * 0.0025)
        name_x = x + r * 2 + int(W * 0.009) + d.textlength(code, font=code_f) + (W * 0.0025) * len(code) + int(W * 0.020)
        d.text((name_x, ly + int(code_px * 0.10)), zh_name if lang == "zh" else en_name,
               font=name_f, fill=(196, 194, 186))

    grid_bottom = grid_top + 2 * row_h + gap

    # 说明行
    cap_f = latin(int(W * 0.022)) if lang == "en" else cjk(int(W * 0.022))
    cap_y = grid_bottom + int(H * 0.022)
    if lang == "zh":
        d.text((pad, cap_y), c["caption_l"], font=cap_f, fill=MUTED)
    else:
        tracked(d, pad, cap_y, c["caption_l"], cap_f, MUTED, W * 0.0018)
    rw = d.textlength(c["caption_r"], font=cap_f)
    d.text((W - pad - rw, cap_y), c["caption_r"], font=cap_f, fill=DIM)

    # 标题
    hy = cap_y + int(H * 0.026)
    d.text((pad, hy), c["h1"], font=h_font, fill=INK)
    d.text((pad, hy + h1_h + h_gap), c["h2"], font=h_font, fill=AMBER)

    # 页脚（9:16 抬到 88.5%，避开 TikTok 底部按钮）
    foot_f = latin(foot_f_px) if lang == "en" else cjk(foot_f_px)
    d.text((pad, fy), c["footer_l"], font=foot_f, fill=MUTED)
    foot_brand = latin(foot_f_px)
    rw = d.textlength(c["footer_r"], font=foot_brand)
    tracked(d, W - pad - rw - (W * 0.0042) * (len(c["footer_r"]) - 1), fy, c["footer_r"],
            foot_brand, (96, 98, 92), W * 0.0042)

    return img


def main():
    for sub in ("posts", "reels", "zh/posts", "zh/reels"):
        os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    # 英文是交付版（posts/、reels/）；中文放 zh/ 存档，避免上传时拿错
    sizes = [("4x5", 1080, 1350, "posts"), ("9x16", 1080, 1920, "reels")]
    made = []
    for key, spec in SETS.items():
        for name, W, H, sub in sizes:
            for lang in ("zh", "en"):
                img = compose(spec, W, H, lang)
                where = sub if lang == "en" else os.path.join("zh", sub)
                path = os.path.join(OUT, where, "%s-%s-%s.jpg" % (spec["slug"], name, lang))
                img.save(path, quality=94, optimize=True, progressive=True)
                made.append((path, img.size))
                print("  ✓ %-64s %d×%d" % (os.path.relpath(path, ROOT), *img.size))
    made.sort(key=lambda m: ("en" not in m[0], m[0]))
    with open(os.path.join(OUT, "manifest.json"), "w") as f:
        json.dump([{"path": os.path.relpath(p, ROOT),
                    "group": "street" if "street" in p else "sky",
                    "lang": "en" if "en" in os.path.basename(p) else "zh",
                    "width": s[0], "height": s[1]} for p, s in made], f, indent=1)


if __name__ == "__main__":
    main()
