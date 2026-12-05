#!/usr/bin/env python3
"""Brand-aligned 6-screen App Store screenshot generator (1206x2622, EN & zh-Hans).

Narrative arc (upgraded from single-trick night flash to long-term pocket camera brand):
  01-brand-hero.png       — Brand promise ("18 Calibrated Pocket Cameras.") + iconic candid shot
  02-camera-lineup.png    — 18 distinct physical camera bodies picker UI (full-day proof)
  03-direct-flash.png     — Original vs. IX8 Party Flash split comparison (visual knockout)
  04-develop-looks.png    — Same shot across 4 classic bodies (daylight + night + film + mono)
  05-pocket-roll.png      — 24-Shot Pocket Roll UI & 9:16 contact sheet ritual
  06-private-lifetime.png — Fixed titanium App Icon + ColorChecker, On-Device & Lifetime trust

Usage:
    /usr/bin/python3 store/tools/make_us_store_screens.py --locale en --out store/iphone/en
    /usr/bin/python3 store/tools/make_us_store_screens.py --locale zh-Hans --out store/iphone/zh-Hans
"""

import argparse
import os
from PIL import Image, ImageDraw, ImageEnhance, ImageFont, ImageOps

W, H = 1206, 2622
S = 2

SF = "/System/Library/Fonts/SFNS.ttf"
FALLBACK_EN = "/System/Library/Fonts/HelveticaNeue.ttc"
CJK_HIRAGINO = "/System/Library/Fonts/Hiragino Sans GB.ttc"
CJK_HEITI_MED = "/System/Library/Fonts/STHeiti Medium.ttc"
CJK_HEITI_LIGHT = "/System/Library/Fonts/STHeiti Light.ttc"

