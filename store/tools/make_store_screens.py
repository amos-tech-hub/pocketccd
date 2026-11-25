#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""App Store Connect 截图套件生成器 —— 尺寸锁定，只产出下列 6 个画布。

  header     3840×1646   标题创意（安全区 x1097–2743 / y492–1154）
  search     1920×1280   搜索结果创意
  iphone     1206×2622   iPhone 6.3"
  duo-outer  1398×2034   iPhone Duo 外屏
  duo-inner  2853×2007   iPhone Duo 内屏（横屏）
  ipad       2064×2752   iPad 13"

脚本没有任何改尺寸的参数；slot 不在白名单就直接报错。
文案先行：deck 里 approved 不是 true 时拒绝出图，只能 --print-copy。

用法：
  python3 make_store_screens.py copy-deck.json --print-copy
  python3 make_store_screens.py copy-deck.json --out store
  python3 make_store_screens.py copy-deck.json --out store --only iphone,ipad
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFilter, ImageFont

# ---------------------------------------------------------------- 画布白名单
CANVAS = {
    "header": (3840, 1646),
    "search": (1920, 1280),
    "iphone": (1206, 2622),
    "duo-outer": (1398, 2034),
    "duo-inner": (2853, 2007),
    "ipad": (2064, 2752),
}
SCREEN_SLOTS = ("iphone", "duo-outer", "duo-inner", "ipad")
CREATIVE_SLOTS = ("header", "search")
ALL_SLOTS = CREATIVE_SLOTS + SCREEN_SLOTS

SAFE = (1097, 492, 2743, 1154)  # 标题图安全区，design px
S = 2                            # 2× 渲染后 LANCZOS 降采样

SF = "/System/Library/Fonts/SFNS.ttf"
FALLBACK_SF = "/System/Library/Fonts/HelveticaNeue.ttc"
CJK = "/System/Library/Fonts/STHeiti Medium.ttc"
SWIFT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "render_text.swift")

DEFAULT_BRAND = {
    "bg_top": "#F8FAFE",
    "bg_bottom": "#EAF1F9",
    "ink": "#0B1220",
    "sub": "#3D4759",
    "accent": "#2F76B8",
    "pill_text": "#FFFFFF",
}


def hexc(value):
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def load_font(px, weight, lang="en", font_path=None, font_index=0):
    """px 是 2× 像素尺寸。CJK 需要专门字体，SFNS 没有中文字形。"""
    if font_path:
        return ImageFont.truetype(font_path, px, index=font_index)
    if lang in ("zh-Hant", "zh-Hans", "zh"):
        return ImageFont.truetype(CJK, px, index=font_index)
    path = SF if os.path.exists(SF) else FALLBACK_SF
    font = ImageFont.truetype(path, px)
    if not font_path:
        try:
            font.set_variation_by_name(weight)
        except Exception:
            pass
    return font


def fit_size(measure, start, max_w, minimum):
    size = int(round(start))
    while size > minimum and measure(size) > max_w:
        size -= 2
    return size


def background(W, H, brand, grid=False):
    """1× 背景：浅色渐变 + 顶部品牌光晕（可选低对比网格）。"""
    top, bot = hexc(brand["bg_top"]), hexc(brand["bg_bottom"])
    accent = hexc(brand["accent"])
    base = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(base)
    for y in range(H):
        d.line([(0, y), (W, y)], fill=lerp(top, bot, y / max(1, H - 1)))
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse([-W * 0.22, -H * 0.52, W * 1.22, H * 0.32], fill=64)
    glow = glow.filter(ImageFilter.GaussianBlur(int(W * 0.10)))
    tint = Image.new("RGB", (W, H), accent)
    base = Image.composite(tint, base, glow.point(lambda v: int(v * 0.14)))
    if grid:
        overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        gd = ImageDraw.Draw(overlay)
        step = max(8, int(W / 24))
        line = accent + (13,)
        for x in range(0, W, step):
            gd.line([(x, 0), (x, H)], fill=line, width=1)
        for y in range(0, H, step):
            gd.line([(0, y), (W, y)], fill=line, width=1)
        base = Image.alpha_composite(base.convert("RGBA"), overlay).convert("RGB")
    return base


def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1],
                                           radius=radius, fill=255)
    return mask


