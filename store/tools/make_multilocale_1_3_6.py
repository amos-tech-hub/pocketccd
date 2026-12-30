#!/usr/bin/env python3
"""
Generate localized 1206x2622 iPhone 6.3" App Store screenshots for Aurel 1.3.6+:
  - ja (refreshed hero #1 replacing dull twigs + 22-body UI at #2)
  - zh-Hant (new localized 5-screen set)
  - de-DE (new localized 5-screen set)
  - fr-FR (new localized 5-screen set)
  - Plus reordered copies of zh-Hans & en-US with 22-body UI moved to slot #2.

All outputs: exact 1206x2622, RGB, no alpha (per asc-screenshot-suite).
"""
from __future__ import annotations

import glob
import json
import os
import shutil
import unicodedata
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "store", "release-1_3_6_final", "iphone")

W, H = 1206, 2622

# Curated raw high-craft real photographs (zero already-captioned sources!)
P_HERO_WINDOW = os.path.join(ROOT, "pictures/1226/179824402100-365.WEBP")
P_CABINET_UI  = os.path.join(ROOT, "store/captures-1_3_2/iphone/02-cameras.png")
P_SURFERS     = os.path.join(ROOT, "store/samples-us/coastal-surfers-cc0.jpg")
P_PIER        = os.path.join(ROOT, "store/samples-us/golden-pier-cc0.jpg")
P_BLUEHOUR    = os.path.join(ROOT, "pictures/good/20261222_1809_5219_bluehour.jpg")
P_ARCH_ROOM   = os.path.join(ROOT, "pictures/1226/179824412200-921.WEBP")
P_X2D_SHADOWS = os.path.join(ROOT, "pictures/1226/20261226_092511_X2D.JPG")

BODY_T3   = os.path.join(ROOT, "Resources/Assets.xcassets/CameraBodyN1.imageset/CameraBodyN1@3x.png")
BODY_G200 = os.path.join(ROOT, "Resources/Assets.xcassets/CameraBodyK3.imageset/CameraBodyK3@3x.png")


def find_font_by_substr(substr: str) -> str:
    for fn in sorted(os.listdir("/System/Library/Fonts")):
        if substr in unicodedata.normalize("NFC", fn):
            return os.path.join("/System/Library/Fonts", fn)
    raise FileNotFoundError(f"Font containing {substr!r} not found")


FONT_JA_BOLD = find_font_by_substr("ヒラギノ角ゴシック W7")
FONT_JA_MED  = find_font_by_substr("ヒラギノ角ゴシック W4")
FONT_TC_BOLD = "/System/Library/Fonts/STHeiti Medium.ttc"
FONT_TC_MED  = "/System/Library/Fonts/STHeiti Light.ttc"
FONT_LATIN   = "/System/Library/Fonts/SFNS.ttf"
FONT_MONO    = "/System/Library/Fonts/SFNSMono.ttf"


def load_font(locale: str, role: str, size: int) -> ImageFont.FreeTypeFont:
    if locale == "ja":
        return ImageFont.truetype(FONT_JA_BOLD if role == "title" else FONT_JA_MED, size)
    if locale == "zh-Hant":
        return ImageFont.truetype(FONT_TC_BOLD if role == "title" else FONT_TC_MED, size)
    # Latin (de-DE, fr-FR)
    f = ImageFont.truetype(FONT_LATIN, size)
    try:
        f.set_variation_by_name("Bold" if role == "title" else "Medium")
    except Exception:
        pass
    return f


def fit_font(draw: ImageDraw.ImageDraw, text: str, locale: str, role: str, base_size: int, max_w: int) -> ImageFont.FreeTypeFont:
    size = base_size
    while size >= int(base_size * 0.72):
        f = load_font(locale, role, size)
        if draw.textlength(text, font=f) <= max_w:
            return f
        size -= 2
    return load_font(locale, role, size)


def open_rgb(path: str) -> Image.Image:
    return ImageOps.exif_transpose(Image.open(path)).convert("RGB")


def fit_cover(im: Image.Image, w: int, h: int, centering=(0.5, 0.5)) -> Image.Image:
    return ImageOps.fit(im, (w, h), method=Image.Resampling.LANCZOS, centering=centering)


