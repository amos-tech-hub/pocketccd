#!/usr/bin/env python3
"""Re-shoot checker for look tuning: identify the body, measure the frame, diff
against a saved baseline.

Built for the 2026-11-26 → 1127 loop: P3's mist now follows scene light
(`sceneGlowScale`, EV 8.5–11.5), and the only way to know whether the daytime
wash is gone is to shoot the same two scenes again and compare numbers.

    $PY scripts/compare_look_samples.py pictures/1127
    $PY scripts/compare_look_samples.py pictures/1126 --save-baseline   # once

Body identification: the burned-in date stamp is a fixed colour per body
(`DateStampRenderer.stampColor`), so the frame tells you which camera it is.
A7 and H1 both print orange; the blue channel (0.118 vs 0.173) separates them.
"""

import argparse
import json
import os
import subprocess
import tempfile

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASELINE = os.path.join(ROOT, "calibration", "look-samples-baseline.json")
CACHE = os.path.join(ROOT, ".tmp", "lookcompare")

STAMP_COLORS = {
    "A7": (1.00, 0.58, 0.12),
    "A8": (1.00, 0.30, 0.26),
    "C1": (0.68, 0.85, 1.00),
    "N2": (0.65, 1.00, 0.74),
    "N1": (0.35, 0.95, 0.88),
    "H1": (1.00, 0.56, 0.18),
    "P3": (1.00, 0.82, 0.88),
    "M1": (0.94, 0.94, 0.94),
}

IMAGE_EXT = (".heic", ".jpg", ".jpeg", ".png")


def decode(path):
    """HEIC needs sips; everything else opens directly. Decoded copies are
    cached so repeat runs stay fast."""
    os.makedirs(CACHE, exist_ok=True)
    if path.lower().endswith(IMAGE_EXT[1:]) or path.lower().endswith(".png"):
        return path
    name = os.path.splitext(os.path.basename(path))[0] + ".jpg"
    out = os.path.join(CACHE, name)
    if not os.path.exists(out) or os.path.getmtime(out) < os.path.getmtime(path):
        subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "95",
                        path, "--out", out],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return out


def identify_body(arr):
    """Nearest stamp colour, refined on the median of the matching pixels.

    M1 prints a white stamp, and a white road marking or a bright wall inside
    the stamp band matches it just as well as the glyphs. A frame that clearly
    carries colour is therefore never allowed to resolve to M1.
    """
    h, w, _ = arr.shape
    chroma = float((arr.max(axis=2).astype(np.int32) - arr.min(axis=2).astype(np.int32)).mean())
    candidates = {k: v for k, v in STAMP_COLORS.items() if not (k == "M1" and chroma > 4)}
    fs, mg = w * 0.022, w * 0.045
    y0, y1 = int(h - mg - fs * 1.45), int(h - mg + fs * 0.2)
    x0, x1 = int(w * 0.60), int(w - mg * 0.3)
    region = arr[y0:y1, x0:x1].reshape(-1, 3).astype(np.float32) / 255.0
    best, best_pixels = None, []
    for code, colour in candidates.items():
        mask = np.linalg.norm(region - np.array(colour, dtype=np.float32), axis=1) < 0.10
        if mask.sum() > len(best_pixels):
            best, best_pixels = code, region[mask]
    if best is None or len(best_pixels) < 200:
        return "?", 0.0
    # The stamp is drawn at alpha 0.94, so over a bright wall or road the print
    # picks up a few percent of the background and A7 (orange, blue 0.12) starts
    # looking like H1 (blue 0.17). Un-blend against the band's own median before
    # choosing.
    background = np.median(region, axis=0)
    median = np.clip((np.median(best_pixels, axis=0) - 0.06 * background) / 0.94, 0, 1)
    distances = sorted((np.linalg.norm(median - np.array(c)), c)
                       for c in STAMP_COLORS.values())
    gap = distances[1][0] - distances[0][0]
    return best, float(gap)


def lab(arr):
    x = arr.astype(np.float32) / 255.0
    lin = np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)
    m = np.array([[0.4124, 0.3576, 0.1805],
                  [0.2126, 0.7152, 0.0722],
                  [0.0193, 0.1192, 0.9505]])
    xyz = lin @ m.T / np.array([0.9505, 1.0, 1.089])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return 116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])


