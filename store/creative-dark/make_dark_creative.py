#!/usr/bin/env python3
"""Dark "2000s digicam flash" App Store creative for Pocket CCD 1.1.0.

Produces exactly two canvases:
  - header 3840x1646  (app-store-header-creative layout, 1646x661 safe area)
  - search 1920x1280  (3:2 search-results creative: icon + name + one line + 3 devices)

Rendered at 2x and downsampled with LANCZOS. No alpha in the exports.

Usage:
    python3 make_dark_creative.py --print-copy
    python3 make_dark_creative.py
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont, ImageOps

HERE = Path(__file__).resolve().parent          # store/creative-dark
STORE = HERE.parent                             # store
ROOT = STORE.parent                             # repo root
S = 2                                           # render scale

INK = (247, 239, 225)
SUB = (228, 208, 182)
AMBER = (244, 176, 70)
PILL_INK = (43, 23, 8)

SF = "/System/Library/Fonts/SFNS.ttf"
SF_MONO = "/System/Library/Fonts/SFNSMono.ttf"


def px(v: float) -> int:
    return int(round(v * S))


def sf(size: float, weight: str = "Heavy") -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(SF, px(size))
    f.set_variation_by_name(weight)
    return f


def mono(size: float, weight: str = "Bold") -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(SF_MONO, px(size))
    try:
        f.set_variation_by_name(weight)
    except Exception:
        f = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", px(size), index=1)
    return f


# ---------------------------------------------------------------- text helpers

def tracked_width(text: str, font: ImageFont.FreeTypeFont, tracking: float) -> float:
    if not text:
        return 0.0
    return sum(font.getlength(ch) for ch in text) + tracking * (len(text) - 1)


def draw_tracked(draw, xy, text, font, fill, tracking=0.0):
    x, y = xy
    for ch in text:
        draw.text((x, y), ch, font=font, fill=fill, anchor="ls")
        x += font.getlength(ch) + tracking
    return x


def draw_tracked_centered(draw, cx, baseline_y, text, font, fill, tracking=0.0):
    w = tracked_width(text, font, tracking)
    draw_tracked(draw, (cx - w / 2, baseline_y), text, font, fill, tracking)
    return w


# --------------------------------------------------------------- image helpers

def cover(img: Image.Image, size, centering=(0.5, 0.5)) -> Image.Image:
    return ImageOps.fit(img, size, method=Image.LANCZOS, centering=centering)


def grade(img: Image.Image, brightness=1.0, warm=(1.0, 1.0, 1.0), contrast=1.0, color=1.0, gamma=1.0):
    if brightness != 1.0 or warm != (1.0, 1.0, 1.0):
        arr = np.asarray(img).astype(np.float32)
        arr *= brightness
        arr[..., 0] *= warm[0]
        arr[..., 1] *= warm[1]
        arr[..., 2] *= warm[2]
        img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
    if gamma != 1.0:
        arr = np.asarray(img).astype(np.float32) / 255.0
        img = Image.fromarray(np.clip((arr ** gamma) * 255.0, 0, 255).astype(np.uint8))
    if contrast != 1.0:
        img = ImageEnhance.Contrast(img).enhance(contrast)
    if color != 1.0:
        img = ImageEnhance.Color(img).enhance(color)
    return img


def add_grain(img: Image.Image, sigma=5.0, seed=7) -> Image.Image:
    rng = np.random.default_rng(seed)
    arr = np.asarray(img).astype(np.int16)
    noise = rng.normal(0.0, sigma, arr.shape[:2])[:, :, None]
    return Image.fromarray(np.clip(arr + noise, 0, 255).astype(np.uint8))


def radial_mask(size, center=(0.5, 0.5), inner=0.15, outer=1.0, power=1.5):
    w, h = size
    yy, xx = np.ogrid[:h, :w]
    cx, cy = center[0] * w, center[1] * h
    d = np.sqrt(((xx - cx) / w) ** 2 + ((yy - cy) / h) ** 2) / 0.7071
    m = np.clip((d - inner) / max(outer - inner, 1e-6), 0, 1) ** power
    return m


def background(photo: Image.Image, size, centering, blur, brightness, warm,
               left_scrim=0.0, vignette=0.55, seed=3, contrast=1.03, color=1.02, gamma=1.0) -> Image.Image:
    img = cover(photo, size, centering=centering)
    img = img.filter(ImageFilter.GaussianBlur(blur))
    img = grade(img, brightness=brightness, warm=warm, contrast=contrast, color=color, gamma=gamma)
    img = add_grain(img, sigma=2.2, seed=seed)

    base = img.convert("RGBA")
    w, h = base.size

    # darken toward the bottom, like a night bar photo
    bottom = np.linspace(0.0, vignette * 0.55, h)[:, None].repeat(w, axis=1)
    dark = np.zeros((h, w, 4), dtype=np.uint8)
    dark[..., 3] = (np.clip(bottom, 0, 1) * 255).astype(np.uint8)
    base = Image.alpha_composite(base, Image.fromarray(dark, "RGBA"))

    # radial vignette
    v = radial_mask((w, h), center=(0.5, 0.46), inner=0.28, outer=1.05, power=1.7)
    vig = np.zeros((h, w, 4), dtype=np.uint8)
    vig[..., 3] = (v * vignette * 255).astype(np.uint8)
    base = Image.alpha_composite(base, Image.fromarray(vig, "RGBA"))

    # keep the headline side calm
    if left_scrim > 0:
        ramp = np.clip((np.linspace(1.0, 0.0, w) - 0.18) / 0.62, 0, 1) ** 1.25
        scrim = np.zeros((h, w, 4), dtype=np.uint8)
        scrim[..., 3] = (ramp[None, :] * left_scrim * 255).astype(np.uint8)
        base = Image.alpha_composite(base, Image.fromarray(scrim, "RGBA"))

    return base


def glow(base: Image.Image, center, radius, color=(244, 166, 74), alpha=40):
    w, h = base.size
    yy, xx = np.ogrid[:h, :w]
    cx, cy = center
    d = np.sqrt(((xx - cx) / radius) ** 2 + ((yy - cy) / radius) ** 2)
    a = np.clip(1 - d, 0, 1) ** 2 * alpha
    layer = np.zeros((h, w, 4), dtype=np.uint8)
    layer[..., 0], layer[..., 1], layer[..., 2] = color
    layer[..., 3] = a.astype(np.uint8)
    return Image.alpha_composite(base, Image.fromarray(layer, "RGBA"))


def top_scrim(base: Image.Image, height, alpha=90):
    w, h = base.size
    ramp = np.clip(1 - np.linspace(0, 1, height) / 1.0, 0, 1) ** 1.6
    layer = np.zeros((h, w, 4), dtype=np.uint8)
    layer[:height, :, 3] = (ramp[:, None] * alpha).astype(np.uint8)
    return Image.alpha_composite(base, Image.fromarray(layer, "RGBA"))


def paste_icon(base: Image.Image, icon: Image.Image, xy, size, radius):
    tile = icon.convert("RGB").resize((size, size), Image.LANCZOS)
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size * 4 - 1, size * 4 - 1), radius=radius * 4, fill=255
    )
    mask = mask.resize((size, size), Image.LANCZOS)
    base.paste(tile, xy, mask)


def rounded_shadow(size, radius, blur, alpha=150, offset=(0, 18)):
    w, h = size
    pad = blur * 2
    layer = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle(
        (pad, pad, pad + w, pad + h), radius=radius, fill=(0, 0, 0, alpha)
    )
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    return layer, (offset[0] - pad, offset[1] - pad)


def card_photo(photo: Image.Image, size, radius, border=7, stamp=None):
    w, h = size
    src = photo.convert("RGB")
    # zoom into the two faces, drop a little of the table at the bottom
    crop_box = (40, 185, 856, 1165)  # 816 x 980 source pixels
    src = src.crop(crop_box)
    img = cover(src, (w, h), centering=(0.5, 0.5))
    img = grade(img, brightness=1.10, warm=(1.04, 0.99, 0.93), contrast=1.06, color=1.04)
    img = add_grain(img, sigma=5.5, seed=11)

    if stamp:
        layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        font = mono(26, "Bold")
        text_w = tracked_width(stamp, font, px(0.6))
        x = w - px(30) - text_w
        y = h - px(32)
        d.text((x + px(1.0), y + px(1.2)), stamp, font=font, fill=(24, 10, 5, 175), anchor="ls")
        d.text((x, y), stamp, font=font, fill=(255, 150, 58, 255), anchor="ls")
        glow_layer = layer.filter(ImageFilter.GaussianBlur(px(3.5)))
        img = Image.alpha_composite(img.convert("RGBA"), glow_layer)
        img = Image.alpha_composite(img, layer)

    mask = Image.new("L", (w * 2, h * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w * 2 - 1, h * 2 - 1), radius=radius * 2, fill=255)
    mask = mask.resize((w, h), Image.LANCZOS)
    img.putalpha(mask)

    # light photographic border, then the rounded frame line
    border_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    bd = ImageDraw.Draw(border_layer)
    bd.rounded_rectangle((0, 0, w - 1, h - 1), radius=radius, outline=(246, 240, 228, 235), width=border)
    img = Image.alpha_composite(img, border_layer)
    return img


def phone_card(shot: Image.Image, height, radius, border=4):
    w = int(round(height * shot.width / shot.height))
    img = shot.convert("RGB").resize((w, height), Image.LANCZOS)
    mask = Image.new("L", (w * 2, height * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, w * 2 - 1, height * 2 - 1), radius=radius * 2, fill=255
    )
    mask = mask.resize((w, height), Image.LANCZOS)
    img.putalpha(mask)
    frame = ImageDraw.Draw(img)
    frame.rounded_rectangle(
        (0, 0, w - 1, height - 1), radius=radius,
        outline=(243, 238, 228, 255), width=border,
    )
    return img


# ------------------------------------------------------------------- canvases

def build_header(deck, photo, icon):
    W, H = 3840, 1646
    cw, ch = W * S, H * S
    base = background(
        photo, (cw, ch), centering=(0.5, 0.26), blur=px(30),
        brightness=0.56, warm=(1.15, 0.99, 0.82),
        left_scrim=0.68, vignette=0.62, seed=3,
        contrast=1.14, color=1.16, gamma=1.12,
    )
    base = glow(base, (px(2412), px(830)), px(620), alpha=34)
    d = ImageDraw.Draw(base)

    h = deck["header"]
    x_text = px(1122)

    # logo lockup
    icon_y, icon_s, icon_r = px(546), px(106), px(24)
    paste_icon(base, icon, (x_text, icon_y), icon_s, icon_r)
    wm_x = x_text + icon_s + px(28)
    draw_tracked(d, (wm_x, px(606)), h["wordmark"], sf(58, "Heavy"), INK, px(1.1))
    draw_tracked(d, (wm_x, px(646)), h["tagline"], mono(20, "Bold"), AMBER, px(6.4))

    # headline
    head = sf(110, "Heavy")
    line_y = [px(700), px(826)]
    rights = []
    for line, y in zip(h["headline"], line_y):
        d.text((x_text, y), line, font=head, fill=INK, anchor="lt")
        rights.append(x_text + d.textlength(line, font=head))
    max_head_right = max(rights)

    # subtitle + pill
    d.text((x_text, px(972)), h["subtitle"], font=sf(40, "Medium"), fill=SUB, anchor="lt")
    pill_font = sf(26, "Bold")
    pill_h = px(60)
    pill_pad = px(30)
    pill_w = tracked_width(h["pill"], pill_font, px(1.5)) + pill_pad * 2
    pill_y = px(1046)
    pl = Image.new("RGBA", (int(pill_w), pill_h), (0, 0, 0, 0))
    pd = ImageDraw.Draw(pl)
    pd.rounded_rectangle((0, 0, pill_w - 1, pill_h - 1), radius=pill_h / 2, fill=AMBER + (255,))
    base.alpha_composite(pl, (x_text, pill_y))
    draw_tracked(
        d, (x_text + pill_pad, pill_y + pill_h / 2 + px(9.5)),
        h["pill"], pill_font, PILL_INK, px(1.5),
    )

    # flash portrait card on the right edge of the safe area
    card_w, card_h = px(540), px(642)
    card = card_photo(photo, (card_w, card_h), radius=px(20), border=px(7), stamp=deck["assets"]["card_stamp"])
    shadow, off = rounded_shadow((card_w, card_h), px(20), px(26), alpha=165, offset=(0, px(16)))
    base.alpha_composite(shadow, (px(2152) + off[0], px(506) + off[1]))
    base.alpha_composite(card, (px(2152), px(506)))

    # safe-area assertions (1x coordinates)
    safe = (1097, 492, 2743, 1154)
    assert x_text / S >= safe[0], "text starts left of safe area"
    assert max_head_right / S <= safe[2] - 40, "headline overflows safe area"
    assert pill_y / S >= safe[1] and (pill_y + pill_h) / S <= safe[3], "pill outside safe area"
    assert (px(2152) + card_w) / S <= safe[2], "card crosses safe right edge"
    assert (px(506) + card_h) / S <= safe[3], "card crosses safe bottom edge"

    out = base.convert("RGB").resize((W, H), Image.LANCZOS)
    assert out.size == (W, H) and out.mode == "RGB"
    return out


def build_search(deck, photo, icon, shots):
    W, H = 1920, 1280
    cw, ch = W * S, H * S
    base = background(
        photo, (cw, ch), centering=(0.5, 0.30), blur=px(34),
        brightness=0.50, warm=(1.13, 0.98, 0.83),
        left_scrim=0.0, vignette=0.66, seed=5,
        contrast=1.12, color=1.14, gamma=1.10,
    )
    base = glow(base, (px(960), px(860)), px(680), alpha=36)
    base = top_scrim(base, px(560), alpha=110)
    d = ImageDraw.Draw(base)
    cx = cw // 2
    s = deck["search"]

    icon_s, icon_r = px(150), px(34)
    icon_y = px(78)
    tile = icon.convert("RGB").resize((icon_s, icon_s), Image.LANCZOS)
    mask = Image.new("L", (icon_s * 2, icon_s * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, icon_s * 2 - 1, icon_s * 2 - 1), radius=icon_r * 2, fill=255
    )
    mask = mask.resize((icon_s, icon_s), Image.LANCZOS)
    base.paste(tile, (cx - icon_s // 2, icon_y), mask)

    d.text((cx, px(250)), s["title"], font=sf(108, "Heavy"), fill=INK, anchor="mt")
    d.text((cx, px(390)), s["subtitle"], font=sf(45, "Medium"), fill=SUB, anchor="mt")

    pill_font = sf(26, "Bold")
    pill_h = px(58)
    track = px(1.4)
    text_w = tracked_width(s["pill"], pill_font, track)
    pill_w = text_w + px(64)
    pill_x = cx - pill_w / 2
    pill_y = px(478)
    pl = Image.new("RGBA", (int(pill_w), pill_h), (0, 0, 0, 0))
    ImageDraw.Draw(pl).rounded_rectangle(
        (0, 0, pill_w - 1, pill_h - 1), radius=pill_h / 2, fill=AMBER + (255,)
    )
    base.alpha_composite(pl, (int(pill_x), pill_y))
    draw_tracked(d, (pill_x + (pill_w - text_w) / 2, pill_y + pill_h / 2 + px(9)), s["pill"], pill_font, PILL_INK, track)

    # three-device fan
    heights = [px(606), px(652), px(606)]
    tops = [px(622), px(590), px(622)]
    centers = [px(556), px(960), px(1364)]
    angles = [-6.0, 0.0, 6.0]
    order = [0, 2, 1]  # centre phone pasted last, on top
    for i in order:
        card = phone_card(shots[i], heights[i], radius=px(34), border=px(3))
        card = card.rotate(angles[i], resample=Image.BICUBIC, expand=True)
        shadow, off = rounded_shadow(card.size, px(34), px(24), alpha=200, offset=(0, px(10)))
        sx = int(centers[i] - card.width / 2)
        sy = tops[i]
        base.alpha_composite(shadow, (sx + off[0], sy + off[1]))
        base.alpha_composite(card, (sx, sy))

    out = base.convert("RGB").resize((W, H), Image.LANCZOS)
    assert out.size == (W, H) and out.mode == "RGB"
    return out


def main():
    deck = json.loads((HERE / "deck.json").read_text())
    if "--print-copy" in sys.argv:
        print("HEADER 3840x1646")
        for k in ("headline", "subtitle", "pill"):
            print(f"  {k}: {deck['header'][k]}")
        print("SEARCH 1920x1280")
        for k in ("title", "subtitle", "pill"):
            print(f"  {k}: {deck['search'][k]}")
        return

    photo = ImageOps.exif_transpose(Image.open(HERE / deck["assets"]["photo"])).convert("RGB")
    icon = Image.open(HERE / deck["assets"]["icon"]).convert("RGB")
    shots = [
        ImageOps.exif_transpose(Image.open(HERE / p)).convert("RGB")
        for p in deck["search"]["shots"]
    ]

    header = build_header(deck, photo, icon)
    search = build_search(deck, photo, icon, shots)

    outputs = [
        ("header-3840x1646", header),
        ("search-1920x1280", search),
    ]
    manifest = {"assets": []}
    for name, img in outputs:
        png = HERE / f"{name}.png"
        jpg = HERE / f"{name}.jpg"
        img.save(png, optimize=True)
        img.save(jpg, quality=92, optimize=True, subsampling=0)
        manifest["assets"].append({
            "path": png.name,
            "width": img.width,
            "height": img.height,
            "mode": img.mode,
            "sha256": hashlib.sha256(png.read_bytes()).hexdigest(),
            "bytes": png.stat().st_size,
        })
        print(f"wrote {png.name} {img.size} {img.mode}")

    (HERE / "manifest.json").write_text(json.dumps(manifest, indent=1))
    print("safe-area assertions passed")


if __name__ == "__main__":
    main()
