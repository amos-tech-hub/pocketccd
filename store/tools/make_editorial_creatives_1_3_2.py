#!/usr/bin/env python3
"""
Generate editorial darkroom App Store creatives for Aurel v1.3.2:
  1. Product Page Header: 3840x1646 (centred 1646x661 art-safe area asserted)
  2. Search Results Creative: 3840x2560 (3:2) + 1920x1280 copy
All outputs: RGB, no alpha, verified dimensions.
"""
import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "store", "release-1_3_2", "creative")
os.makedirs(OUT_DIR, exist_ok=True)

ICON_PATH = os.path.join(ROOT, "Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")
BODY_G200 = os.path.join(ROOT, "Resources/Assets.xcassets/CameraBodyK3.imageset/CameraBodyK3@3x.png")
BODY_M11  = os.path.join(ROOT, "Resources/Assets.xcassets/CameraBodyL1.imageset/CameraBodyL1@3x.png")
BODY_X100 = os.path.join(ROOT, "Resources/Assets.xcassets/CameraBodyF1.imageset/CameraBodyF1@3x.png")

CAP_SUNLIT = os.path.join(ROOT, "store/captures-1_3_0/iphone/01-camera-sunlit.png")
CAP_CINEMA = os.path.join(ROOT, "store/captures-1_3_0/iphone/04-camera-cinema.png")
CAP_NIGHT  = os.path.join(ROOT, "store/captures-1_3_0/iphone/05-camera-night.png")
TEA_G200   = os.path.join(ROOT, "store/social-1_3_2/05_sunlit_tea_glass.jpg")
LEAF_G200  = os.path.join(ROOT, "store/social-1_3_2/01_G200_sunlit_leaf.jpg")


def sf(size: int, weight: str = "Bold") -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    try:
        f.set_variation_by_name(weight)
    except Exception:
        pass
    return f


