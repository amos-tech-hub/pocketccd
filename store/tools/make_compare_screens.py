#!/usr/bin/env python3
"""引导页风格的「三台机身对比」商店截图（1206×2622）。

和 make_store_screens.py 的区别：这里不是「标题 + 手机框」，而是把 App 首启页
（PocketOnboardingView）的语言搬到商店画布上——同一晚同一机位的三张真机成片
并排成三栏，栏内贴机身代号与性格名，下面是文案。

用法：
    $PY store/tools/make_compare_screens.py --out store/iphone/en
"""

import argparse
import os
import sys
from PIL import Image, ImageDraw, ImageFont

W, H = 1206, 2622
S = 2
SF = "/System/Library/Fonts/SFNS.ttf"
FALLBACK = "/System/Library/Fonts/HelveticaNeue.ttc"

BG = (11, 12, 10)
INK = (241, 240, 233)
MUTED = (138, 141, 133)
ACCENT = (240, 174, 61)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # store/
SAMPLES = os.path.join(ROOT, "samples-1125")


def font(px, weight="Heavy"):
    path = SF if os.path.exists(SF) else FALLBACK
    f = ImageFont.truetype(path, int(round(px * S)))
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def mono(px, weight="Bold"):
    f = ImageFont.truetype(SF if os.path.exists(SF) else FALLBACK, int(round(px * S)))
    try:
        f.set_variation_by_name("Semibold" if weight == "Bold" else weight)
    except Exception:
        pass
    return f


class Sheet:
    def __init__(self):
        self.img = Image.new("RGB", (W * S, H * S), BG)
        self.d = ImageDraw.Draw(self.img)
        self._mono_cache = {}

    def text(self, x, y, s, f, fill, anchor="lt", tracking=0):
        if tracking:
            return self._tracked(x, y, s, f, fill, anchor, tracking)
        b = self.d.textbbox((0, 0), s, font=f)
        w, h = (b[2] - b[0]) / S, (b[3] - b[1]) / S
        left = x - w / 2 if anchor[0] == "m" else (x - w if anchor[0] == "r" else x)
        top = y - h / 2 if anchor[1] == "m" else y
        self.d.text(((left - b[0] / S) * S, (top - b[1] / S) * S), s, font=f, fill=fill)
        return w, h

    def _tracked(self, x, y, s, f, fill, anchor, tracking):
        widths = [self.d.textlength(ch, font=f) / S for ch in s]
        total = sum(widths) + tracking * (len(s) - 1)
        left = x - total / 2 if anchor[0] == "m" else (x - total if anchor[0] == "r" else x)
        for ch, w in zip(s, widths):
            self.d.text((left * S, y * S), ch, font=f, fill=fill)
            left += w + tracking
        return total, f.size / S

    def paste_column(self, path, box, cx=0.5, cy=0.54, zoom=0.86):
        """把一张 3:4 竖幅裁成一栏：先按 zoom 取一个竖向窗口，再按栏的比例居中裁切。"""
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
        cw, chh = win_w, win_h
        crop = src.crop((int(left), int(top), int(left + cw), int(top + chh)))
        crop = crop.resize((int(w * S), int(h * S)), Image.LANCZOS)
        self.img.paste(crop, (int(x * S), int(y * S)))
        self.d = ImageDraw.Draw(self.img)

    def scrim(self, box, top_alpha=0, bottom_alpha=216):
        x, y, w, h = box
        px, py = int(round(x * S)), int(round(y * S))
        pw, ph = int(round(w * S)), int(round(h * S))
        layer = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for i in range(ph):
            t = i / max(1, ph - 1)
            a = int(top_alpha + (bottom_alpha - top_alpha) * t)
            d.line([(0, i), (pw - 1, i)], fill=(0, 0, 0, a))
        base = self.img.crop((px, py, px + pw, py + ph)).convert("RGBA")
        self.img.paste(Image.alpha_composite(base, layer).convert("RGB"), (px, py))
        self.d = ImageDraw.Draw(self.img)

    def save(self, path):
        out = self.img.resize((W, H), Image.LANCZOS)
        out.save(path)
        return out


