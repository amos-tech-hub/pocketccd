#!/usr/bin/env python3
"""
Objective, scene-grouped A/B photo analyzer for Aurel vs competitor (e.g., Gloam).
- Reads real EXIF (ISO, shutter, CompositeImage).
- Computes full-frame perceptual tonal distribution (L, P5, P50, P95, clip/crush).
- Auto-detects textured tiles (top 20% gradient) for scale-normalized 1px/3px sharpness
  and flat tiles (bottom 15% gradient) for flat-area grain — ZERO hardcoded crops.
- Generates side-by-side visual comparison contact sheets per scene.
"""
from __future__ import annotations

import glob
import os
import re
import statistics
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageOps

DIR = sys.argv[1] if len(sys.argv) > 1 else "pictures/1230"
OUT = sys.argv[2] if len(sys.argv) > 2 else "/Users/adam/.gemini/antigravity/brain/433e0c88-331c-4f17-b34b-0272b8463bb8/scratch/audit_1230"
os.makedirs(OUT, exist_ok=True)


def parse_file(path: str):
    fn = os.path.basename(path)
    # Gloam: 20261230162952489_4EAB54_T3N.JPG
    m_gloam = re.match(r"20261230(\d{2})(\d{2})(\d{2})\d+_[A-F0-9]+_([A-Z0-9]+)\.JPG$", fn, re.I)
    if m_gloam:
        hh, mm, ss, body = int(m_gloam.group(1)), int(m_gloam.group(2)), int(m_gloam.group(3)), m_gloam.group(4)
        return ("Gloam", body, hh * 3600 + mm * 60 + ss, path)
    # Aurel: 20261230_163034_G200.JPG
    m_aurel = re.match(r"20261230_(\d{2})(\d{2})(\d{2})_([A-Z0-9]+)\.JPG$", fn, re.I)
    if m_aurel:
        hh, mm, ss, body = int(m_aurel.group(1)), int(m_aurel.group(2)), int(m_aurel.group(3)), m_aurel.group(4)
        return ("Aurel", body, hh * 3600 + mm * 60 + ss, path)
    return None


def analyze_image(path: str):
    im0 = Image.open(path)
    exif = im0.getexif()
    exif_ifd = exif.get_ifd(0x8769) if hasattr(exif, "get_ifd") else {}
    iso = exif_ifd.get(34855, None)
    comp = exif_ifd.get(42080, None)
    shutter = exif_ifd.get(33434, None)

    im = ImageOps.exif_transpose(im0).convert("RGB")
    w0, h0 = im.size
    # Normalize long edge to 1200px so 1px/3px frequency metrics are resolution-invariant
    scale = 1200.0 / max(w0, h0)
    im12 = im.resize((int(round(w0 * scale)), int(round(h0 * scale))), Image.Resampling.LANCZOS)
    w, h = im12.size

    # Tonal & color metrics on 300px grid
    sm = im12.resize((300, int(round(300 * h / w))), Image.Resampling.BILINEAR)
    px = [(r / 255.0, g / 255.0, b / 255.0) for r, g, b in sm.getdata()]
    n = len(px)
    lums = sorted(0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b in px)
    l_mean = sum(lums) / n
    p5, p50, p95 = lums[int(n * 0.05)], lums[int(n * 0.50)], lums[int(n * 0.95)]
    hi = sum(1 for v in lums if v > 0.97) / n * 100
    lo = sum(1 for v in lums if v < 0.06) / n * 100
    sat = sum((max(r, g, b) - min(r, g, b)) / max(1e-6, max(r, g, b)) for r, g, b in px) / n
    rm = sum(r for r, g, b in px) / n
    bm = sum(b for r, g, b in px) / n

    # Auto-tiled multi-scale sharpness & flat-area grain on luminance
    gray = im12.convert("L")
    b1 = gray.filter(ImageFilter.GaussianBlur(1.0))
    b3 = gray.filter(ImageFilter.GaussianBlur(3.0))
    gd, b1d, b3d = list(gray.getdata()), list(b1.getdata()), list(b3.getdata())
    tile = 64
    tile_stats = []
    for ty in range(0, h - tile + 1, tile):
        for tx in range(0, w - tile + 1, tile):
            d1_sum = d3_sum = 0.0
            vals = []
            for y in range(ty, ty + tile, 2):
                row = y * w
                for x in range(tx, tx + tile, 2):
                    idx = row + x
                    gval = gd[idx]
                    vals.append(gval)
                    d1_sum += abs(gval - b1d[idx])
                    d3_sum += abs(gval - b3d[idx])
            cnt = len(vals)
            mean_v = sum(vals) / cnt
            var = sum((v - mean_v) ** 2 for v in vals) / cnt
            tile_stats.append((var, d1_sum / cnt, d3_sum / cnt))

    tile_stats.sort(key=lambda t: t[0])
    m = len(tile_stats)
    flat_tiles = tile_stats[: max(1, int(m * 0.15))]
    tex_tiles = tile_stats[int(m * 0.80) :]
    grain_1 = statistics.median(t[1] for t in flat_tiles)
    sharp_1 = statistics.median(t[1] for t in tex_tiles)
    sharp_3 = statistics.median(t[2] for t in tex_tiles)

    return {
        "size": f"{w0}x{h0}",
        "iso": iso,
        "comp": comp,
        "shutter": round(float(shutter), 4) if shutter else None,
        "L": l_mean,
        "P5": p5,
        "P50": p50,
        "P95": p95,
        "Dyn": p95 - p5,
        "Sat": sat,
        "RB": rm / max(1e-6, bm),
        "hi": hi,
        "lo": lo,
        "sharp1": sharp_1,
        "sharp3": sharp_3,
        "grain1": grain_1,
        "im12": im12,
    }