class Sheet:
    """设计坐标 = 最终画布像素；绘制时统一 ×S。"""

    def __init__(self, W, H, brand, grid=False):
        self.W, self.H = W, H
        self.img = background(W, H, brand, grid).resize((W * S, H * S), Image.LANCZOS).convert("RGBA")
        self.d = ImageDraw.Draw(self.img)

    # -- 文字 ------------------------------------------------------------
    def font(self, size, weight="Heavy", lang="en", font_path=None, font_index=0):
        return load_font(int(round(size * S)), weight, lang, font_path, font_index)

    def measure(self, text, font):
        b = self.d.textbbox((0, 0), text, font=font)
        return (b[2] - b[0]) / S, (b[3] - b[1]) / S

    def text(self, x, y, text, font, fill, anchor="lt"):
        b = self.d.textbbox((0, 0), text, font=font)
        w, h = (b[2] - b[0]) / S, (b[3] - b[1]) / S
        hx, vy = anchor[0], anchor[1]
        # "m" and "c" both mean centred; pill() uses "cm", headings use "mt".
        left = x - w / 2 if hx in ("m", "c") else (x - w if hx == "r" else x)
        top = y - h / 2 if vy == "m" else y
        self.d.text(((left - b[0] / S) * S, (top - b[1] / S) * S),
                    text, font=font, fill=fill)
        return left, top, w, h

    def rrect(self, box, radius, fill):
        self.d.rounded_rectangle([box[0] * S, box[1] * S, box[2] * S, box[3] * S],
                                 radius=radius * S, fill=fill)

    def pill(self, cx, y, label, font, bg, fg, pad_x, h):
        tw, _ = self.measure(label, font)
        w = tw + pad_x * 2
        layer = Image.new("RGBA", (int(w * S) + 4, int(h * S) + 4), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle(
            [0, 0, w * S - 1, h * S - 1], radius=(h * S) / 2, fill=bg)
        self.img.alpha_composite(layer, (int((cx - w / 2) * S), int(y * S)))
        self.d = ImageDraw.Draw(self.img)
        self.text(cx, y + h / 2, label, font, fg, anchor="cm")
        return w, h

    # -- 图片 ------------------------------------------------------------
    def paste_shot(self, path, box):
        """把原始截图贴进 (x,y,w,h)，圆角 + 白边 + 阴影。"""
        x, y, w, h = box
        raw = Image.open(path).convert("RGB")
        shot = raw.resize((int(w * S), int(h * S)), Image.LANCZOS)
        radius = int(min(w, h) * 0.055 * S)
        mask = rounded_mask(shot.size, radius)
        blur = int(max(10, 0.024 * w) * S)
        pad = blur * 2
        dy = int(0.010 * h * S)
        shadow = Image.new("RGBA", (shot.width + pad * 2, shot.height + pad * 2), (0, 0, 0, 0))
        ImageDraw.Draw(shadow).rounded_rectangle(
            [pad, pad + dy, pad + shot.width, pad + shot.height + dy],
            radius=radius, fill=(20, 40, 70, 72))
        shadow = shadow.filter(ImageFilter.GaussianBlur(blur))
        layer = shadow.copy()
        layer.paste(shot, (pad, pad), mask)
        border = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        ImageDraw.Draw(border).rounded_rectangle(
            [pad, pad, pad + shot.width - 1, pad + shot.height - 1], radius=radius,
            outline=(255, 255, 255, 235), width=max(2, int(0.0022 * w * S)))
        layer.alpha_composite(border)
        self.img.alpha_composite(layer, (int(x * S) - pad, int(y * S) - pad))
        self.d = ImageDraw.Draw(self.img)

    def paste_photo(self, path, box, focus=(0.5, 0.5), border=9):
        """把一张实拍照片按 box 裁切填满，带白边 + 投影（样张屏用）。"""
        x, y, w, h = box
        src = Image.open(path).convert("RGB")
        sw, sh = src.size
        ratio = w / h
        if sw / sh > ratio:
            cw, ch = sh * ratio, sh
        else:
            cw, ch = sw, sw / ratio
        cx, cy = focus[0] * sw, focus[1] * sh
        left = min(max(cx - cw / 2, 0), sw - cw)
        top = min(max(cy - ch / 2, 0), sh - ch)
        crop = src.crop((int(left), int(top), int(left + cw), int(top + ch)))
        crop = crop.resize((int(w * S), int(h * S)), Image.LANCZOS)

        radius = int(min(w, h) * 0.030 * S)
        bw = int(border * S)
        blur = int(max(8, 0.018 * w) * S)
        pad = blur * 2
        dy = int(0.008 * h * S)
        outer_w, outer_h = crop.width + bw * 2, crop.height + bw * 2
        layer = Image.new("RGBA", (outer_w + pad * 2, outer_h + pad * 2), (0, 0, 0, 0))
        shadow = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        ImageDraw.Draw(shadow).rounded_rectangle(
            [pad, pad + dy, pad + outer_w, pad + outer_h + dy],
            radius=radius + bw, fill=(20, 40, 70, 62))
        layer.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(blur)))
        frame = Image.new("RGBA", (outer_w, outer_h), (255, 255, 255, 255))
        frame.putalpha(rounded_mask((outer_w, outer_h), radius + bw))
        layer.alpha_composite(frame, (pad, pad))
        mask = rounded_mask(crop.size, radius)
        layer.paste(crop, (pad + bw, pad + bw), mask)
        self.img.alpha_composite(layer, (int(x * S) - pad - bw, int(y * S) - pad - bw))
        self.d = ImageDraw.Draw(self.img)

    def paste_device(self, path, height, center, angle=0):
        """带旋转的设备卡，用于创意画布（允许出画布被裁切）。"""
        raw = Image.open(path).convert("RGB")
        h = int(height * S)
        w = int(raw.width * h / raw.height)
        shot = raw.resize((w, h), Image.LANCZOS)
        radius = int(min(w, h) * 0.055)
        mask = rounded_mask(shot.size, radius)
        blur = int(max(10, w * 0.03))
        pad = blur * 2
        layer = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
        shadow = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        ImageDraw.Draw(shadow).rounded_rectangle(
            [pad, pad + int(h * 0.02), pad + w, pad + h + int(h * 0.02)],
            radius=radius, fill=(20, 40, 70, 76))
        layer.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(blur)))
        layer.paste(shot, (pad, pad), mask)
        border = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        ImageDraw.Draw(border).rounded_rectangle(
            [pad, pad, pad + w - 1, pad + h - 1], radius=radius,
            outline=(255, 255, 255, 220), width=3 * S)
        layer.alpha_composite(border)
        if angle:
            layer = layer.rotate(angle, expand=True, resample=Image.BICUBIC)
        self.img.alpha_composite(layer, (int(center[0] * S - layer.width / 2),
                                         int(center[1] * S - layer.height / 2)))
        self.d = ImageDraw.Draw(self.img)

    def icon(self, path, size, center, radius_ratio=0.23):
        px = int(size * S)
        src = Image.open(path).convert("RGBA").resize((px, px), Image.LANCZOS)
        mask = rounded_mask((px, px), int(px * radius_ratio))
        self.img.paste(src, (int((center[0] - size / 2) * S), int((center[1] - size / 2) * S)), mask)
        self.d = ImageDraw.Draw(self.img)

    def save(self, png_path):
        out = self.img.convert("RGB").resize((self.W, self.H), Image.LANCZOS)
        os.makedirs(os.path.dirname(png_path), exist_ok=True)
        out.save(png_path, optimize=True)
        return out