def measure(path):
    arr = np.array(Image.open(decode(path)).convert("RGB"))
    body, gap = identify_body(arr)
    luma = 0.2126 * arr[..., 0] + 0.7152 * arr[..., 1] + 0.0722 * arr[..., 2]
    L, a, b = lab(arr)
    # Midtone micro-contrast: |Laplacian| over pixels that sit in the 30–80 L*
    # band. A washed-out daylight frame loses bite here first.
    lap = (4 * luma[1:-1, 1:-1] - luma[:-2, 1:-1] - luma[2:, 1:-1]
           - luma[1:-1, :-2] - luma[1:-1, 2:])
    mid = (L[1:-1, 1:-1] > 30) & (L[1:-1, 1:-1] < 80)
    return {
        "file": os.path.basename(path),
        "body": body,
        "stamp_gap": round(gap, 3),
        "L_mean": round(float(L.mean()), 2),
        "L_std": round(float(L.std()), 2),
        "a_mean": round(float(a.mean()), 2),
        "b_mean": round(float(b.mean()), 2),
        "midtone_micro": round(float(np.abs(lap[mid]).mean()), 3) if mid.any() else 0.0,
        "below_8": round(float((luma < 8).mean() * 100), 2),
        "above_246": round(float((luma >= 246).mean() * 100), 2),
        "p99_9": round(float(np.percentile(luma, 99.9)), 1),
    }


def group(rows):
    """Per-body means, so 2–3 frames per body compare cleanly."""
    out = {}
    for row in rows:
        if row["body"] == "?":
            continue
        out.setdefault(row["body"], []).append(row)
    return {body: {k: round(float(np.mean([r[k] for r in items])), 2)
                   for k in ("L_mean", "L_std", "midtone_micro", "below_8", "above_246", "p99_9")}
            for body, items in out.items()}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--save-baseline", action="store_true")
    ap.add_argument("--baseline", default=BASELINE)
    ap.add_argument("--only", help="keep one body, e.g. P3 (the 1127 gate check)")
    ap.add_argument("--files", help="comma separated filename fragments, e.g. 6984,6985")
    args = ap.parse_args()

    files = sorted(os.path.join(args.folder, f) for f in os.listdir(args.folder)
                   if f.lower().endswith(IMAGE_EXT) and not f.startswith("."))
    if not files:
        print("no images in", args.folder)
        return
    rows = [measure(f) for f in files]
    if args.files:
        wanted = [w.strip() for w in args.files.split(",") if w.strip()]
        rows = [r for r in rows if any(w in r["file"] for w in wanted)]
    if args.only:
        rows = [r for r in rows if r["body"] == args.only.upper()]
        if not rows:
            print("no %s frames in %s" % (args.only.upper(), args.folder))
            return
    for row in rows:
        print("%-28s %-3s L*%6.2f  micro %5.3f  <=8 %5.2f%%  >246 %5.2f%%  p99.9 %5.1f"
              % (row["file"][:28], row["body"], row["L_mean"], row["midtone_micro"],
                 row["below_8"], row["above_246"], row["p99_9"]))

    summary = group(rows)
    if args.save_baseline:
        with open(args.baseline, "w") as f:
            json.dump({"source": args.folder, "bodies": summary}, f, indent=1)
        print("\nbaseline written:", os.path.relpath(args.baseline, ROOT))
        return

    if not os.path.exists(args.baseline):
        print("\n(no baseline yet — rerun with --save-baseline on the reference folder)")
        return
    with open(args.baseline) as f:
        baseline = json.load(f)["bodies"]
    print("\n%-4s %8s %8s %10s %10s %8s" % ("body", "dL*", "dMicro", "d<=8%", "d>246%", "dP99.9"))
    for body, now in sorted(summary.items()):
        if body not in baseline:
            continue
        old = baseline[body]
        print("%-4s %8.2f %8.3f %10.2f %10.2f %8.1f"
              % (body,
                 now["L_mean"] - old["L_mean"],
                 now["midtone_micro"] - old["midtone_micro"],
                 now["below_8"] - old["below_8"],
                 now["above_246"] - old["above_246"],
                 now["p99_9"] - old["p99_9"]))


if __name__ == "__main__":
    main()