def mono(size: int) -> ImageFont.FreeTypeFont:
    for p in ("/System/Library/Fonts/SFNSMono.ttf", "/System/Library/Fonts/Menlo.ttc"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return sf(size, "Medium")


def extract_viewfinder_photo(path: str) -> Image.Image:
    """Extract the clean inner photo from a 1206x2622 viewfinder capture (excluding 4:3 badge and 1x/2x/3x zoom bar)."""
    im = Image.open(path).convert("RGB")
    w, h = im.size
    return im.crop((32, 460, w - 32, 1740))


def rounded_icon(path: str, size: int) -> Image.Image:
    im = Image.open(path).convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=int(size * 0.225), fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(im, (0, 0), mask)
    return out


def make_radial_glow(w: int, h: int, cx: float, cy: float, rx: float, ry: float, color, max_alpha: float) -> Image.Image:
    yy, xx = np.mgrid[0:h, 0:w]
    d2 = ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2
    falloff = np.exp(-d2 * 1.8) * max_alpha
    arr = np.zeros((h, w, 4), dtype=np.uint8)
    arr[:, :, 0] = color[0]
    arr[:, :, 1] = color[1]
    arr[:, :, 2] = color[2]
    arr[:, :, 3] = np.clip(falloff * 255.0, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


def build_film_strip(photos: list[Image.Image], strip_w: int, frame_h: int, code_text: str, accent=(232, 146, 79)) -> Image.Image:
    """Build an authentic vertical 35mm film strip with rounded sprocket holes and rebate markings."""
    rebate = int(strip_w * 0.085)
    gap = int(frame_h * 0.065)
    inner_w = strip_w - rebate * 2
    total_h = gap + len(photos) * (frame_h + gap)
    strip = Image.new("RGBA", (strip_w, total_h), (12, 11, 10, 255))
    draw = ImageDraw.Draw(strip)

    # Subtle glossy film base border
    draw.rectangle([0, 0, strip_w - 1, total_h - 1], outline=(48, 44, 40, 160), width=2)

    # Sprocket perforations along both edges
    hole_w = int(rebate * 0.44)
    hole_h = int(hole_w * 1.45)
    pitch = int(hole_h * 1.85)
    for y in range(int(pitch * 0.4), total_h - hole_h, pitch):
        for side_x in (int((rebate - hole_w) * 0.5), strip_w - rebate + int((rebate - hole_w) * 0.5)):
            draw.rounded_rectangle(
                [side_x, y, side_x + hole_w, y + hole_h],
                radius=max(3, hole_w // 5),
                fill=(4, 4, 5, 255),
                outline=(52, 46, 40, 140),
                width=1,
            )

    # Paste photos inside frames with subtle frame border
    f_rebate = mono(max(14, int(rebate * 0.24)))
    for idx, ph in enumerate(photos):
        fy = gap + idx * (frame_h + gap)
        fitted = ImageOps.fit(ph.convert("RGB"), (inner_w, frame_h), method=Image.Resampling.LANCZOS)
        mask = Image.new("L", (inner_w, frame_h), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, inner_w - 1, frame_h - 1], radius=10, fill=255)
        strip.paste(fitted, (rebate, fy), mask)
        # Rebate frame number between frames
        label = f"{35 + idx}A   {code_text}"
        draw.text((rebate + 8, fy - int(gap * 0.68)), label, font=f_rebate, fill=(accent[0], accent[1], accent[2], 175))

    return strip


def draw_tracked_text(draw: ImageDraw.ImageDraw, cx: float, y: float, text: str, font, fill, tracking: float) -> tuple[float, float]:
    widths = [draw.textlength(ch, font=font) for ch in text]
    total_w = sum(widths) + tracking * max(0, len(text) - 1)
    x = cx - total_w / 2.0
    for ch, w in zip(text, widths):
        draw.text((x, y), ch, font=font, fill=fill)
        x += w + tracking
    bbox = draw.textbbox((0, 0), text, font=font)
    return total_w, bbox[3] - bbox[1]


def build_header():
    W, H = 3840, 1646
    SAFE = (1097, 492, 2743, 1154)
    CX = W // 2

    # Base deep obsidian gradient
    yy, xx = np.mgrid[0:H, 0:W]
    t = np.clip((yy / H) * 0.6 + np.abs((xx - CX) / (W / 2)) * 0.4, 0, 1)
    bg = np.zeros((H, W, 4), dtype=np.uint8)
    bg[:, :, 0] = (14 - 8 * t).astype(np.uint8)
    bg[:, :, 1] = (12 - 7 * t).astype(np.uint8)
    bg[:, :, 2] = (11 - 6 * t).astype(np.uint8)
    bg[:, :, 3] = 255
    canvas = Image.fromarray(bg, "RGBA")

    # Warm darkroom amber aura behind center + subtle halation bleed on left/right transitions
    canvas.alpha_composite(make_radial_glow(W, H, CX, H * 0.48, 920, 560, (218, 108, 42), 0.22))
    canvas.alpha_composite(make_radial_glow(W, H, 1020, H * 0.52, 420, 680, (235, 130, 48), 0.16))
    canvas.alpha_composite(make_radial_glow(W, H, 2820, H * 0.50, 420, 680, (212, 86, 46), 0.14))

    # Load photos
    p_sunlit = extract_viewfinder_photo(CAP_SUNLIT)
    p_tea = Image.open(TEA_G200).convert("RGB")
    p_night = extract_viewfinder_photo(CAP_NIGHT)
    p_cinema = extract_viewfinder_photo(CAP_CINEMA)

    # Left wing: tilted sunlit 35mm film strip (outside safe area, smoothly faded toward center)
    left_strip = build_film_strip([p_sunlit, p_tea], strip_w=1080, frame_h=920, code_text="AUREL G200 · 35MM", accent=(240, 168, 86))
    left_rot = left_strip.rotate(-5.5, resample=Image.Resampling.BICUBIC, expand=True)
    left_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    left_layer.alpha_composite(left_rot, (-95, -135))
    # Horizontal fade mask so left strip melts into obsidian before SAFE[0] (1097)
    lx = np.linspace(0, W - 1, W)
    lfade = np.clip((1085 - lx) / 420.0, 0.0, 1.0) ** 1.45
    larr = np.array(left_layer)
    larr[:, :, 3] = (larr[:, :, 3].astype(np.float32) * lfade[None, :]).astype(np.uint8)
    canvas.alpha_composite(Image.fromarray(larr, "RGBA"))

    # Right wing: tilted nocturnal cinema 35mm film strip (outside safe area, smoothly faded from center)
    right_strip = build_film_strip([p_night, p_cinema], strip_w=1080, frame_h=920, code_text="AUREL 5219 · 24P", accent=(232, 120, 72))
    right_rot = right_strip.rotate(5.5, resample=Image.Resampling.BICUBIC, expand=True)
    right_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    right_layer.alpha_composite(right_rot, (W - right_rot.width + 95, -145))
    rfade = np.clip((lx - 2755) / 420.0, 0.0, 1.0) ** 1.45
    rarr = np.array(right_layer)
    rarr[:, :, 3] = (rarr[:, :, 3].astype(np.float32) * rfade[None, :]).astype(np.uint8)
    canvas.alpha_composite(Image.fromarray(rarr, "RGBA"))

    # Subtle rangefinder optical viewfinder corner brackets INSIDE safe area
    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)
    bx0, by0, bx1, by1 = SAFE[0] + 46, SAFE[1] + 24, SAFE[2] - 46, SAFE[3] - 24
    blen = 42
    bcol = (242, 232, 218, 95)
    bw = 3
    # 4 corner brackets
    od.line([(bx0, by0 + blen), (bx0, by0), (bx0 + blen, by0)], fill=bcol, width=bw)
    od.line([(bx1 - blen, by0), (bx1, by0), (bx1, by0 + blen)], fill=bcol, width=bw)
    od.line([(bx0, by1 - blen), (bx0, by1), (bx0 + blen, by1)], fill=bcol, width=bw)
    od.line([(bx1 - blen, by1), (bx1, by1), (bx1, by1 - blen)], fill=bcol, width=bw)
    # Tiny optical rangefinder ticks
    od.text((bx0 + 18, by0 + 10), "35MM · P3", font=mono(22), fill=(232, 146, 79, 150))
    rt_txt = "24FPS · LIVE"
    rt_w = od.textlength(rt_txt, font=mono(22))
    od.text((bx1 - 18 - rt_w, by0 + 10), rt_txt, font=mono(22), fill=(210, 200, 188, 130))
    canvas.alpha_composite(overlay)

    # Center typography & icon strictly inside SAFE (1097..2743, 492..1154)
    icon_sz = 172
    icon = rounded_icon(ICON_PATH, icon_sz)
    icon_y = 548
    # Soft drop shadow under icon
    sh = Image.new("RGBA", (icon_sz + 80, icon_sz + 80), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([40, 48, 40 + icon_sz, 48 + icon_sz], radius=int(icon_sz * 0.225), fill=(0, 0, 0, 150))
    sh = sh.filter(ImageFilter.GaussianBlur(22))
    canvas.alpha_composite(sh, (CX - icon_sz // 2 - 40, icon_y - 40))
    canvas.alpha_composite(icon, (CX - icon_sz // 2, icon_y))

    draw = ImageDraw.Draw(canvas)
    f_word = sf(34, "Semibold")
    wm_y = icon_y + icon_sz + 24
    draw_tracked_text(draw, CX, wm_y, "AUREL", f_word, (226, 214, 198, 225), tracking=14)

    f_head = sf(132, "Heavy")
    headline = "No more AI look."
    hw = draw.textlength(headline, font=f_head)
    hy = wm_y + 52
    draw.text((CX - hw / 2, hy), headline, font=f_head, fill=(250, 247, 242, 255))

    # Amber shutter rule
    ry = hy + 162
    draw.rounded_rectangle([CX - 48, ry, CX + 48, ry + 7], radius=3, fill=(232, 118, 52, 255))

    # Concise subtitle
    f_sub = sf(38, "Medium")
    sub = "22 iconic 35mm film & cinema cameras · Straight from iPhone"
    sw = draw.textlength(sub, font=f_sub)
    sy = ry + 30
    draw.text((CX - sw / 2, sy), sub, font=f_sub, fill=(196, 188, 178, 230))
    sub_b = draw.textbbox((CX - sw / 2, sy), sub, font=f_sub)

    # Strict safe-area assertions
    assert CX - hw / 2 >= SAFE[0] + 10, "Headline left exceeds safe area"
    assert CX + hw / 2 <= SAFE[2] - 10, "Headline right exceeds safe area"
    assert CX - sw / 2 >= SAFE[0] + 10, "Subtitle left exceeds safe area"
    assert CX + sw / 2 <= SAFE[2] - 10, "Subtitle right exceeds safe area"
    assert icon_y >= SAFE[1] + 10, "Icon top exceeds safe area"
    assert sub_b[3] <= SAFE[3] - 10, f"Subtitle bottom {sub_b[3]} exceeds safe area {SAFE[3]}"

    out = canvas.convert("RGB")
    out.save(os.path.join(OUT_DIR, "header-3840x1646.png"), optimize=True)
    out.save(os.path.join(OUT_DIR, "header-3840x1646.jpg"), quality=93, optimize=True, subsampling=0)
    # Save cropped safe-area preview for visual verification
    out.crop(SAFE).save("/tmp/header-safe-132.png")
    print(f"Header saved: {out.size} {out.mode} (safe block y={icon_y}..{sub_b[3]} inside {SAFE[1]}..{SAFE[3]})")


def build_search():
    W, H = 3840, 2560
    # Deep warm obsidian darkroom background
    yy, xx = np.mgrid[0:H, 0:W]
    t = np.clip((xx / W) * 0.5 + (yy / H) * 0.5, 0, 1)
    bg = np.zeros((H, W, 4), dtype=np.uint8)
    bg[:, :, 0] = (15 - 7 * t).astype(np.uint8)
    bg[:, :, 1] = (13 - 6 * t).astype(np.uint8)
    bg[:, :, 2] = (12 - 5 * t).astype(np.uint8)
    bg[:, :, 3] = 255
    canvas = Image.fromarray(bg, "RGBA")

    # Warm darkroom amber radial light behind right showcase + subtle warm light leak on left collage
    canvas.alpha_composite(make_radial_glow(W, H, W * 0.75, H * 0.44, 1100, 950, (224, 112, 46), 0.20))
    canvas.alpha_composite(make_radial_glow(W, H, W * 0.48, H * 0.52, 520, 950, (240, 138, 52), 0.11))

    # Left half: Editorial 35mm darkroom collage with subtle film rebate & real shots
    p_sunlit = extract_viewfinder_photo(CAP_SUNLIT)
    p_tea    = Image.open(TEA_G200).convert("RGB")
    p_night  = extract_viewfinder_photo(CAP_NIGHT)

    def place_card(photo: Image.Image, x: int, y: int, cw: int, ch: int, tag: str, dot_col):
        fitted = ImageOps.fit(photo, (cw, ch), method=Image.Resampling.LANCZOS)
        # Drop shadow
        sh = Image.new("RGBA", (cw + 80, ch + 80), (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle([40, 48, 40 + cw, 48 + ch], radius=44, fill=(0, 0, 0, 155))
        sh = sh.filter(ImageFilter.GaussianBlur(26))
        canvas.alpha_composite(sh, (x - 40, y - 40))

        card = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        mask = Image.new("L", (cw, ch), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, cw - 1, ch - 1], radius=42, fill=255)
        card.paste(fitted, (0, 0), mask)
        # Hairline warm glass border
        ImageDraw.Draw(card).rounded_rectangle([1, 1, cw - 2, ch - 2], radius=42, outline=(255, 245, 232, 48), width=3)
        canvas.alpha_composite(card, (x, y))

        # Translucent dark pill tag
        f_tag = mono(32)
        tw = int(ImageDraw.Draw(canvas).textlength(tag, font=f_tag))
        pw, ph = tw + 82, 64
        pill = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        pd = ImageDraw.Draw(pill)
        pd.rounded_rectangle([0, 0, pw - 1, ph - 1], radius=32, fill=(14, 14, 16, 205), outline=(255, 248, 238, 55), width=2)
        pd.ellipse([24, ph // 2 - 9, 42, ph // 2 + 9], fill=(dot_col[0], dot_col[1], dot_col[2], 255))
        canvas.alpha_composite(pill, (x + 30, y + ch - ph - 30))
        ImageDraw.Draw(canvas).text((x + 84, y + ch - ph - 16), tag, font=f_tag, fill=(246, 242, 236, 245))

    pad = 110
    gap = 44
    # Tall hero portrait on far left (1040 x 2340)
    place_card(p_sunlit, pad, pad, 1020, H - pad * 2, "G200 · 35MM", (242, 180, 76))
    # Middle column: top = sunlit tea glass (real noon shot!), bottom = candlelit bistro night
    mid_x = pad + 1020 + gap
    mid_w = 820
    top_h = 1148
    bot_h = H - pad * 2 - top_h - gap
    place_card(p_tea,   mid_x, pad, mid_w, top_h, "G200 · SUNLIT", (242, 180, 76))
    place_card(p_night, mid_x, pad + top_h + gap, mid_w, bot_h, "5219 · NIGHT", (232, 118, 68))

    # Right half: Collector's darkroom showcase
    rx = 2920
    # Subtle rangefinder brackets framing right column
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    bx0, by0, bx1, by1 = 2110, 140, W - 120, H - 140
    blen = 56
    bcol = (242, 232, 218, 65)
    od.line([(bx0, by0 + blen), (bx0, by0), (bx0 + blen, by0)], fill=bcol, width=3)
    od.line([(bx1 - blen, by0), (bx1, by0), (bx1, by0 + blen)], fill=bcol, width=3)
    od.line([(bx0, by1 - blen), (bx0, by1), (bx0 + blen, by1)], fill=bcol, width=3)
    od.line([(bx1 - blen, by1), (bx1, by1), (bx1, by1 - blen)], fill=bcol, width=3)
    canvas.alpha_composite(ov)

    # C2 Icon
    icon_sz = 300
    icon = rounded_icon(ICON_PATH, icon_sz)
    iy = 310
    sh = Image.new("RGBA", (icon_sz + 100, icon_sz + 100), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([50, 62, 50 + icon_sz, 62 + icon_sz], radius=int(icon_sz * 0.225), fill=(0, 0, 0, 160))
    sh = sh.filter(ImageFilter.GaussianBlur(30))
    canvas.alpha_composite(sh, (rx - icon_sz // 2 - 50, iy - 50))
    canvas.alpha_composite(icon, (rx - icon_sz // 2, iy))

    draw = ImageDraw.Draw(canvas)
    draw_tracked_text(draw, rx, iy + icon_sz + 46, "AUREL", sf(52, "Semibold"), (224, 212, 196, 225), tracking=22)

    # Two-line bold editorial headline with warm amber accent on line 2
    f_h = sf(210, "Heavy")
    l1 = "No more"
    l2 = "AI look."
    w1 = draw.textlength(l1, font=f_h)
    w2 = draw.textlength(l2, font=f_h)
    y1 = 760
    draw.text((rx - w1 / 2, y1), l1, font=f_h, fill=(252, 249, 244, 255))
    draw.text((rx - w2 / 2, y1 + 218), l2, font=f_h, fill=(238, 142, 72, 255))

    # Amber rule
    ry = y1 + 485
    draw.rounded_rectangle([rx - 74, ry, rx + 74, ry + 10], radius=5, fill=(232, 118, 52, 255))

    # Subtitles
    f_s1 = sf(56, "Medium")
    f_s2 = sf(44, "Regular")
    s1 = "22 iconic 35mm film & cinema cameras"
    s2 = "Display P3 · Live Photos · 24fps"
    draw.text((rx - draw.textlength(s1, font=f_s1) / 2, ry + 52), s1, font=f_s1, fill=(224, 218, 210, 245))
    draw.text((rx - draw.textlength(s2, font=f_s2) / 2, ry + 132), s2, font=f_s2, fill=(166, 158, 148, 225))

    # Floating tactile camera shelf (G200, M11, X100)
    shelf_y = 1710
    shelf_ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shelf_ov)
    sd.rounded_rectangle([2210, shelf_y - 36, W - 220, shelf_y + 390], radius=36, fill=(255, 248, 238, 12), outline=(255, 245, 232, 34), width=2)
    canvas.alpha_composite(shelf_ov)

    bodies = [
        (BODY_G200, "G200"),
        (BODY_M11,  "M11"),
        (BODY_X100, "X100"),
    ]
    spacing = 440
    start_x = rx - spacing
    f_code = mono(38)
    for i, (bpath, code) in enumerate(bodies):
        cx = start_x + i * spacing
        bim = Image.open(bpath).convert("RGBA")
        # Fit inside 340 x 240 preserving aspect
        bim.thumbnail((340, 240), Image.Resampling.LANCZOS)
        bx = cx - bim.width // 2
        by = shelf_y + (240 - bim.height) // 2 + 12
        # Soft contact shadow
        csh = Image.new("RGBA", (bim.width + 40, 44), (0, 0, 0, 0))
        ImageDraw.Draw(csh).ellipse([20, 8, bim.width + 20, 36], fill=(0, 0, 0, 145))
        csh = csh.filter(ImageFilter.GaussianBlur(12))
        canvas.alpha_composite(csh, (bx - 20, by + bim.height - 16))
        canvas.alpha_composite(bim, (bx, by))
        cw_txt = draw.textlength(code, font=f_code)
        draw.text((cx - cw_txt / 2, shelf_y + 292), code, font=f_code, fill=(208, 200, 190, 230))

    # Footer trust line
    f_foot = mono(38)
    foot = "5 FREE FOREVER · 100% PRIVATE"
    draw.text((rx - draw.textlength(foot, font=f_foot) / 2, 2220), foot, font=f_foot, fill=(168, 160, 150, 215))

    out_full = canvas.convert("RGB")
    out_full.save(os.path.join(OUT_DIR, "search-3840x2560.png"), optimize=True)
    out_full.save(os.path.join(OUT_DIR, "search-3840x2560.jpg"), quality=93, optimize=True, subsampling=0)

    out_half = out_full.resize((1920, 1280), Image.Resampling.LANCZOS)
    out_half.save(os.path.join(OUT_DIR, "search-1920x1280.png"), optimize=True)
    out_half.save(os.path.join(OUT_DIR, "search-1920x1280.jpg"), quality=93, optimize=True, subsampling=0)
    print(f"Search saved: {out_full.size} + {out_half.size} {out_full.mode}")


if __name__ == "__main__":
    build_header()
    build_search()
