#!/usr/bin/env python3
from __future__ import annotations
"""
Generate 100% REAL-PHOTO, ZERO-AI, ZERO-MARKETING-TEXT App Store assets for Aurel v1.3.2:
  - Product Page Header: 3840x1646 (full-bleed 35mm real-photo film gallery, no black void, no English slogan)
  - Search Results Creative: 3840x2560 & 1920x1280 (full-bleed 3-frame real-photo showcase)
  - 6x iPhone 6.3" Screenshots: 1206x2622 (pure full-bleed real film photographs + subtle hardware badge, no text banners)
All outputs: RGB, no alpha, exact pixel dimensions.
"""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_ROOT = os.path.join(ROOT, "store", "release-1_3_2")
OUT_CREATIVE = os.path.join(OUT_ROOT, "creative")
OUT_IPHONE = os.path.join(OUT_ROOT, "iphone", "real")
os.makedirs(OUT_CREATIVE, exist_ok=True)
os.makedirs(OUT_IPHONE, exist_ok=True)

SCRATCH = "/Users/adam/.gemini/antigravity/brain/433e0c88-331c-4f17-b34b-0272b8463bb8"
# 100% REAL photographs — ZERO AI images!
P_TEA_G200  = os.path.join(SCRATCH, "scratch/noon_1200/F01BAF11-D047-4EBB-82C6-A5E8811524FA.jpg")
P_TEA_T3    = os.path.join(SCRATCH, "scratch/noon_1200/B96B3244-1905-4A41-AB81-56D3826A2E9D.jpg")
P_TEA_GR3   = os.path.join(SCRATCH, "scratch/noon_1200/F67282CF-1ADD-49B7-954D-FFA34FC91CDB.jpg")
P_LEAF_G200 = os.path.join(SCRATCH, "scratch/latest_1436/DCEF6D26-CC8B-4874-B7C8-3A899F24CE86.jpg")
P_SUN_G200  = os.path.join(SCRATCH, "scratch/latest_1436/2DD87D9F-0FA7-4D65-A969-C416234696AA.jpg")
P_LAMP      = os.path.join(SCRATCH, ".user_uploaded/media_1797349550574_d5c53f9a.jpg")
P_CAFE      = os.path.join(ROOT, "store/samples-us/cafe-chairs-cc0.jpg")
P_SURFERS   = os.path.join(ROOT, "store/samples-us/coastal-surfers-cc0.jpg")
P_PIER      = os.path.join(ROOT, "store/samples-us/golden-pier-cc0.jpg")
P_TOKYO     = os.path.join(ROOT, "store/samples-us/tokyo-alley-cc0.jpg")
P_CABINET   = os.path.join(ROOT, "store/captures-1_3_2/iphone/02-cameras.png")

BODY_G200 = os.path.join(ROOT, "Resources/Assets.xcassets/CameraBodyK3.imageset/CameraBodyK3@3x.png")
BODY_T3   = os.path.join(ROOT, "Resources/Assets.xcassets/CameraBodyN1.imageset/CameraBodyN1@3x.png")
BODY_GR3  = os.path.join(ROOT, "Resources/Assets.xcassets/CameraBodyR1.imageset/CameraBodyR1@3x.png")
BODY_5219 = os.path.join(ROOT, "Resources/Assets.xcassets/CameraBodyC2.imageset/CameraBodyC2@3x.png")


def mono(size: int) -> ImageFont.FreeTypeFont:
    for p in ("/System/Library/Fonts/SFNSMono.ttf", "/System/Library/Fonts/Menlo.ttc"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)


def open_rgb(path: str) -> Image.Image:
    return ImageOps.exif_transpose(Image.open(path)).convert("RGB")


def fit_cover(im: Image.Image, w: int, h: int, centering=(0.5, 0.5)) -> Image.Image:
    return ImageOps.fit(im, (w, h), method=Image.Resampling.LANCZOS, centering=centering)