# ---------------------------------------------------------------- 文案渲染
def coretext_png(text, max_w, size, color, tmpdir):
    """阿语等 RTL 文本交给 CoreText 整形，Pillow 不做字形连接。"""
    if not os.path.exists(SWIFT):
        raise SystemExit("缺 render_text.swift：阿语需要 CoreText 渲染，见技能 assets/")
    out = os.path.join(tmpdir, "ar-%d.png" % abs(hash((text, max_w, size, color))))
    subprocess.run(["swift", SWIFT, text, str(max_w * S), str(size * S),
                    color.lstrip("#"), out], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return Image.open(out).convert("RGBA")


def draw_caption(sheet, text, subtitle, top, max_w, start, lang, brand,
                 font_path=None, font_index=0, align="center"):
    """画标题（可多行）+ 可选副标题，返回墨迹底部 y（design px）。"""
    ink, sub_c = hexc(brand["ink"]), hexc(brand["sub"])
    y = top
    if lang == "ar" and text:
        tmp = tempfile.mkdtemp(prefix="asc-")
        for i, line in enumerate(text.split("\n")):
            size = int(round(start))
            img = coretext_png(line, max_w, size, brand["ink"], tmp)
            if img.width / S > max_w:
                size = int(size * max_w / (img.width / S))
                img = coretext_png(line, max_w, size, brand["ink"], tmp)
            sheet.img.alpha_composite(img, (int((sheet.W - img.width / S) / 2 * S), int(y * S)))
            y += img.height / S + start * 0.12
        if subtitle:
            ssize = max(22, start * 0.36)
            img = coretext_png(subtitle, max_w, ssize, brand["sub"], tmp)
            sheet.img.alpha_composite(img, (int((sheet.W - img.width / S) / 2 * S), int(y * S)))
            y += img.height / S
        sheet.d = ImageDraw.Draw(sheet.img)
        return y

    lines = text.split("\n") if text else []
    if lines:
        def measure(size):
            f = sheet.font(size, "Heavy", lang, font_path, font_index)
            return max(sheet.measure(line, f)[0] for line in lines)
        size = fit_size(measure, start, max_w, 40)
        font = sheet.font(size, "Heavy", lang, font_path, font_index)
        for line in lines:
            sheet.text(sheet.W / 2 if align == "center" else 0, y, line, font, ink,
                       anchor="mt" if align == "center" else "lt")
            y += size * 1.14

    if subtitle:
        ssize = max(22, (size if lines else start) * 0.36)

        def smeasure(v):
            return sheet.measure(subtitle, sheet.font(v, "Medium", lang, font_path, font_index))[0]
        ssize = fit_size(smeasure, ssize, max_w, 18)
        sfont = sheet.font(ssize, "Medium", lang, font_path, font_index)
        y += (size if lines else start) * 0.14
        left, top_, w, h = sheet.text(sheet.W / 2 if align == "center" else 0, y,
                                      subtitle, sfont, sub_c,
                                      anchor="mt" if align == "center" else "lt")
        y += h
    return y


def draw_bar(sheet, bottom, gap, width_ratio, brand):
    bw = sheet.W * width_ratio
    bh = max(4, sheet.W * 0.0045)
    by = bottom + gap
    sheet.rrect(((sheet.W - bw) / 2, by, (sheet.W + bw) / 2, by + bh), bh / 2, hexc(brand["accent"]))
    return by + bh


# ---------------------------------------------------------------- 版式
def compose_screen(slot, item, deck, brand, lang, out_png):
    if item.get("kind") == "samples":
        return compose_samples(slot, item, deck, brand, lang, out_png)
    W, H = CANVAS[slot]
    sheet = Sheet(W, H, brand)
    title = (item.get("title") or "").strip()
    subtitle = (item.get("subtitle") or "").strip()
    font_path = deck.get("font")
    font_index = int(deck.get("font_index", 0))

    if slot == "duo-inner":
        top = H * 0.048
        max_w = W * 0.86
        start = min(W * 0.058, H * 0.085)
        bottom = draw_caption(sheet, title, subtitle, top, max_w, start, lang, brand,
                              font_path, font_index)
        bar_bottom = draw_bar(sheet, bottom, H * 0.022, 0.06, brand) if title else bottom
        shot_top = bar_bottom + H * 0.040
        max_shot_w = W * 0.86
    else:
        top = H * 0.048
        max_w = W * 0.88
        start = min(W * 0.082, H * 0.058)
        bottom = draw_caption(sheet, title, subtitle, top, max_w, start, lang, brand,
                              font_path, font_index)
        bar_bottom = draw_bar(sheet, bottom, max(H * 0.012, W * 0.026), 0.09, brand) if title else bottom
        shot_top = (bar_bottom + H * 0.038) if title else H * 0.04
        max_shot_w = W * 0.90 if title else W * 0.94

    raw = Image.open(item["raw"])
    avail_h = H - shot_top - H * 0.035
    scale = min(max_shot_w / raw.width, avail_h / raw.height)
    if scale > 1:
        print("  ! %s 原图偏小（%dx%d），不要放大，检查模拟器分辨率"
              % (item["raw"], raw.width, raw.height))
        scale = 1
    sw, sh = raw.width * scale, raw.height * scale
    sheet.paste_shot(item["raw"], ((W - sw) / 2, shot_top, sw, sh))
    sheet.save(out_png)
    return out_png


def compose_samples(slot, item, deck, brand, lang, out_png):
    """样张屏：2 列实拍网格（4 张 2×2 / 8 张 2×4），证明「这些是相机拍的，不是滤镜」。"""
    W, H = CANVAS[slot]
    sheet = Sheet(W, H, brand)
    title = (item.get("title") or "").strip()
    subtitle = (item.get("subtitle") or "").strip()
    font_path = deck.get("font")
    font_index = int(deck.get("font_index", 0))
    photos = item.get("photos") or []
    if len(photos) not in (4, 8):
        raise SystemExit("样张屏需要 4 张或 8 张照片，现在是 %d 张" % len(photos))

    cols = 2
    rows = len(photos) // cols
    aspect = float(item.get("tile_aspect", 0.8))

    top = H * 0.082
    start = min(W * 0.082, H * 0.058)
    bottom = draw_caption(sheet, title, subtitle, top, W * 0.88, start,
                          lang, brand, font_path, font_index)
    bar_bottom = draw_bar(sheet, bottom, max(H * 0.012, W * 0.026), 0.09, brand)

    margin = W * 0.062
    gap = W * 0.026
    row_gap = gap * 0.7
    cap_h = 44
    footer_y = H * 0.885
    avail_top = bar_bottom + H * 0.040
    avail_h = (footer_y - 130) - avail_top

    # 先按可用高度定格子，再按可用宽度收窄，最后居中
    tile_h = (avail_h - rows * cap_h - (rows - 1) * row_gap) / rows
    tile_w = tile_h * aspect
    max_w = (W - margin * 2 - gap * (cols - 1)) / cols
    if tile_w > max_w:
        tile_w = max_w
        tile_h = tile_w / aspect
    grid_w = tile_w * cols + gap * (cols - 1)
    grid_h = tile_h * rows + cap_h * rows + row_gap * (rows - 1)
    grid_left = (W - grid_w) / 2
    grid_top = avail_top + max(0, (avail_h - grid_h) * 0.35)

    cap_font = sheet.font(23, "Semibold", lang, font_path, font_index)
    for i, photo in enumerate(photos):
        col, row = i % cols, i // cols
        x = grid_left + col * (tile_w + gap)
        y = grid_top + row * (tile_h + cap_h + row_gap)
        sheet.paste_photo(photo["path"], (x, y, tile_w, tile_h),
                          focus=(photo.get("cx", 0.5), photo.get("cy", 0.5)),
                          border=max(6, tile_w * 0.016))
        label = photo.get("label") or ""
        if label:
            sheet.text(x + 4, y + tile_h + 14, label, cap_font, hexc(brand["sub"]))

    # 落款：icon + 字标，避免底部大片留白
    data = deck.get("app", {})
    name = data.get("name", "")
    if name:
        word_font = sheet.font(46, "Heavy", lang, font_path, font_index)
        word_w = sheet.measure(name, word_font)[0]
        icon_size, icon_gap = 76, 22
        row_w = icon_size + icon_gap + word_w
        row_x = (W - row_w) / 2
        if data.get("icon"):
            sheet.icon(data["icon"], icon_size, (row_x + icon_size / 2, footer_y))
        sheet.text(row_x + icon_size + icon_gap, footer_y, name, word_font,
                   hexc(brand["ink"]), anchor="lm")

    note = (item.get("note") or "").strip()
    if note:
        note_font = sheet.font(23, "Medium", lang, font_path, font_index)
        sheet.text(W / 2, footer_y + 78, note, note_font, hexc(brand["sub"]), anchor="mt")

    sheet.save(out_png)
    return out_png


def compose_header(deck, brand, lang, out_png):
    W, H = CANVAS["header"]
    sheet = Sheet(W, H, brand, grid=True)
    spec = deck["creative"]["header"]
    data = deck.get("app", {})
    left, right = spec.get("left"), spec.get("right")
    if left:
        sheet.paste_device(left, 1050, (430, H * 0.70), -6)
    if right:
        sheet.paste_device(right, 1050, (W - 430, H * 0.68), 6)

    icon_path = data.get("icon")
    name = data.get("name", "")
    icon_size, gap, word_size = 118, 26, 88
    word_font = sheet.font(word_size, "Heavy", lang, deck.get("font"))
    word_w = sheet.measure(name, word_font)[0]
    safe_w = SAFE[2] - SAFE[0]

    headline = spec["headline"].strip()
    lines = headline.split("\n")
    head_size = 116

    def head_measure(size):
        f = sheet.font(size, "Heavy", lang, deck.get("font"))
        return max(sheet.measure(line, f)[0] for line in lines)

    head_size = fit_size(head_measure, head_size, safe_w - 48, 64)
    sub = spec.get("subtitle", "").strip()
    sub_font0 = sheet.font(44, "Medium", lang, deck.get("font"))
    sub_size = fit_size(lambda v: sheet.measure(sub, sheet.font(v, "Medium", lang, deck.get("font")))[0],
                        44, safe_w - 60, 24) if sub else 44
    sub_font = sheet.font(sub_size, "Medium", lang, deck.get("font"))
    pill_text = spec.get("pill", "").strip()
    pill_font = sheet.font(29, "Semibold", lang, deck.get("font"))
    pill_h = 60
    pill_pad = 38
    pill_w = sheet.measure(pill_text, pill_font)[0] + pill_pad * 2 if pill_text else 0

    row_h = 118
    line_h = head_size * 1.12
    sub_h = 44 * 1.35 if sub else 0
    block_h = (row_h + 36 + len(lines) * line_h + (26 + sub_h if sub else 0)
               + (40 + pill_h if pill_text else 0))
    start_y = SAFE[1] + 48
    if start_y + block_h > SAFE[3] - 26:
        start_y = SAFE[3] - 26 - block_h

    row_y = start_y
    row_w = icon_size + gap + word_w
    if row_w > safe_w:
        word_size = int(word_size * (safe_w - icon_size - gap) / word_w)
        word_font = sheet.font(word_size, "Heavy", lang, deck.get("font"))
        word_w = sheet.measure(name, word_font)[0]
        row_w = icon_size + gap + word_w
    row_x = (W - row_w) / 2
    if icon_path:
        sheet.icon(icon_path, icon_size, (row_x + icon_size / 2, row_y + row_h / 2))
    sheet.text(row_x + icon_size + gap, row_y + row_h / 2, name, word_font,
               hexc(brand["ink"]), anchor="lm")

    head_font = sheet.font(head_size, "Heavy", lang, deck.get("font"))
    y = row_y + row_h + 36
    for line in lines:
        sheet.text(W / 2, y, line, head_font, hexc(brand["ink"]), anchor="mt")
        y += line_h

    if sub:
        y += 26
        sheet.text(W / 2, y, sub, sub_font, hexc(brand["sub"]), anchor="mt")
        y += sub_h
    if pill_text:
        y += 40
        sheet.pill(W / 2, y, pill_text, pill_font, hexc(brand["accent"]),
                   hexc(brand["pill_text"]), pill_pad, pill_h)
        pill_bottom = y + pill_h
    else:
        pill_bottom = y

    # 安全区断言：文字/图标/胶囊全部在 1646×661 内
    assert row_x >= SAFE[0] and row_x + row_w <= SAFE[2], "字标超出安全区"
    assert row_y >= SAFE[1], "字标高于安全区"
    assert W / 2 - head_measure(head_size) / 2 >= SAFE[0], "标题超出安全区左界"
    assert W / 2 + head_measure(head_size) / 2 <= SAFE[2], "标题超出安全区右界"
    assert y <= SAFE[3], "文字块低于安全区"
    if pill_text:
        assert pill_bottom <= SAFE[3], "胶囊低于安全区"
        assert W / 2 - pill_w / 2 >= SAFE[0] and W / 2 + pill_w / 2 <= SAFE[2], "胶囊超宽"

    sheet.save(out_png)
    return out_png


def compose_search(deck, brand, lang, out_png):
    W, H = CANVAS["search"]
    sheet = Sheet(W, H, brand, grid=True)
    spec = deck["creative"]["search"]
    shots = spec.get("shots") or []
    for path, height, cx, cy, angle in zip(shots, (560, 600, 560),
                                           (520, 960, 1400), (940, 940, 940), (-7, 0, 7)):
        sheet.paste_device(path, height, (cx, cy), angle)

    data = deck.get("app", {})
    if data.get("icon"):
        sheet.icon(data["icon"], 132, (W / 2, 168))
    name = spec.get("title") or data.get("name", "")
    name_size = fit_size(lambda v: sheet.measure(name, sheet.font(v, "Heavy", lang, deck.get("font")))[0],
                         84, W * 0.80, 40)
    name_font = sheet.font(name_size, "Heavy", lang, deck.get("font"))
    sheet.text(W / 2, 268, name, name_font, hexc(brand["ink"]), anchor="mt")
    sub = spec.get("subtitle", "")
    if sub:
        sub_font = sheet.font(40, "Medium", lang, deck.get("font"))
        sheet.text(W / 2, 372, sub, sub_font, hexc(brand["sub"]), anchor="mt")
    pill = spec.get("pill", "")
    if pill:
        pf = sheet.font(26, "Semibold", lang, deck.get("font"))
        sheet.pill(W / 2, 432, pill, pf, hexc(brand["accent"]),
                   hexc(brand["pill_text"]), 32, 52)

    sheet.save(out_png)
    return out_png


# ---------------------------------------------------------------- deck
def load_deck(path, root):
    with open(path, encoding="utf-8") as fh:
        deck = json.load(fh)
    brand = dict(DEFAULT_BRAND)
    brand.update(deck.get("brand") or {})
    deck["brand"] = brand

    def fix(p):
        if not p:
            return p
        return p if os.path.isabs(p) else os.path.join(root, p)

    if deck.get("app", {}).get("icon"):
        deck["app"]["icon"] = fix(deck["app"]["icon"])
    for key in ("header", "search"):
        spec = (deck.get("creative") or {}).get(key)
        if not spec:
            continue
        for field in ("left", "right"):
            if spec.get(field):
                spec[field] = fix(spec[field])
        if spec.get("shots"):
            spec["shots"] = [fix(p) for p in spec["shots"]]
    for slot, items in (deck.get("screens") or {}).items():
        if slot not in SCREEN_SLOTS:
            raise SystemExit("slot %r 不在白名单 %s（不要生成其他尺寸）" % (slot, SCREEN_SLOTS))
        for item in items:
            item["raw"] = fix(item.get("raw", ""))
            for photo in item.get("photos") or []:
                photo["path"] = fix(photo.get("path", ""))
    return deck


def validate(deck):
    problems = []
    if not deck.get("approved"):
        problems.append("approved 不是 true：文案还没确认，不能出图")
    for slot in (deck.get("screens") or {}):
        if slot not in SCREEN_SLOTS:
            problems.append("非法 slot %s" % slot)
    icon = (deck.get("app") or {}).get("icon")
    if icon and not os.path.exists(icon):
        problems.append("app.icon 不存在：%s" % icon)
    for slot, items in (deck.get("screens") or {}).items():
        if not items:
            problems.append("%s 没有截图条目" % slot)
            continue
        if len(items) > 10:
            problems.append("%s 有 %d 张，ASC 单槽最多 10 张" % (slot, len(items)))
        for i, item in enumerate(items, 1):
            tag = "%s#%02d" % (slot, i)
            if not item.get("title") and not item.get("subtitle"):
                problems.append("%s 缺标题" % tag)
            if not item.get("visual"):
                problems.append("%s 缺「画面」描述（文案先行）" % tag)
            if item.get("kind") == "samples":
                photos = item.get("photos") or []
                if len(photos) not in (4, 8):
                    problems.append("%s 样张屏需要 4 张或 8 张照片，现在 %d 张" % (tag, len(photos)))
                for photo in photos:
                    if not photo.get("path") or not os.path.exists(photo["path"]):
                        problems.append("%s 照片不存在：%s" % (tag, photo.get("path")))
                continue
            if not item.get("raw") or not os.path.exists(item["raw"]):
                problems.append("%s raw 不存在：%s" % (tag, item.get("raw")))
                continue
            with Image.open(item["raw"]) as im:
                if im.size != CANVAS[slot]:
                    problems.append("%s 原图 %d×%d，应为 %d×%d（不要用别的尺寸顶替）"
                                    % (tag, im.width, im.height, *CANVAS[slot]))
    for key in ("header", "search"):
        spec = (deck.get("creative") or {}).get(key)
        if not spec:
            problems.append("缺 creative.%s" % key)
            continue
        if not spec.get("visual"):
            problems.append("creative.%s 缺「画面」描述" % key)
    h = (deck.get("creative") or {}).get("header") or {}
    if not h.get("headline"):
        problems.append("header 缺 headline")
    if not h.get("pill"):
        problems.append("header 缺 pill")
    for field in ("left", "right"):
        if h.get(field) and not os.path.exists(h[field]):
            problems.append("header.%s 不存在：%s" % (field, h[field]))
    q = (deck.get("creative") or {}).get("search") or {}
    shots = q.get("shots") or []
    if len(shots) > 3:
        problems.append("search 最多 3 张设备卡")
    for shot in shots:
        if not os.path.exists(shot):
            problems.append("search.shots 不存在：%s" % shot)
    return problems


def copy_tables(deck):
    lines = []
    app = deck.get("app", {}).get("name", "")
    lines.append("# %s · %s 文案" % (app, deck.get("locale", "en")))
    lines.append("")
    h = (deck.get("creative") or {}).get("header") or {}
    lines.append("## 标题图 3840×1646")
    lines.append("- 标题：%s" % h.get("headline", ""))
    lines.append("- 副标题：%s" % h.get("subtitle", ""))
    lines.append("- 胶囊：%s" % h.get("pill", ""))
    lines.append("- 画面：%s" % h.get("visual", ""))
    lines.append("")
    s = (deck.get("creative") or {}).get("search") or {}
    lines.append("## 搜索结果图 1920×1280")
    lines.append("- 标题：%s" % s.get("title", ""))
    lines.append("- 副标题：%s" % s.get("subtitle", ""))
    lines.append("- 胶囊：%s" % s.get("pill", ""))
    lines.append("- 画面：%s" % s.get("visual", ""))
    for slot in SCREEN_SLOTS:
        items = (deck.get("screens") or {}).get(slot) or []
        if not items:
            continue
        W, H = CANVAS[slot]
        lines.append("")
        lines.append("## %s %d×%d" % (slot, W, H))
        lines.append("| # | 标题 | 副标题 | 画面 |")
        lines.append("|---|---|---|---|")
        for i, item in enumerate(items, 1):
            lines.append("| %02d | %s | %s | %s |" % (
                i, item.get("title", ""), item.get("subtitle", ""), item.get("visual", "")))
    return "\n".join(lines)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("deck")
    ap.add_argument("--out", default="store")
    ap.add_argument("--root", default=os.getcwd())
    ap.add_argument("--only", default="", help="逗号分隔：header,search,iphone,duo-outer,duo-inner,ipad")
    ap.add_argument("--print-copy", action="store_true")
    args = ap.parse_args()

    only = [s.strip() for s in args.only.split(",") if s.strip()]
    bad = [s for s in only if s not in ALL_SLOTS]
    if bad:
        raise SystemExit("未知 slot %s；只允许 %s" % (bad, ", ".join(ALL_SLOTS)))

    deck = load_deck(args.deck, os.path.abspath(args.root))
    print("画布白名单：" + " · ".join("%s %d×%d" % (k, v[0], v[1]) for k, v in CANVAS.items()))

    if args.print_copy:
        print(copy_tables(deck))
        if not deck.get("approved"):
            print("\n（approved 仍为 false：确认文案后把 approved 改成 true 再生成）")
        return

    problems = validate(deck)
    if problems:
        print(copy_tables(deck))
        raise SystemExit("\n不能生成：\n- " + "\n- ".join(problems))

    lang = deck.get("locale", "en")
    out_root = os.path.abspath(args.out)
    manifest = {"locale": lang, "canvases": {k: list(v) for k, v in CANVAS.items()}, "assets": []}

    def record(slot, path, title, subtitle, visual):
        with Image.open(path) as im:
            assert im.size == CANVAS[slot], "%s 尺寸 %s != %s" % (path, im.size, CANVAS[slot])
            assert im.mode == "RGB", "%s 不是 RGB" % path
        manifest["assets"].append({
            "slot": slot, "path": os.path.relpath(path, out_root),
            "width": CANVAS[slot][0], "height": CANVAS[slot][1], "mode": "RGB",
            "sha256": sha256(path), "title": title, "subtitle": subtitle, "visual": visual,
        })
        print("  ✓ %-46s %d×%d" % (os.path.relpath(path, out_root), *CANVAS[slot]))

    if "header" in only or not only:
        spec = deck["creative"]["header"]
        png = os.path.join(out_root, "creative", "header-3840x1646.png")
        compose_header(deck, deck["brand"], lang, png)
        png_jpg = png.replace(".png", ".jpg")
        with Image.open(png) as im:
            im.save(png_jpg, quality=92, optimize=True, subsampling=0)
        record("header", png, spec["headline"], spec.get("subtitle", ""), spec["visual"])
        record("header", png_jpg, spec["headline"], spec.get("subtitle", ""), spec["visual"])

    if "search" in only or not only:
        spec = deck["creative"]["search"]
        png = os.path.join(out_root, "creative", "search-1920x1280.png")
        compose_search(deck, deck["brand"], lang, png)
        png_jpg = png.replace(".png", ".jpg")
        with Image.open(png) as im:
            im.save(png_jpg, quality=92, optimize=True, subsampling=0)
        record("search", png, spec.get("title", ""), spec.get("subtitle", ""), spec["visual"])
        record("search", png_jpg, spec.get("title", ""), spec.get("subtitle", ""), spec["visual"])

    for slot in SCREEN_SLOTS:
        if only and slot not in only:
            continue
        items = (deck.get("screens") or {}).get(slot) or []
        for i, item in enumerate(items, 1):
            slug = item.get("slug") or re.sub(r"^\d+[-_ ]*", "",
                                             os.path.splitext(os.path.basename(item["raw"]))[0])
            png = os.path.join(out_root, slot, lang, "%02d-%s.png" % (i, slug))
            compose_screen(slot, item, deck, deck["brand"], lang, png)
            record(slot, png, item.get("title", ""), item.get("subtitle", ""), item.get("visual", ""))

    os.makedirs(out_root, exist_ok=True)
    with open(os.path.join(out_root, "manifest.json"), "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, ensure_ascii=False, indent=2)
    print("完成：%d 个文件 → %s" % (len(manifest["assets"]), out_root))


if __name__ == "__main__":
    main()