def apply_top_scrim(canvas: Image.Image, height: int = 560, max_alpha: int = 195):
    scrim = Image.new("RGBA", (W, height), (0, 0, 0, 0))
    px = scrim.load()
    for y in range(height):
        t = 1.0 - (y / float(height))
        a = int(max_alpha * (t ** 1.45))
        for x in range(W):
            px[x, y] = (10, 10, 11, a)
    canvas.alpha_composite(scrim, (0, 0))


def draw_header_text(canvas: Image.Image, locale: str, title: str, subtitle: str, top_y: int = 118):
    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    max_w = int(W * 0.88)

    t_base = 84 if locale in ("ja", "zh-Hant") else 86
    s_base = 37 if locale in ("ja", "zh-Hant") else 36

    tf = fit_font(draw, title, locale, "title", t_base, max_w)
    sf = fit_font(draw, subtitle, locale, "sub", s_base, max_w)

    tb = draw.textbbox((0, 0), title, font=tf)
    tw, th = tb[2] - tb[0], tb[3] - tb[1]
    tx = (W - tw) // 2 - tb[0]
    ty = top_y - tb[1]

    # Subtle shadow for crisp legibility over photography
    draw.text((tx, ty + 4), title, font=tf, fill=(0, 0, 0, 110))
    draw.text((tx, ty), title, font=tf, fill=(252, 250, 246, 255))

    sb = draw.textbbox((0, 0), subtitle, font=sf)
    sw, sh = sb[2] - sb[0], sb[3] - sb[1]
    sx = (W - sw) // 2 - sb[0]
    sy = top_y + th + 34 - sb[1]
    draw.text((sx, sy + 2), subtitle, font=sf, fill=(0, 0, 0, 100))
    draw.text((sx, sy), subtitle, font=sf, fill=(238, 234, 226, 235))

    canvas.alpha_composite(overlay, (0, 0))