def draw_camera_pill(canvas: Image.Image, x: int, y: int, code: str, dot_col=(242, 180, 76), body_path: str | None = None, font_size: int = 34):
    """Draw a minimal, ultra-clean frosted dark badge with optional mini camera icon and body code (e.g. G200)."""
    f = mono(font_size)
    tmp_draw = ImageDraw.Draw(canvas)
    tw = int(tmp_draw.textlength(code, font=f))
    tb = tmp_draw.textbbox((0, 0), code, font=f)
    th = tb[3] - tb[1]

    icon_im = None
    icon_w = 0
    if body_path and os.path.exists(body_path):
        icon_im = Image.open(body_path).convert("RGBA")
        target_h = int(font_size * 1.45)
        scale = target_h / max(1, icon_im.height)
        icon_im = icon_im.resize((int(icon_im.width * scale), target_h), Image.Resampling.LANCZOS)
        icon_w = icon_im.width + 16

    pad_x = 26
    pad_y = 18
    pw = pad_x * 2 + icon_w + (0 if icon_im else 26) + tw
    ph = max(th + pad_y * 2, (icon_im.height if icon_im else 0) + 18)

    pill = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    pd = ImageDraw.Draw(pill)
    pd.rounded_rectangle([0, 0, pw - 1, ph - 1], radius=ph // 2, fill=(14, 14, 16, 195), outline=(255, 250, 244, 65), width=2)
    cur_x = pad_x
    if icon_im:
        pill.alpha_composite(icon_im, (cur_x, (ph - icon_im.height) // 2))
        cur_x += icon_w
    else:
        r = 7
        pd.ellipse([cur_x, ph // 2 - r, cur_x + r * 2, ph // 2 + r], fill=(dot_col[0], dot_col[1], dot_col[2], 255))
        cur_x += 26
    pd.text((cur_x, (ph - th) // 2 - tb[1]), code, font=f, fill=(248, 245, 240, 245))

    canvas.alpha_composite(pill, (x, y))


def add_sprocket_bar(canvas: Image.Image, y0: int, bar_h: int):
    """Add an ultra-subtle top/bottom 35mm film rebate bar with dark sprocket holes."""
    w = canvas.width
    ov = Image.new("RGBA", (w, bar_h), (10, 10, 11, 255))
    od = ImageDraw.Draw(ov)
    hole_w = int(bar_h * 0.72)
    hole_h = int(bar_h * 0.52)
    pitch = int(hole_w * 2.15)
    hy = (bar_h - hole_h) // 2
    for x in range(pitch // 2, w - hole_w, pitch):
        od.rounded_rectangle([x, hy, x + hole_w, hy + hole_h], radius=6, fill=(26, 25, 24, 255))
    canvas.alpha_composite(ov, (0, y0))


def build_header():
    """3840x1646 full-bleed 35mm real-photo film strip gallery — ZERO black void, ZERO AI, ZERO text clutter."""
    W, H = 3840, 1646
    canvas = Image.new("RGBA", (W, H), (10, 10, 11, 255))
    bar_h = 68
    gap = 18
    inner_h = H - bar_h * 2

    # 4 balanced full-bleed real film frames across 3840px:
    # Left: Tokyo alley | Center-left (safe area!): Sunlit tea glass | Center-right (safe area!): Sunset surfers | Right: Cafe chairs
    # Center two frames sit right across the 1646x661 safe area so every Apple crop looks like a pure photography gallery!
    widths = [840, 1060, 1060, W - 840 - 1060 - 1060 - gap * 3]
    photos = [
        (P_TOKYO,   (0.5, 0.5)),
        (P_TEA_G200,(0.48, 0.55)),
        (P_SURFERS, (0.5, 0.52)),
        (P_CAFE,    (0.5, 0.5)),
    ]
    x = 0
    for (pp, ctr), fw in zip(photos, widths):
        im = fit_cover(open_rgb(pp), fw, inner_h, centering=ctr).convert("RGBA")
        canvas.alpha_composite(im, (x, bar_h))
        x += fw + gap

    add_sprocket_bar(canvas, 0, bar_h)
    add_sprocket_bar(canvas, H - bar_h, bar_h)

    out = canvas.convert("RGB")
    out.save(os.path.join(OUT_CREATIVE, "header-3840x1646.png"), optimize=True)
    out.save(os.path.join(OUT_CREATIVE, "header-3840x1646.jpg"), quality=93, optimize=True, subsampling=0)
    print("Header saved:", out.size, out.mode)


def build_search():
    """3840x2560 (and 1920x1280) full-bleed 3-photo real film collage — ZERO black block, ZERO AI, ZERO English text."""
    W, H = 3840, 2560
    canvas = Image.new("RGBA", (W, H), (12, 12, 13, 255))
    pad = 24
    gap = 20

    # Left large hero (54% width): Sunlit hammered tea glass (G200)
    left_w = int((W - pad * 2 - gap) * 0.54)
    right_w = W - pad * 2 - gap - left_w
    left_h = H - pad * 2

    def paste_rounded(im_rgb, x, y, w, h, radius=28):
        fitted = fit_cover(im_rgb, w, h)
        mask = Image.new("L", (w, h), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=255)
        layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        layer.paste(fitted, (0, 0), mask)
        canvas.alpha_composite(layer, (x, y))

    # Left hero: G200 tea glass
    paste_rounded(open_rgb(P_TEA_G200), pad, pad, left_w, left_h, radius=32)
    draw_camera_pill(canvas, pad + 38, H - pad - 122, "G200", dot_col=(242, 180, 76), body_path=BODY_G200, font_size=42)

    # Right top: Sunset surfers (T3)
    top_h = (left_h - gap) // 2
    bot_h = left_h - gap - top_h
    rx = pad + left_w + gap
    paste_rounded(open_rgb(P_SURFERS), rx, pad, right_w, top_h, radius=32)
    draw_camera_pill(canvas, rx + 34, pad + top_h - 116, "T3", dot_col=(138, 198, 224), body_path=BODY_T3, font_size=40)

    # Right bottom: Warm indoor lamp / café chairs
    paste_rounded(open_rgb(P_CAFE), rx, pad + top_h + gap, right_w, bot_h, radius=32)
    draw_camera_pill(canvas, rx + 34, H - pad - 116, "5219", dot_col=(232, 118, 68), body_path=BODY_5219, font_size=40)

    out_full = canvas.convert("RGB")
    out_full.save(os.path.join(OUT_CREATIVE, "search-3840x2560.png"), optimize=True)
    out_full.save(os.path.join(OUT_CREATIVE, "search-3840x2560.jpg"), quality=93, optimize=True, subsampling=0)

    out_half = out_full.resize((1920, 1280), Image.Resampling.LANCZOS)
    out_half.save(os.path.join(OUT_CREATIVE, "search-1920x1280.png"), optimize=True)
    out_half.save(os.path.join(OUT_CREATIVE, "search-1920x1280.jpg"), quality=93, optimize=True, subsampling=0)
    print("Search saved:", out_full.size, "+", out_half.size, out_full.mode)


def build_iphone_screenshots():
    """6 pure full-bleed 1206x2622 real-photo screenshots — ZERO AI, ZERO marketing text blocks."""
    W, H = 1206, 2622

    def save_shot(canvas_rgba: Image.Image, filename: str):
        out = canvas_rgba.convert("RGB")
        assert out.size == (W, H)
        out.save(os.path.join(OUT_IPHONE, filename), optimize=True)
        print("  ✓", filename, out.size, out.mode)

    # 01: Full-bleed G200 sunlit hammered tea glass + minimal floating camera badge
    s1 = fit_cover(open_rgb(P_TEA_G200), W, H, centering=(0.48, 0.55)).convert("RGBA")
    draw_camera_pill(s1, 48, H - 156, "G200", dot_col=(242, 180, 76), body_path=BODY_G200, font_size=36)
    save_shot(s1, "01-g200-sunlit.png")

    # 02: Pure full-bleed 3-film real comparison (G200 / T3 / GR3 on the exact same tea glass — zero header text!)
    s2 = Image.new("RGBA", (W, H), (12, 12, 13, 255))
    pad, gap = 22, 16
    top_h = 1320
    bot_h = H - pad * 2 - gap - top_h
    bw = (W - pad * 2 - gap) // 2

    def paste_r(dst, im, x, y, w, h, r=28, ctr=(0.5, 0.55)):
        f = fit_cover(im, w, h, centering=ctr)
        m = Image.new("L", (w, h), 0)
        ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], radius=r, fill=255)
        tmp = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        tmp.paste(f, (0, 0), m)
        dst.alpha_composite(tmp, (x, y))

    paste_r(s2, open_rgb(P_TEA_G200), pad, pad, W - pad * 2, top_h, r=30, ctr=(0.5, 0.55))
    draw_camera_pill(s2, pad + 26, pad + top_h - 104, "G200", dot_col=(242, 180, 76), body_path=BODY_G200, font_size=32)

    paste_r(s2, open_rgb(P_TEA_T3), pad, pad + top_h + gap, bw, bot_h, r=30, ctr=(0.5, 0.56))
    draw_camera_pill(s2, pad + 22, H - pad - 102, "T3", dot_col=(138, 198, 224), body_path=BODY_T3, font_size=30)

    paste_r(s2, open_rgb(P_TEA_GR3), pad + bw + gap, pad + top_h + gap, bw, bot_h, r=30, ctr=(0.5, 0.56))
    draw_camera_pill(s2, pad + bw + gap + 22, H - pad - 102, "GR3", dot_col=(218, 218, 222), body_path=BODY_GR3, font_size=30)
    save_shot(s2, "02-three-films.png")

    # 03: Full-bleed G200 sunlit rubber plant & wall shadows
    s3 = fit_cover(open_rgb(P_LEAF_G200), W, H, centering=(0.5, 0.5)).convert("RGBA")
    draw_camera_pill(s3, 48, H - 156, "G200", dot_col=(242, 180, 76), body_path=BODY_G200, font_size=36)
    save_shot(s3, "03-sunlit-shadows.png")

    # 04: Full-bleed golden hour coastal diptych (sunset surfers + golden pier)
    s4 = Image.new("RGBA", (W, H), (12, 12, 13, 255))
    half_h = (H - pad * 2 - gap) // 2
    paste_r(s4, open_rgb(P_SURFERS), pad, pad, W - pad * 2, half_h, r=30, ctr=(0.5, 0.5))
    draw_camera_pill(s4, pad + 26, pad + half_h - 104, "T3", dot_col=(138, 198, 224), body_path=BODY_T3, font_size=32)
    paste_r(s4, open_rgb(P_PIER), pad, pad + half_h + gap, W - pad * 2, H - pad * 2 - gap - half_h, r=30, ctr=(0.55, 0.55))
    draw_camera_pill(s4, pad + 26, H - pad - 104, "G200", dot_col=(242, 180, 76), body_path=BODY_G200, font_size=32)
    save_shot(s4, "04-golden-hour.png")

    # 05: Full-bleed night & street diptych (Tokyo alley + warm indoor lamp)
    s5 = Image.new("RGBA", (W, H), (12, 12, 13, 255))
    paste_r(s5, open_rgb(P_TOKYO), pad, pad, W - pad * 2, half_h, r=30, ctr=(0.5, 0.5))
    draw_camera_pill(s5, pad + 26, pad + half_h - 104, "GR3", dot_col=(218, 218, 222), body_path=BODY_GR3, font_size=32)
    paste_r(s5, open_rgb(P_LAMP), pad, pad + half_h + gap, W - pad * 2, H - pad * 2 - gap - half_h, r=30, ctr=(0.5, 0.45))
    draw_camera_pill(s5, pad + 26, H - pad - 104, "5219", dot_col=(232, 118, 68), body_path=BODY_5219, font_size=32)
    save_shot(s5, "05-night-cinema.png")

    # 06: Pure full-bleed real 22-camera selector screen (no beige frame, no text banner!)
    s6 = fit_cover(open_rgb(P_CABINET), W, H, centering=(0.5, 0.5)).convert("RGBA")
    save_shot(s6, "06-22-cameras.png")


if __name__ == "__main__":
    build_header()
    build_search()
    build_iphone_screenshots()
