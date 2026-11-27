#!/usr/bin/env python3
"""High-converting 6-screen US App Store screenshot generator (1206x2622).

Replaces the 3 dark overpass strips with a 6-screen emotional + product narrative:
  01-flash-hero.png      — Candid 2000s direct-flash portrait + 4-word hook
  02-before-after.png    — Flat phone photo vs Pocket CCD direct-flash color split
  03-camera-ui.png       — Real camera viewfinder UI + 8 bodies strip
  04-develop-looks.png   — Same portrait across 4 distinct camera bodies (2x2)
  05-pocket-roll.png     — Pocket Roll 24-shot contact sheet UI
  06-no-subscription.png — Retro lens icon + "Pay Once. Shoot Forever."

Usage:
    python3 store/tools/make_us_store_screens.py --out store/iphone/en
"""

import argparse
import os
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont, ImageOps

W, H = 1206, 2622
S = 2

SF = "/System/Library/Fonts/SFNS.ttf"
FALLBACK = "/System/Library/Fonts/HelveticaNeue.ttc"

BG = (11, 12, 10)
PANEL = (20, 21, 19)
LINE = (46, 48, 44)
INK = (244, 243, 236)
MUTED = (148, 151, 143)
ACCENT = (240, 174, 61)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # store/
REPO = os.path.dirname(ROOT)
HERO_PHOTO = os.path.join(ROOT, "samples-us", "nyc-flash-hero.jpg")
ICON_PATH = os.path.join(REPO, "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")
UI_CAMERA = os.path.join(ROOT, "captures", "iphone", "01-camera.png")
UI_ROLL = os.path.join(ROOT, "captures", "iphone", "04-roll.png")


def load_font(px, weight="Heavy"):
    path = SF if os.path.exists(SF) else FALLBACK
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
    """Lightweight photographic grade variants for the store comparison cards."""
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
    if mode == "c1":
        im = ImageEnhance.Contrast(im).enhance(1.14)
        im = ImageEnhance.Color(im).enhance(0.95)
        r, g, b = im.split()
        r = r.point(lambda v: int(v * 0.92))
        g = g.point(lambda v: min(255, int(v * 1.02)))
        b = b.point(lambda v: min(255, int(v * 1.12)))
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
    def __init__(self, bg=BG):
        self.img = Image.new("RGB", (W * S, H * S), bg)
        self.d = ImageDraw.Draw(self.img)

    def text(self, x, y, s, f, fill, anchor="lt"):
        b = self.d.textbbox((0, 0), s, font=f)
        w, h = (b[2] - b[0]) / S, (b[3] - b[1]) / S
        left = x - w / 2 if anchor[0] == "m" else (x - w if anchor[0] == "r" else x)
        top = y - h / 2 if anchor[1] == "m" else y
        self.d.text(((left - b[0] / S) * S, (top - b[1] / S) * S), s, font=f, fill=fill)
        return w, h

    def multiline(self, x, y, lines, f, fill, line_gap=14, anchor="lt"):
        cy = y
        for line in lines:
            _, h = self.text(x, cy, line, f, fill, anchor=anchor)
            cy += h + line_gap
        return cy

    def pill(self, x, y, label, bg=ACCENT, fg=(11, 12, 10)):
        f = load_font(26, "Bold")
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
        self.text(72, 86, "POCKET CCD", load_font(28, "Bold"), INK)
        self.text(W - 72, 86, tag, load_font(26, "Semibold"), ACCENT, anchor="rt")

    def save(self, path):
        self.img.resize((W, H), Image.LANCZOS).save(path, format="PNG")


def make_01_hero(hero, out_dir):
    c = Canvas()
    photo = fit_cover(apply_grade(hero, "a8"), W * S, int(2020 * S), cx=0.5, cy=0.45)
    c.img.paste(photo, (0, 0))
    c.d = ImageDraw.Draw(c.img)
    c.scrim(0, 0, W, 320, top_alpha=180, bottom_alpha=0)
    c.scrim(0, 1250, W, H - 1250, top_alpha=0, bottom_alpha=255)

    # Authentic CCD date stamp on the photo
    c.text(W - 76, 1740, "25 11 '26", load_font(44, "Bold"), (255, 132, 48), anchor="rt")

    c.header_bar("A8 · PARTY FLASH")
    c.pill(72, 1890, "3 FREE SHOTS ON EVERY PRO CAMERA")
    c.multiline(72, 1986, ["Real 2000s", "Digicam Flash."], load_font(108, "Heavy"), INK, line_gap=16)
    c.text(72, 2290, "Direct flash glow, authentic CCD color & honest grain.", load_font(38, "Medium"), MUTED)
    c.text(72, 2450, "A7 free forever · 3-day free trial or one-time lifetime unlock", load_font(28, "Semibold"), ACCENT)
    c.save(os.path.join(out_dir, "01-flash-hero.png"))