SHOTS = [
    {
        "slug": "01-warm-green-silver",
        "headline": "Warm, green,\nor silver.",
        "subtitle": "A7 warm 2003  ·  N2 green grain  ·  M1 silver mono",
        "note": "Shot on iPhone 16 Plus · 25 Nov 2026",
        "columns": [
            ("A7", "WARM 2003", ACCENT, "IMG_6959.jpg", 0.48),
            ("N2", "GREEN GRAIN", (87, 214, 166), "IMG_6962.jpg", 0.50),
            ("M1", "SILVER MONO", (216, 216, 210), "IMG_6963.jpg", 0.42),
        ],
    },
    {
        "slug": "02-flash-cold-glow",
        "headline": "Flash, cold,\nor glow.",
        "subtitle": "A8 party flash  ·  C1 cold sharp  ·  P3 soft glow",
        "note": "Same night, three bodies · straight out of camera",
        "columns": [
            ("A8", "PARTY FLASH", (239, 90, 70), "IMG_6960.jpg", 0.50),
            ("C1", "COLD SHARP", (127, 200, 240), "IMG_6961.jpg", 0.50),
            ("P3", "SOFT GLOW", (242, 184, 198), "IMG_6966.jpg", 0.50),
        ],
    },
    {
        "slug": "03-film-medium-silver",
        "headline": "Film, medium,\nor silver.",
        "subtitle": "N1 colour film  ·  H1 medium tone  ·  M1 silver mono",
        "note": "One frame per body · no edits after the shot",
        "columns": [
            ("N1", "COLOR FILM", (78, 231, 209), "IMG_6964.jpg", 0.50),
            ("H1", "MEDIUM TONE", (243, 132, 37), "IMG_6965.jpg", 0.50),
            ("M1", "SILVER MONO", (216, 216, 210), "IMG_6963.jpg", 0.42),
        ],
    },
]


def compose(shot, out_dir):
    sh = Sheet()
    tag_font = mono(26)
    small_font = mono(24)
    line_font = font(104, "Heavy")
    sub_font = font(38, "Medium")

    # 顶栏
    sh.text(66, 96, "POCKET CCD", tag_font, INK, tracking=4.5)
    sh.text(W - 66, 96, "ONE NIGHT · 25 NOV", tag_font, MUTED, anchor="rt", tracking=3.0)

    # 三栏（与引导页同一套：色点 + 代号 + 性格名，压在底部渐变上）
    top, band_h = 190, 1640
    gap = 10
    col_w = (W - gap * 2) / 3
    for i, (code, name, color, file, cx) in enumerate(shot["columns"]):
        x = i * (col_w + gap)
        sh.paste_column(os.path.join(SAMPLES, file), (x, top, col_w, band_h), cx=cx)
        sh.scrim((x, top + band_h - 300, col_w, 300), top_alpha=0, bottom_alpha=206)
        dot_y = top + band_h - 96
        sh.d.ellipse([(x + 34) * S, dot_y * S, (x + 46) * S, (dot_y + 12) * S], fill=color)
        sh.text(x + 58, dot_y - 14, code, tag_font, INK, tracking=1.4)
        sh.text(x + 58, dot_y + 26, name, small_font, (200, 198, 190), tracking=1.8)

    # 说明行
    sh.text(66, top + band_h + 26, "SAME FRAME · ONLY THE BODY CHANGED", small_font, MUTED, tracking=2.6)
    sh.text(W - 66, top + band_h + 26, "SAMPLE FRAME", small_font, (110, 112, 105), anchor="rt", tracking=2.6)

    # 标题
    y = top + band_h + 104
    for line in shot["headline"].split("\n"):
        sh.text(66, y, line, line_font, INK)
        y += 104 * 1.14
    sh.text(66, y + 14, shot["subtitle"], sub_font, MUTED)
    rule_y = y + 96
    sh.d.rectangle([66 * S, rule_y * S, (66 + 84) * S, rule_y * S + 4 * S], fill=ACCENT)

    # 落款
    note_font = mono(24)
    sh.text(66, H - 116, "POCKET CCD", mono(30), INK, tracking=3.0)
    sh.text(W - 66, H - 112, shot["note"], note_font, MUTED, anchor="rt")

    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, shot["slug"] + ".png")
    out = sh.save(path)
    return path, out.size


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "iphone", "en"))
    args = ap.parse_args()
    if not os.path.isdir(SAMPLES):
        sys.exit("缺少样片目录：%s" % SAMPLES)
    for shot in SHOTS:
        path, size = compose(shot, args.out)
        print("  ✓ %-46s %d×%d" % (os.path.relpath(path, ROOT), *size))


if __name__ == "__main__":
    main()