def draw_camera_badge(canvas: Image.Image, x: int, y: int, code: str, body_path: str):
    f = ImageFont.truetype(FONT_MONO, 30)
    tmp = ImageDraw.Draw(canvas)
    tw = int(tmp.textlength(code, font=f))
    tb = tmp.textbbox((0, 0), code, font=f)
    th = tb[3] - tb[1]

    icon = Image.open(body_path).convert("RGBA")
    target_h = 42
    icon = icon.resize((int(icon.width * target_h / max(1, icon.height)), target_h), Image.Resampling.LANCZOS)

    pad_x = 22
    pw = pad_x * 2 + icon.width + 14 + tw
    ph = 60
    pill = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    pd = ImageDraw.Draw(pill)
    pd.rounded_rectangle([0, 0, pw - 1, ph - 1], radius=ph // 2, fill=(14, 14, 16, 195), outline=(255, 250, 244, 65), width=2)
    pill.alpha_composite(icon, (pad_x, (ph - icon.height) // 2))
    pd.text((pad_x + icon.width + 14, (ph - th) // 2 - tb[1]), code, font=f, fill=(248, 245, 240, 245))
    canvas.alpha_composite(pill, (x, y))


def render_fullbleed(photo_path: str, locale: str, title: str, subtitle: str, centering=(0.5, 0.5)) -> Image.Image:
    base = fit_cover(open_rgb(photo_path), W, H, centering=centering).convert("RGBA")
    apply_top_scrim(base, height=560, max_alpha=195)
    draw_header_text(base, locale, title, subtitle, top_y=124)
    return base.convert("RGB")


def render_diptych(top_path: str, bot_path: str, locale: str, title: str, subtitle: str, badges: tuple[tuple[str, str], tuple[str, str]] | None = None) -> Image.Image:
    canvas = Image.new("RGBA", (W, H), (10, 10, 11, 255))
    gap = 12
    h1 = (H - gap) // 2
    h2 = H - gap - h1
    top_im = fit_cover(open_rgb(top_path), W, h1, centering=(0.5, 0.5)).convert("RGBA")
    bot_im = fit_cover(open_rgb(bot_path), W, h2, centering=(0.5, 0.5)).convert("RGBA")
    canvas.paste(top_im, (0, 0))
    canvas.paste(bot_im, (0, h1 + gap))
    apply_top_scrim(canvas, height=520, max_alpha=190)
    draw_header_text(canvas, locale, title, subtitle, top_y=124)
    if badges:
        draw_camera_badge(canvas, 44, h1 - 88, badges[0][0], badges[0][1])
        draw_camera_badge(canvas, 44, H - 88, badges[1][0], badges[1][1])
    return canvas.convert("RGB")


def render_cabinet_ui(locale: str, title: str, subtitle: str) -> Image.Image:
    # Dark obsidian editorial canvas matching existing 05-22-bodies style
    canvas = Image.new("RGBA", (W, H), (12, 12, 14, 255))
    # Subtle warm darkroom top glow
    glow = Image.new("RGBA", (W, 900), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([W // 2 - 520, -260, W // 2 + 520, 520], fill=(120, 72, 42, 48))
    glow = glow.filter(ImageFilter.GaussianBlur(radius=120))
    canvas.alpha_composite(glow, (0, 0))

    draw_header_text(canvas, locale, title, subtitle, top_y=118)

    # Frame the authentic 1206x2622 22-body UI capture cleanly below headline
    ui = open_rgb(P_CABINET_UI).convert("RGBA")
    target_w = int(W * 0.86)
    target_h = int(ui.height * target_w / ui.width)
    ui_resized = ui.resize((target_w, target_h), Image.Resampling.LANCZOS)

    radius = 68
    mask = Image.new("L", (target_w, target_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, target_w - 1, target_h - 1], radius=radius, fill=255)
    rounded = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    rounded.paste(ui_resized, (0, 0), mask)

    # Subtle metallic bezel border
    border = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    ImageDraw.Draw(border).rounded_rectangle([1, 1, target_w - 2, target_h - 2], radius=radius, outline=(255, 245, 235, 52), width=3)
    rounded = Image.alpha_composite(rounded, border)

    # Soft drop shadow
    x0 = (W - target_w) // 2
    y0 = 365
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([x0, y0 + 18, x0 + target_w, y0 + target_h + 18], radius=radius, fill=(0, 0, 0, 150))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=28))
    canvas = Image.alpha_composite(canvas, shadow)
    canvas.alpha_composite(rounded, (x0, y0))
    return canvas.convert("RGB")


LOCALE_SPECS = {
    "ja": [
        ("01-air-light.png", "full", P_HERO_WINDOW, "光と空気をそのまま直出", "過度なシャープ感ゼロ・35mmフィルム"),
        ("02-22-bodies.png", "ui", None, "22機種のクラシックボディ", "X2D・T3・GR3・G200 を収録"),
        ("03-golden-hour.png", "diptych_badges", (P_SURFERS, P_PIER), "黄金時刻の柔らかな階調", "逆光も白飛びしない・Live写真対応"),
        ("04-cinema-night.png", "full", P_BLUEHOUR, "夜の街に、映画の奥行き", "5219 シネマ・自然なハレーション"),
        ("05-lifetime.png", "diptych", (P_ARCH_ROOM, P_X2D_SHADOWS), "買い切り・サブスクなし", "RAW・24fpsシネマ・ネガ再現像"),
    ],
    "zh-Hant": [
        ("01-light-breath.png", "full", P_HERO_WINDOW, "拍出光影與呼吸感", "告別過度銳化 · 35mm 底片直出"),
        ("02-22-bodies.png", "ui", None, "22 台經典底片機身", "G200 · X100 · T3 · X2D 一次擁有"),
        ("03-golden-hour.png", "diptych_badges", (P_SURFERS, P_PIER), "黃金時刻柔潤高光", "逆光不發白 · 支援底片實況 Live"),
        ("04-bluehour-cinema.png", "full", P_BLUEHOUR, "藍調時刻電影感", "5219 電影卷 · 真實暗部與光暈"),
        ("05-lifetime.png", "diptych", (P_ARCH_ROOM, P_X2D_SHADOWS), "一次買斷 · 無需訂閱", "支援 ProRAW · 24fps · 底片無損重洗"),
    ],
    "de-DE": [
        ("01-zero-oversharpening.png", "full", P_HERO_WINDOW, "Keine Überschärfung", "Echter 35mm-Filmlook direkt ab Auslöser"),
        ("02-22-bodies.png", "ui", None, "22 ikonische Kameras", "X2D · 5219 · M11 · Gold 200 & mehr"),
        ("03-soft-highlights.png", "diptych_badges", (P_SURFERS, P_PIER), "Sanfte Lichter & Korn", "Organisches Filmkorn · Live-Fotos"),
        ("04-cinema-night.png", "full", P_BLUEHOUR, "24fps Kino-Atmosphäre", "5219 Kinofilm · tiefe Schatten & Glanz"),
        ("05-lifetime.png", "diptych", (P_ARCH_ROOM, P_X2D_SHADOWS), "Einmalkauf, kein Abo", "ProRAW · 24fps · verlustfrei entwickeln"),
    ],
    "fr-FR": [
        ("01-zero-oversharpening.png", "full", P_HERO_WINDOW, "Zéro sur-netteté", "Couleurs argentiques 35mm dès le déclic"),
        ("02-22-bodies.png", "ui", None, "22 boîtiers de légende", "X2D · 5219 · M11 · Gold 200 et plus"),
        ("03-soft-highlights.png", "diptych_badges", (P_SURFERS, P_PIER), "Hautes lumières douces", "Grain organique · Live Photos fluides"),
        ("04-cinema-night.png", "full", P_BLUEHOUR, "Cinéma 24 ips & nuit", "Pellicule 5219 · halation subtile"),
        ("05-lifetime.png", "diptych", (P_ARCH_ROOM, P_X2D_SHADOWS), "Achat unique, sans abo", "ProRAW · 24 ips · redéveloppement"),
    ],
}


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    generated = []
    for locale, screens in LOCALE_SPECS.items():
        ldir = os.path.join(OUT_DIR, locale)
        os.makedirs(ldir, exist_ok=True)
        for fname, kind, src, title, subtitle in screens:
            if kind == "full":
                im = render_fullbleed(src, locale, title, subtitle)
            elif kind == "ui":
                im = render_cabinet_ui(locale, title, subtitle)
            elif kind == "diptych_badges":
                im = render_diptych(src[0], src[1], locale, title, subtitle, badges=(("T3", BODY_T3), ("G200", BODY_G200)))
            elif kind == "diptych":
                im = render_diptych(src[0], src[1], locale, title, subtitle, badges=None)
            else:
                raise ValueError(kind)
            assert im.size == (W, H) and im.mode == "RGB", f"Invalid output {im.size} {im.mode}"
            out_path = os.path.join(ldir, fname)
            im.save(out_path, format="PNG", optimize=True)
            generated.append(out_path)

    # Also copy & reorder existing zh-Hans and en-US with 22-bodies moved to slot 02
    reorders = {
        "zh-Hans": [
            ("01-light-breath.png", "01-light-breath.png"),
            ("05-22-bodies.png", "02-22-bodies.png"),
            ("03-golden-hour.png", "03-golden-hour.png"),
            ("02-bluehour-cinema.png", "04-bluehour-cinema.png"),
            ("04-medium-shadows.png", "05-medium-shadows.png"),
        ],
        "en-US": [
            ("01-zero-ai.png", "01-zero-ai.png"),
            ("05-22-bodies.png", "02-22-bodies.png"),
            ("02-cinema-depth.png", "03-cinema-depth.png"),
            ("03-rich-shadows.png", "04-rich-shadows.png"),
            ("04-no-subscription.png", "05-no-subscription.png"),
        ],
    }
    for locale, mapping in reorders.items():
        src_dir = os.path.join(ROOT, "store/release-1_3_5/iphone", locale)
        dst_dir = os.path.join(OUT_DIR, locale)
        os.makedirs(dst_dir, exist_ok=True)
        for src_name, dst_name in mapping:
            im = Image.open(os.path.join(src_dir, src_name)).convert("RGB")
            assert im.size == (W, H), f"Unexpected size {im.size}"
            dst_path = os.path.join(dst_dir, dst_name)
            im.save(dst_path, format="PNG", optimize=True)
            generated.append(dst_path)

    print(f"Generated & verified {len(generated)} RGB 1206x2622 PNGs in {OUT_DIR}")


if __name__ == "__main__":
    main()