def make_02_before_after(hero, out_dir):
    c = Canvas()
    c.header_bar("STRAIGHT OUT OF CAMERA")
    c.multiline(72, 180, ["No Filters.", "True CCD Color."], load_font(102, "Heavy"), INK, line_gap=14)
    c.text(72, 445, "Real-time highlight bloom, flash falloff & sensor grain.", load_font(36, "Medium"), MUTED)

    box_x, box_y, box_w, box_h = 72, 560, W - 144, 1760
    left_img = fit_cover(apply_grade(hero, "flat"), int(box_w * S), int(box_h * S), cx=0.5, cy=0.46)
    right_img = fit_cover(apply_grade(hero, "a8"), int(box_w * S), int(box_h * S), cx=0.5, cy=0.46)

    split = Image.new("RGB", (int(box_w * S), int(box_h * S)))
    half = int(box_w * S // 2)
    split.paste(left_img.crop((0, 0, half, int(box_h * S))), (0, 0))
    split.paste(right_img.crop((half, 0, int(box_w * S), int(box_h * S))), (half, 0))

    c.paste_rounded(split, box_x, box_y, box_w, box_h, radius=44, border=LINE, border_w=3)
    # Center divider line
    mid_x = int((box_x + box_w / 2) * S)
    c.d.line([(mid_x, int(box_y * S)), (mid_x, int((box_y + box_h) * S))], fill=ACCENT, width=int(4 * S))

    c.pill(box_x + 34, box_y + 38, "PHONE CAMERA", bg=(24, 25, 23), fg=INK)
    c.pill(box_x + box_w / 2 + 34, box_y + 38, "POCKET CCD · A8", bg=ACCENT, fg=(11, 12, 10))
    c.text(box_x + box_w - 44, box_y + box_h - 90, "25 11 '26", load_font(38, "Bold"), (255, 132, 48), anchor="rt")

    c.text(W / 2, 2410, "Zero post-editing · See the final look live in your viewfinder", load_font(30, "Medium"), MUTED, anchor="mt")
    c.save(os.path.join(out_dir, "02-before-after.png"))


def make_03_camera_ui(hero, out_dir):
    c = Canvas()
    c.header_bar("LIVE VIEWFINDER")
    c.multiline(72, 180, ["8 Distinct", "Pocket Cameras."], load_font(102, "Heavy"), INK, line_gap=14)
    c.text(72, 445, "A7 · A8 · C1 · N2 · N1 · H1 · P3 · M1 — try all 8 live.", load_font(36, "Medium"), MUTED)

    ui = Image.open(UI_CAMERA).convert("RGB")
    # Replace the synthetic illustration inside the viewfinder with our real NYC flash portrait
    uw, uh = ui.size
    vf_top, vf_bot = int(uh * 0.165), int(uh * 0.758)
    vf_img = fit_cover(apply_grade(hero, "a7"), uw, vf_bot - vf_top, cx=0.5, cy=0.45)
    ui.paste(vf_img, (0, vf_top))
    # Subtle rule-of-thirds & date stamp overlay on the live viewfinder
    ud = ImageDraw.Draw(ui, "RGBA")
    for frac in (1 / 3, 2 / 3):
        gx = int(uw * frac)
        gy = vf_top + int((vf_bot - vf_top) * frac)
        ud.line([(gx, vf_top), (gx, vf_bot)], fill=(255, 255, 255, 65), width=2)
        ud.line([(0, gy), (uw, gy)], fill=(255, 255, 255, 65), width=2)
    f_stamp = ImageFont.truetype(SF if os.path.exists(SF) else FALLBACK, int(uw * 0.042))
    ud.text((int(uw * 0.72), int(vf_bot - uw * 0.09)), "25 11 '26", font=f_stamp, fill=(255, 168, 62, 235))

    frame_w = 880
    frame_h = int(frame_w * (uh / uw))
    frame_x = (W - frame_w) / 2
    frame_y = 560
    c.paste_rounded(ui, frame_x, frame_y, frame_w, min(frame_h, 1920), radius=68, border=(72, 74, 68), border_w=6)
    c.save(os.path.join(out_dir, "03-camera-ui.png"))


def make_04_develop_looks(hero, out_dir):
    c = Canvas()
    c.header_bar("DIGITAL NEGATIVES")
    c.multiline(72, 180, ["Shoot Once.", "Develop Any Look."], load_font(98, "Heavy"), INK, line_gap=14)
    c.text(72, 445, "Every shot keeps its untouched negative for re-developing.", load_font(35, "Medium"), MUTED)

    cards = [
        ("A7", "WARM 2003", ACCENT, "a7"),
        ("A8", "PARTY FLASH", (245, 98, 76), "a8"),
        ("C1", "COLD SHARP", (110, 190, 245), "c1"),
        ("M1", "SILVER MONO", (220, 222, 218), "m1"),
    ]
    gap = 28
    cw = (W - 144 - gap) / 2
    ch = 840
    start_y = 565
    for idx, (code, name, color, mode) in enumerate(cards):
        col = idx % 2
        row = idx // 2
        x = 72 + col * (cw + gap)
        y = start_y + row * (ch + gap)
        pic = fit_cover(apply_grade(hero, mode), int(cw * S), int(ch * S), cx=0.5, cy=0.42)
        c.paste_rounded(pic, x, y, cw, ch, radius=32, border=LINE, border_w=2)
        c.scrim(x, y + ch - 210, cw, 210, top_alpha=0, bottom_alpha=225)
        c.d.ellipse([int((x + 28) * S), int((y + ch - 82) * S), int((x + 48) * S), int((y + ch - 62) * S)], fill=color)
        c.text(x + 62, y + ch - 88, code, load_font(34, "Bold"), INK)
        c.text(x + 28, y + ch - 46, name, load_font(22, "Semibold"), MUTED)

    c.text(W / 2, 2360, "Switch bodies anytime · Keep every original file on device", load_font(30, "Medium"), MUTED, anchor="mt")
    c.save(os.path.join(out_dir, "04-develop-looks.png"))


def make_05_pocket_roll(out_dir):
    c = Canvas()
    c.header_bar("POCKET ROLL")
    c.multiline(72, 180, ["24-Shot Roll &", "Contact Sheets."], load_font(98, "Heavy"), INK, line_gap=14)
    c.text(72, 445, "Add notes, export 9:16 sheets, or build a Pocket Day video.", load_font(35, "Medium"), MUTED)

    ui = Image.open(UI_ROLL).convert("RGB")
    uw, uh = ui.size
    frame_w = 880
    frame_h = int(frame_w * (uh / uw))
    frame_x = (W - frame_w) / 2
    frame_y = 560
    c.paste_rounded(ui, frame_x, frame_y, frame_w, min(frame_h, 1920), radius=68, border=(72, 74, 68), border_w=6)
    c.save(os.path.join(out_dir, "05-pocket-roll.png"))


def make_06_no_subscription(out_dir):
    c = Canvas()
    c.header_bar("PRIVATE BY DESIGN")

    # Center our new brushed-metal CCD lens App Icon
    icon = Image.open(ICON_PATH).convert("RGB")
    icon_sz = 360
    c.paste_rounded(icon, (W - icon_sz) / 2, 340, icon_sz, icon_sz, radius=82, border=(85, 88, 82), border_w=4)

    c.multiline(W / 2, 790, ["Try Free.", "Keep Forever."], load_font(114, "Heavy"), INK, line_gap=18, anchor="mt")
    c.text(W / 2, 1095, "3 free shots per pro camera · Yearly trial or one-time unlock.", load_font(35, "Medium"), ACCENT, anchor="mt")

    bullets = [
        ("A7 WARM 2003 — FREE FOREVER", "Unlimited full-res capture, Pocket Roll, date stamps & sharing."),
        ("3 FREE SAVES ON EVERY PRO BODY", "Try A8 Party Flash, C1, N2, N1, H1, P3 & M1 on your own photos."),
        ("FLEXIBLE UNLOCK: YEARLY OR LIFETIME", "Start with a 3-day free trial ($6.99/yr) or pay once forever."),
        ("100% ON-DEVICE & PRIVATE", "No accounts, no cloud uploads, no ads or tracking SDKs."),
    ]
    y = 1270
    for title, desc in bullets:
        c.d.rounded_rectangle([72 * S, y * S, (W - 72) * S, (y + 230) * S], radius=int(28 * S), fill=PANEL, outline=LINE, width=int(2 * S))
        c.d.ellipse([112 * S, (y + 52) * S, 134 * S, (y + 74) * S], fill=ACCENT)
        c.text(158, y + 44, title, load_font(32, "Bold"), INK)
        c.text(112, y + 118, desc, load_font(31, "Medium"), MUTED)
        y += 265

    c.save(os.path.join(out_dir, "06-no-subscription.png"))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=os.path.join(ROOT, "iphone", "en"))
    parser.add_argument("--hero", default=HERO_PHOTO)
    args = parser.parse_args()

    os.makedirs(args.out, exist_ok=True)
    # Archive old 3-strip files if present so the folder stays clean for ASC upload
    for old in ("01-warm-green-silver.png", "02-flash-cold-glow.png", "03-film-medium-silver.png"):
        p = os.path.join(args.out, old)
        if os.path.exists(p):
            os.remove(p)

    hero = Image.open(args.hero).convert("RGB")
    make_01_hero(hero, args.out)
    make_02_before_after(hero, args.out)
    make_03_camera_ui(hero, args.out)
    make_04_develop_looks(hero, args.out)
    make_05_pocket_roll(args.out)
    make_06_no_subscription(args.out)
    print(f"Generated 6 US App Store screenshots in {args.out}")


if __name__ == "__main__":
    main()
