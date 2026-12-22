# 2026-11-26 · Four bodies, daylight (street / sky)

> Historical campaign material. For current release copy, see [Aurel 1.2.1](../../release/ASC_1_2_1.md).

Two comparison sets shot minutes apart on 2026-11-26, in English. Same visual language as the
night three-column post in `../2026-11-26/`: dark ground, accent dot + body code + personality,
two-line headline. Layout is a 2×2 grid with the photo **uncropped** (4:3 as shot) and the label
under the frame — so the burned-in date stamp never gets covered.

## Street — A7 / H1 / C1 / P3

Side-lit street, 08:24, four bodies four temperatures: warm → neutral → cold → soft glow.

| File | Size | Use |
|---|---|---|
| `posts/compare-street-4bodies-4x5-en.jpg` | 1080×1350 · q94 | Instagram feed |
| `reels/compare-street-4bodies-9x16-en.jpg` | 1080×1920 · q94 | TikTok photo post / Reels |

## Sky — P3 / H1 / N1 / M1

Shot up at one sky inside six seconds (08:27:27–33). The fourth body is black and white on purpose.

| File | Size | Use |
|---|---|---|
| `posts/compare-sky-4bodies-4x5-en.jpg` | 1080×1350 · q94 | Instagram feed |
| `reels/compare-sky-4bodies-9x16-en.jpg` | 1080×1920 · q94 | TikTok photo post / Reels |

9:16 keeps the block centred between the top bar and the footer at 83.5% height, clear of
TikTok's caption and button area.

`posts/` and `reels/` hold the English hand-off only. Chinese variants live in `zh/posts/` and
`zh/reels/` — kept for reference, not for upload.

## Build

```bash
PY=/Users/adam/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3
$PY scripts/make_compare_grid.py
```

- Source frames: `store/samples-1126/*.jpg` (from `pictures/1126` HEIC, 1600 px / q90)
- Swap bodies or copy: edit `SETS` at the top of `scripts/make_compare_grid.py`
- Dots use the in-app body accent (`CameraScreen.PocketHUD.color(for:)`): A7 amber, H1 copper,
  C1 blue, N1 teal, P3 rose, M1 silver — that keeps A7 and H1 apart even though both date stamps
  print orange.

## Copy

### Street

**Instagram**
> One street. Four bodies. Four colours. Warm 2003, Medium Tone, Cold Sharp, Soft Glow — not filters, cameras.
> Eight bodies in Pocket CCD. A7 and A8 are free.
> #PocketCCD #CCD #ccdcamera #digicam #streetphotography #filmphotography #y2k

**TikTok / Reels**
> Same street, four camera bodies. Watch the sky change. #ccd #ccdcamera #digicam #filmphotography

### Sky

**Instagram**
> One sky, four blues. Soft Glow, Medium Tone, Color Film — and the last one isn't a bug, it's Silver Mono.
> #PocketCCD #CCD #ccdcamera #digicam #sky #filmphotography

**TikTok / Reels**
> Same sky, four bodies. The last one isn't a bug. #ccd #ccdcamera #sky #photography