def main():
    parsed = [p for p in (parse_file(f) for f in sorted(glob.glob(os.path.join(DIR, "*.JPG")))) if p]
    # 4 scene windows by timestamp
    scenes = [
        ("S1_1629", 16 * 3600 + 29 * 60, 16 * 3600 + 31 * 60 + 50),
        ("S2_1632", 16 * 3600 + 32 * 60, 16 * 3600 + 33 * 60 + 30),
        ("S3_1635", 16 * 3600 + 35 * 60, 16 * 3600 + 36 * 60 + 35),
        ("S4_1640", 16 * 3600 + 40 * 60, 16 * 3600 + 48 * 60),
    ]
    focus_aurel = ["GR3", "G200", "T3", "X100", "P3"]
    focus_gloam = ["GRDN", "U2N", "T3N", "FXN"]

    for sname, t0, t1 in scenes:
        items = [x for x in parsed if t0 <= x[2] <= t1]
        gloams = {b: p for app, b, _, p in items if app == "Gloam" and b in focus_gloam}
        aurels = {b: p for app, b, _, p in items if app == "Aurel" and b in focus_aurel}
        print(f"\n==================== {sname} ====================")
        row1, row2 = [], []
        for b in focus_gloam:
            if b in gloams:
                st = analyze_image(gloams[b])
                print(f"  Gloam {b:4s} | ISO={str(st['iso']):4s} Comp={str(st['comp']):4s} | L={st['L']:.3f} P50={st['P50']:.3f} P95={st['P95']:.3f} P5={st['P5']:.3f} | Sat={st['Sat']:.3f} RB={st['RB']:.2f} | >97={st['hi']:4.2f}% <06={st['lo']:4.2f}% | sharp(1/3)={st['sharp1']:.2f}/{st['sharp3']:.2f} grain={st['grain1']:.2f}")
                row1.append((f"Gloam {b}", st))
        for b in focus_aurel:
            if b in aurels:
                st = analyze_image(aurels[b])
                print(f"  Aurel {b:4s} | ISO={str(st['iso']):4s} Comp={str(st['comp']):4s} | L={st['L']:.3f} P50={st['P50']:.3f} P95={st['P95']:.3f} P5={st['P5']:.3f} | Sat={st['Sat']:.3f} RB={st['RB']:.2f} | >97={st['hi']:4.2f}% <06={st['lo']:4.2f}% | sharp(1/3)={st['sharp1']:.2f}/{st['sharp3']:.2f} grain={st['grain1']:.2f}")
                row2.append((f"Aurel {b}", st))

        # Build 2-row visual sheet (Row 1: Gloam, Row 2: Aurel)
        cols = max(len(row1), len(row2))
        tw, th = 360, 520
        sheet = Image.new("RGB", (cols * tw, 2 * th), (16, 16, 18))
        draw = ImageDraw.Draw(sheet)
        for r_idx, row in enumerate([row1, row2]):
            for c_idx, (label, st) in enumerate(row):
                thumb = ImageOps.fit(st["im12"], (tw - 8, th - 40))
                x, y = c_idx * tw + 4, r_idx * th + 4
                sheet.paste(thumb, (x, y))
                draw.text((x + 4, y + th - 36), f"{label}  P50={st['P50']:.2f} Sat={st['Sat']:.2f} s3={st['sharp3']:.1f}", fill=(245, 240, 232))
        out_path = os.path.join(OUT, f"{sname}_compare.jpg")
        sheet.save(out_path, quality=88)
        print(f"  -> Saved {out_path}")


if __name__ == "__main__":
    main()