BG = (11, 12, 10)
PANEL = (20, 21, 19)
LINE = (46, 48, 44)
INK = (244, 243, 236)
MUTED = (156, 159, 151)
ACCENT = (240, 174, 61)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # store/
REPO = os.path.dirname(ROOT)
HERO_PHOTO = os.path.join(ROOT, "samples-us", "tokyo-alley-cc0.jpg")
FLASH_PHOTO = os.path.join(ROOT, "samples-us", "nyc-flash-hero.jpg")
FOUR_LOOKS_PHOTO = os.path.join(ROOT, "samples-us", "cafe-chairs-cc0.jpg")
ICON_PATH = os.path.join(REPO, "Resources", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")
UI_CAMERA = os.path.join(ROOT, "captures", "iphone", "01-camera-live.png")
UI_PICKER = os.path.join(ROOT, "captures", "iphone", "03-look-selector.png")
UI_ROLL = os.path.join(ROOT, "captures", "iphone", "04-roll-real.png")


COPY = {
    "en": {
        "brand_tag": "POCKET CCD",
        "s1_tag": "22 CLASSIC CAMERA BODIES",
        "s1_pill": "LEAVE YOUR HEAVY CAMERA AT HOME",
        "s1_title": ["Leave Your Camera", "at Home."],
        "s1_sub": "22 classic camera bodies — one always fits your eye.",
        "s1_foot": "5 iconic bodies free forever · Fast even on older iPhones",
        "s2_tag": "8 ICONIC BODIES + 14 MORE",
        "s2_title": ["Find Your Body.", "Just Shoot."],
        "s2_sub": "X2D · M11 · X100 · GR3 · S9 · Gold 200 · 4A · Pocket 4.",
        "s3_tag": "DIRECT FLASH PROOF",
        "s3_title": ["Direct Flash,", "Perfected."],
        "s3_sub": "Warm skin, soft bloom — Original vs. IX8 Flash (Free).",
        "s3_left_pill": "ORIGINAL",
        "s3_right_pill": "IX8 · FREE FLASH",
        "s3_foot": "Same photo, same crop · See the final look live in your viewfinder",
        "s4_tag": "REAL STRAIGHT-OUT-OF-SHUTTER",
        "s4_title": ["One Scene.", "Four Real Bodies."],
        "s4_sub": "Unedited Pocket CCD JPEGs — every body has its own soul.",
        "s4_cards": [
            ("M11", "M11 CLASSIC", (232, 72, 62), "real_m11"),
            ("X2D", "X2D NATURAL", (214, 152, 92), "real_x2d"),
            ("G200", "GOLD 200 · FREE", ACCENT, "real_g200"),
            ("S9", "S9 CINE", (98, 182, 232), "real_s9"),
        ],
        "s4_foot": "Switch bodies anytime · Real camera character, never generic filters",
        "s5_tag": "POCKET ROLL",
        "s5_title": ["24-Shot", "Pocket Roll."],
        "s5_sub": "Newest shots first · Curate, add notes & export JPEG or 9:16 sheet.",
        "s6_tag": "NO SUBSCRIPTION TRAP",
        "s6_title": ["5 Free Bodies.", "One-Time Unlock."],
        "s6_sub": "New life for older iPhones · 100% on-device & private.",
        "s6_bullets": [
            ("5 CLASSIC BODIES FREE FOREVER", "A70, IX8 Flash, X100 Neg, GR3 Street & Gold 200 — unlimited JPEG."),
            ("NEW LIFE FOR OLDER IPHONES", "Lightweight live LUT engine on iOS 17+ keeps older iPhones fast."),
            ("ONE-TIME LIFETIME UNLOCK", "Pay once to keep all 22 classic bodies forever, or flexible yearly."),
            ("100% PRIVATE & ON-DEVICE", "No accounts, no cloud uploads, no ads or tracking SDKs."),
        ],
    },
    "zh-Hans": {
        "brand_tag": "POCKET CCD",
        "s1_tag": "24 色卡实测校准",
        "s1_pill": "装进口袋的真相机色准",
        "s1_title": ["18 台实测校准", "口袋真相机。"],
        "s1_sub": "CCD、胶片与中画幅，按下快门即成片。",
        "s1_foot": "A70 永久免费 · 其余 17 台机身均可实拍体验",
        "s2_tag": "经典机身阵容",
        "s2_title": ["18 台经典机身", "全天候直出。"],
        "s2_sub": "CCD · 中画幅 · 胶片 · 电影 · 拍立得，一机切换。",
        "s3_tag": "直闪实测对比",
        "s3_title": ["告别发蜡直闪", "还原 2003 质感。"],
        "s3_sub": "iPhone 原图 vs IX8 派对直闪，取景器所见即所得。",
        "s3_left_pill": "iPhone 原图",
        "s3_right_pill": "IX8 · 派对直闪",
        "s3_foot": "同图同裁切实测 · 告别惨白与过度锐化",
        "s4_tag": "全天候无损重洗",
        "s4_title": ["同一瞬间", "四种经典色彩。"],
        "s4_sub": "保留原图底片，随时用 18 台机身无损重洗。",
        "s4_cards": [
            ("A70", "暖调日常 · WARM DAILY", ACCENT, "a7"),
            ("IX8", "派对直闪 · PARTY FLASH", (245, 98, 76), "a8"),
            ("NC", "经典负片 · CLASSIC NEG", (120, 196, 152), "nc"),
            ("BW", "银盐黑白 · SILVER MONO", (220, 222, 218), "m1"),
        ],
        "s4_foot": "白天扫街与夜晚人像兼顾 · 原图永久保留本地",
        "s5_tag": "口袋胶卷",
        "s5_title": ["24 张口袋胶卷", "找回拍照仪式感。"],
        "s5_sub": "选片、写下日记，一键导出 9:16 接触印相单。",
        "s6_tag": "本地离线 · 透明买断",
        "s6_title": ["100% 本地离线", "无订阅绑架。"],
        "s6_sub": "支持照片、实况与视频 · 真实色准，拒绝廉价滤镜感。",
        "s6_bullets": [
            ("24 色卡实测校准", "精准还原高光滚降、暗部密度与自然肤色，不做粗糙滤镜。"),
            ("A70 暖调日常永久免费", "无限全分辨率拍摄、24 张口袋胶卷、日期印记与自由分享。"),
            ("提供一次性买断选项", "一次解锁全部 18 台机身，也提供灵活年卡，绝不强迫订阅。"),
            ("100% 设备端本地处理", "无需注册登录，不上传云端，无广告与第三方追踪。"),
        ],
    },
}


def load_font(px, weight="Heavy", locale="en"):
    if locale.startswith("zh"):
        is_bold = weight in ("Heavy", "Bold", "Semibold")
        if os.path.exists(CJK_HIRAGINO):
            try:
                # Hiragino Sans GB.ttc: index 2 is W6 (Bold), index 0 is W3 (Regular)
                return ImageFont.truetype(CJK_HIRAGINO, int(round(px * S)), index=2 if is_bold else 0)
            except Exception:
                pass
        path = CJK_HEITI_MED if is_bold and os.path.exists(CJK_HEITI_MED) else CJK_HEITI_LIGHT
        return ImageFont.truetype(path, int(round(px * S)))
    path = SF if os.path.exists(SF) else FALLBACK_EN
    f = ImageFont.truetype(path, int(round(px * S)))
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def fit_cover(img, target_w, target_h, cx=0.5, cy=0.5):
    sw, sh = img.size
    ratio = target_w / target_h
    if sw / sh > ratio:
        nw = int(sh * ratio)
        nh = sh
    else:
        nw = sw
        nh = int(sw / ratio)
    left = int(min(max(cx * sw - nw / 2, 0), sw - nw))
    top = int(min(max(cy * sh - nh / 2, 0), sh - nh))
    return img.crop((left, top, left + nw, top + nh)).resize((target_w, target_h), Image.LANCZOS)


def apply_grade(img, mode):
    im = img.convert("RGB")
    if mode == "flat":
        im = ImageEnhance.Color(im).enhance(0.58)
        im = ImageEnhance.Contrast(im).enhance(0.84)
        im = ImageEnhance.Brightness(im).enhance(1.06)
        r, g, b = im.split()
        r = r.point(lambda v: int(v * 0.94))
        b = b.point(lambda v: min(255, int(v * 1.07)))
        return Image.merge("RGB", (r, g, b))
    if mode == "a7":
        im = ImageEnhance.Color(im).enhance(1.12)
        im = ImageEnhance.Contrast(im).enhance(1.08)
        r, g, b = im.split()
        r = r.point(lambda v: min(255, int(v * 1.06)))
        b = b.point(lambda v: int(v * 0.90))
        return Image.merge("RGB", (r, g, b))
    if mode == "a8":
        im = ImageEnhance.Contrast(im).enhance(1.24)
        im = ImageEnhance.Color(im).enhance(1.18)
        im = ImageEnhance.Brightness(im).enhance(1.03)
        return im
    if mode == "nc":
        im = ImageEnhance.Contrast(im).enhance(1.16)
        im = ImageEnhance.Color(im).enhance(0.86)
        r, g, b = im.split()
        r = r.point(lambda v: min(255, int(v * 0.98 + (8 if v > 150 else -4))))
        g = g.point(lambda v: min(255, int(v * 1.03)))
        b = b.point(lambda v: min(255, int(v * 0.94 + (10 if v < 90 else -4))))
        return Image.merge("RGB", (r, g, b))
    if mode == "m1":
        g = ImageOps.grayscale(im)
        g = ImageEnhance.Contrast(g).enhance(1.30)
        return g.convert("RGB")
    return im


def rounded_rect_mask(size, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return m


class Canvas:
    def __init__(self, locale="en", bg=BG):
        self.locale = locale
        self.img = Image.new("RGB", (W * S, H * S), bg)
        self.d = ImageDraw.Draw(self.img)

    def fit_font(self, text, start_px, weight, max_w, min_px=20):
        px = start_px
        while px > min_px:
            f = load_font(px, weight, self.locale)
            b = self.d.textbbox((0, 0), text, font=f)
            if (b[2] - b[0]) / S <= max_w:
                return f
            px -= 2
        return load_font(min_px, weight, self.locale)

    def text(self, x, y, s, f, fill, anchor="lt"):
        b = self.d.textbbox((0, 0), s, font=f)
        w, h = (b[2] - b[0]) / S, (b[3] - b[1]) / S
        left = x - w / 2 if anchor[0] == "m" else (x - w if anchor[0] == "r" else x)
        top = y - h / 2 if anchor[1] == "m" else y
        self.d.text(((left - b[0] / S) * S, (top - b[1] / S) * S), s, font=f, fill=fill)
        return w, h

    def multiline_fit(self, x, y, lines, start_px, weight, fill, max_w, line_gap=16, anchor="lt"):
        # Use a single consistent font size across all lines of the headline
        px = start_px
        while px > 48:
            f = load_font(px, weight, self.locale)
            widest = max((self.d.textbbox((0, 0), line, font=f)[2] - self.d.textbbox((0, 0), line, font=f)[0]) / S for line in lines)
            if widest <= max_w:
                break
            px -= 2
        f = load_font(px, weight, self.locale)
        cy = y
        for line in lines:
            _, h = self.text(x, cy, line, f, fill, anchor=anchor)
            cy += h + line_gap
        return cy

    def pill(self, x, y, label, bg=ACCENT, fg=(11, 12, 10)):
        f = load_font(25, "Bold", self.locale)
        b = self.d.textbbox((0, 0), label, font=f)
        tw, th = (b[2] - b[0]) / S, (b[3] - b[1]) / S
        pw, ph = tw + 44, th + 26
        self.d.rounded_rectangle(
            [x * S, y * S, (x + pw) * S, (y + ph) * S],
            radius=int(14 * S),
            fill=bg,
        )
        self.text(x + pw / 2, y + ph / 2, label, f, fg, anchor="mm")
        return pw, ph

    def scrim(self, x, y, w, h, top_alpha=0, bottom_alpha=230):
        px, py, pw, ph = int(x * S), int(y * S), int(w * S), int(h * S)
        layer = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for i in range(ph):
            t = i / max(1, ph - 1)
            a = int(top_alpha + (bottom_alpha - top_alpha) * (t ** 1.35))
            d.line([(0, i), (pw - 1, i)], fill=(11, 12, 10, a))
        base = self.img.crop((px, py, px + pw, py + ph)).convert("RGBA")
        self.img.paste(Image.alpha_composite(base, layer).convert("RGB"), (px, py))
        self.d = ImageDraw.Draw(self.img)

    def paste_rounded(self, src, x, y, w, h, radius=42, border=LINE, border_w=3):
        resized = src.resize((int(w * S), int(h * S)), Image.LANCZOS)
        mask = rounded_rect_mask(resized.size, int(radius * S))
        self.img.paste(resized, (int(x * S), int(y * S)), mask)
        self.d = ImageDraw.Draw(self.img)
        if border:
            self.d.rounded_rectangle(
                [int(x * S), int(y * S), int((x + w) * S), int((y + h) * S)],
                radius=int(radius * S),
                outline=border,
                width=int(border_w * S),
            )

    def header_bar(self, tag):
        self.text(72, 86, "POCKET CCD", load_font(28, "Bold", "en"), INK)
        self.text(W - 72, 86, tag, load_font(25, "Semibold", self.locale), ACCENT, anchor="rt")

    def save(self, path):
        self.img.resize((W, H), Image.LANCZOS).convert("RGB").save(path, format="PNG")


def make_01_brand_hero(hero, out_dir, locale, t):
    c = Canvas(locale)
    photo = fit_cover(apply_grade(hero, "a7"), W * S, int(2020 * S), cx=0.48, cy=0.50)
    c.img.paste(photo, (0, 0))
    c.d = ImageDraw.Draw(c.img)
    c.scrim(0, 0, W, 320, top_alpha=185, bottom_alpha=0)
    c.scrim(0, 1280, W, 740, top_alpha=0, bottom_alpha=255)

    c.text(W - 76, 1740, "28 11 '26", load_font(44, "Bold", "en"), (255, 132, 48), anchor="rt")
    c.header_bar(t["s1_tag"])
    c.pill(72, 1885, t["s1_pill"])
    end_y = c.multiline_fit(72, 1985, t["s1_title"], 104 if locale == "en" else 96, "Heavy", INK, W - 144, line_gap=18)
    sub_f = c.fit_font(t["s1_sub"], 38 if locale == "en" else 36, "Medium", W - 144)
    c.text(72, max(end_y + 26, 2285), t["s1_sub"], sub_f, MUTED)
    foot_f = c.fit_font(t["s1_foot"], 28, "Semibold", W - 144)
    c.text(72, 2450, t["s1_foot"], foot_f, ACCENT)
    c.save(os.path.join(out_dir, "01-brand-hero.png"))


def make_02_camera_lineup(out_dir, locale, t):
    c = Canvas(locale)
    c.header_bar(t["s2_tag"])
    end_y = c.multiline_fit(72, 180, t["s2_title"], 104 if locale == "en" else 94, "Heavy", INK, W - 144, line_gap=18)
    sub_f = c.fit_font(t["s2_sub"], 34, "Medium", W - 144)
    c.text(72, max(end_y + 22, 445), t["s2_sub"], sub_f, MUTED)

    # Render curated 2x4 studio grid of the 8 real Iconic Camera Bodies directly from Assets.xcassets
    bodies = [
        ("X100", "X100 Neg", "F1", True, (240, 174, 61)),
        ("GR3", "GR3 Street", "R1", True, (195, 198, 202)),
        ("G200", "Gold 200", "K3", True, (244, 188, 52)),
        ("X2D", "X2D Natural", "H1", False, (214, 152, 92)),
        ("M11", "M11 Classic", "L1", False, (232, 72, 62)),
        ("PK4", "Pocket 4", "V4", False, (96, 188, 245)),
        ("S9", "S9 Cine", "S1", False, (108, 178, 224)),
        ("4A", "4A Twin · 1:1", "4A", False, (230, 184, 96)),
    ]
    gap_x, gap_y = 28, 28
    cw = (W - 144 - gap_x) / 2
    ch = 415
    start_y = 545
    assets_root = os.path.join(REPO, "Resources", "Assets.xcassets")

    for idx, (badge, title, short, is_free, accent) in enumerate(bodies):
        col = idx % 2
        row = idx // 2
        x = 72 + col * (cw + gap_x)
        y = start_y + row * (ch + gap_y)
        c.d.rounded_rectangle(
            [int(x * S), int(y * S), int((x + cw) * S), int((y + ch) * S)],
            radius=int(32 * S), fill=PANEL, outline=LINE, width=int(2 * S)
        )
        # Badge pill top-left
        c.d.rounded_rectangle(
            [int((x + 24) * S), int((y + 24) * S), int((x + 132) * S), int((y + 66) * S)],
            radius=int(12 * S), fill=(32, 34, 30), outline=accent, width=int(1.5 * S)
        )
        c.text(x + 78, y + 45, badge, load_font(22, "Bold", "en"), INK, anchor="mm")
        if is_free:
            c.d.rounded_rectangle(
                [int((x + cw - 118) * S), int((y + 24) * S), int((x + cw - 24) * S), int((y + 66) * S)],
                radius=int(12 * S), fill=ACCENT
            )
            c.text(x + cw - 71, y + 45, "FREE", load_font(20, "Bold", "en"), (14, 15, 12), anchor="mm")

        # Real transparent camera body studio cutout
        img_path = os.path.join(assets_root, f"CameraBody{short}.imageset", f"CameraBody{short}@3x.png")
        if os.path.exists(img_path):
            body_im = Image.open(img_path).convert("RGBA")
            max_bw = int((cw - 90) * S)
            max_bh = int(215 * S)
            bw, bh = body_im.size
            sc = min(max_bw / bw, max_bh / bh)
            nw, nh = max(1, int(bw * sc)), max(1, int(bh * sc))
            body_im = body_im.resize((nw, nh), Image.LANCZOS)
            px = int((x + cw / 2) * S - nw / 2)
            py = int((y + 195) * S - nh / 2)
            c.img.paste(body_im, (px, py), body_im)

        c.text(x + cw / 2, y + ch - 46, title, load_font(30, "Bold", "en"), INK, anchor="mm")

    foot_text = "Plus 14 more CCD, portrait, film, cinema & instant bodies (22 total)"
    foot_f = c.fit_font(foot_text, 28, "Semibold", W - 144)
    c.text(W / 2, 2365, foot_text, foot_f, ACCENT, anchor="mt")
    c.save(os.path.join(out_dir, "02-camera-lineup.png"))


def make_03_direct_flash(hero, out_dir, locale, t):
    c = Canvas(locale)
    c.header_bar(t["s3_tag"])
    end_y = c.multiline_fit(72, 180, t["s3_title"], 98 if locale == "en" else 92, "Heavy", INK, W - 144, line_gap=18)
    sub_f = c.fit_font(t["s3_sub"], 36 if locale == "en" else 34, "Medium", W - 144)
    c.text(72, max(end_y + 22, 445), t["s3_sub"], sub_f, MUTED)

    box_x, box_y, box_w, box_h = 72, 560, W - 144, 1760
    left_img = fit_cover(apply_grade(hero, "flat"), int(box_w * S), int(box_h * S), cx=0.5, cy=0.46)
    right_img = fit_cover(apply_grade(hero, "a8"), int(box_w * S), int(box_h * S), cx=0.5, cy=0.46)

    split = Image.new("RGB", (int(box_w * S), int(box_h * S)))
    half = int(box_w * S // 2)
    split.paste(left_img.crop((0, 0, half, int(box_h * S))), (0, 0))
    split.paste(right_img.crop((half, 0, int(box_w * S), int(box_h * S))), (half, 0))

    c.paste_rounded(split, box_x, box_y, box_w, box_h, radius=44, border=LINE, border_w=3)
    mid_x = int((box_x + box_w / 2) * S)
    c.d.line([(mid_x, int(box_y * S)), (mid_x, int((box_y + box_h) * S))], fill=ACCENT, width=int(4 * S))

    c.pill(box_x + 34, box_y + 38, t["s3_left_pill"], bg=(24, 25, 23), fg=INK)
    c.pill(box_x + box_w / 2 + 34, box_y + 38, t["s3_right_pill"], bg=ACCENT, fg=(11, 12, 10))
    c.text(box_x + box_w - 44, box_y + box_h - 90, "28 11 '26", load_font(38, "Bold", "en"), (255, 132, 48), anchor="rt")

    foot_f = c.fit_font(t["s3_foot"], 30, "Medium", W - 144)
    c.text(W / 2, 2410, t["s3_foot"], foot_f, MUTED, anchor="mt")
    c.save(os.path.join(out_dir, "03-direct-flash.png"))


def make_04_develop_looks(hero, out_dir, locale, t):
    c = Canvas(locale)
    c.header_bar(t["s4_tag"])
    end_y = c.multiline_fit(72, 180, t["s4_title"], 102 if locale == "en" else 94, "Heavy", INK, W - 144, line_gap=18)
    sub_f = c.fit_font(t["s4_sub"], 34, "Medium", W - 144)
    c.text(72, max(end_y + 22, 445), t["s4_sub"], sub_f, MUTED)

    gap = 28
    cw = (W - 144 - gap) / 2
    ch = 840
    start_y = 565
    real_samples = {
        "real_m11": os.path.join(REPO, "pictures", "12051", "2B81D3CF-6052-40B1-A405-7B5874F8D29D.jpg"),
        "real_x2d": os.path.join(REPO, "pictures", "12051", "580CA1D4-2B2D-4908-A64C-024468E061B7.jpg"),
        "real_g200": os.path.join(REPO, "pictures", "12051", "D9C1E411-1B76-48DF-92CC-E0DF6F0475B9.jpg"),
        "real_s9": os.path.join(REPO, "pictures", "12051", "9040EBAA-E6E6-4C41-AA6B-8C784E7D7EE7.jpg"),
    }
    # Resolve real sample paths by prefix in pictures/12051
    p12051 = os.path.join(REPO, "pictures", "12051")
    if os.path.isdir(p12051):
        prefixes = {"real_m11": "2B81D3CF", "real_x2d": "580CA1D4", "real_g200": "D9C1E411", "real_s9": "9040EBAA"}
        for k, pref in prefixes.items():
            for fn in os.listdir(p12051):
                if fn.startswith(pref):
                    real_samples[k] = os.path.join(p12051, fn)
                    break

    for idx, (code, name, color, mode) in enumerate(t["s4_cards"]):
        col = idx % 2
        row = idx // 2
        x = 72 + col * (cw + gap)
        y = start_y + row * (ch + gap)
        if mode in real_samples and os.path.exists(real_samples[mode]):
            src_im = ImageOps.exif_transpose(Image.open(real_samples[mode])).convert("RGB")
            pic = fit_cover(src_im, int(cw * S), int(ch * S), cx=0.5, cy=0.52)
        else:
            pic = fit_cover(apply_grade(hero, mode), int(cw * S), int(ch * S), cx=0.5, cy=0.42)
        c.paste_rounded(pic, x, y, cw, ch, radius=32, border=LINE, border_w=2)
        c.scrim(x, y + ch - 210, cw, 210, top_alpha=0, bottom_alpha=225)
        c.d.ellipse([int((x + 28) * S), int((y + ch - 82) * S), int((x + 48) * S), int((y + ch - 62) * S)], fill=color)
        c.text(x + 62, y + ch - 88, code, load_font(34, "Bold", "en"), INK)
        name_f = c.fit_font(name, 22, "Semibold", cw - 56)
        c.text(x + 28, y + ch - 46, name, name_f, MUTED)

    foot_f = c.fit_font(t["s4_foot"], 30, "Medium", W - 144)
    c.text(W / 2, 2360, t["s4_foot"], foot_f, MUTED, anchor="mt")
    c.save(os.path.join(out_dir, "04-develop-looks.png"))


def make_05_pocket_roll(out_dir, locale, t):
    c = Canvas(locale)
    c.header_bar(t["s5_tag"])
    end_y = c.multiline_fit(72, 180, t["s5_title"], 102 if locale == "en" else 92, "Heavy", INK, W - 144, line_gap=18)
    sub_f = c.fit_font(t["s5_sub"], 34, "Medium", W - 144)
    c.text(72, max(end_y + 22, 445), t["s5_sub"], sub_f, MUTED)

    ui = Image.open(UI_ROLL).convert("RGB")
    uw, uh = ui.size
    frame_w = 880
    frame_h = int(frame_w * (uh / uw))
    frame_x = (W - frame_w) / 2
    frame_y = 560
    c.paste_rounded(ui, frame_x, frame_y, frame_w, min(frame_h, 1920), radius=68, border=(72, 74, 68), border_w=6)
    c.save(os.path.join(out_dir, "05-pocket-roll.png"))


def make_06_private_lifetime(out_dir, locale, t):
    c = Canvas(locale)
    c.header_bar(t["s6_tag"])

    icon = Image.open(ICON_PATH).convert("RGB")
    icon_sz = 340
    c.paste_rounded(icon, (W - icon_sz) / 2, 285, icon_sz, icon_sz, radius=82, border=(85, 88, 82), border_w=4)

    end_y = c.multiline_fit(W / 2, 705, t["s6_title"], 92 if locale == "en" else 88, "Heavy", INK, W - 144, line_gap=18, anchor="mt")
    sub_f = c.fit_font(t["s6_sub"], 34 if locale == "en" else 32, "Medium", W - 144)
    c.text(W / 2, max(end_y + 24, 985), t["s6_sub"], sub_f, ACCENT, anchor="mt")

    y = 1190
    for title, desc in t["s6_bullets"]:
        c.d.rounded_rectangle([72 * S, y * S, (W - 72) * S, (y + 236) * S], radius=int(28 * S), fill=PANEL, outline=LINE, width=int(2 * S))
        c.d.ellipse([112 * S, (y + 52) * S, 134 * S, (y + 74) * S], fill=ACCENT)
        tf = c.fit_font(title, 32, "Bold", W - 270)
        df = c.fit_font(desc, 30, "Medium", W - 224)
        c.text(158, y + 44, title, tf, INK)
        c.text(112, y + 120, desc, df, MUTED)
        y += 270

    c.save(os.path.join(out_dir, "06-private-lifetime.png"))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--locale", choices=["en", "zh-Hans"], default="en")
    parser.add_argument("--out", default=None)
    parser.add_argument("--hero", default=HERO_PHOTO)
    args = parser.parse_args()

    out_dir = args.out or os.path.join(ROOT, "iphone", args.locale)
    os.makedirs(out_dir, exist_ok=True)

    # Remove legacy filenames from previous ordering so the folder stays clean for ASC upload
    for old in (
        "01-flash-hero.png",
        "02-before-after.png",
        "03-camera-ui.png",
        "06-no-subscription.png",
        "01-warm-green-silver.png",
        "02-flash-cold-glow.png",
        "03-film-medium-silver.png",
    ):
        p = os.path.join(out_dir, old)
        if os.path.exists(p):
            os.remove(p)

    t = COPY[args.locale]
    hero = Image.open(args.hero).convert("RGB")
    flash = Image.open(FLASH_PHOTO).convert("RGB")
    four_looks = Image.open(FOUR_LOOKS_PHOTO).convert("RGB")
    make_01_brand_hero(hero, out_dir, args.locale, t)
    make_02_camera_lineup(out_dir, args.locale, t)
    make_03_direct_flash(flash, out_dir, args.locale, t)
    make_04_develop_looks(four_looks, out_dir, args.locale, t)
    make_05_pocket_roll(out_dir, args.locale, t)
    make_06_private_lifetime(out_dir, args.locale, t)
    print(f"Generated 6 {args.locale} App Store screenshots in {out_dir}")


if __name__ == "__main__":
    main()
