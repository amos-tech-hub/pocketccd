# Camera body asset provenance

The app's body picker prefers `CameraBody<shortName>.imageset` when the asset
exists and falls back to the vector `CompactCameraBodyGraphic` when it does not.
Before archiving a build, every body image must have a recorded source and
license, and must be free of third-party logos or model lettering.

## New bodies (2026-11-25)

| Asset | Added | Source / generation method | License | Logo-free check | Status |
|---|---|---|---|---|---|
| `CameraBodyH1` (`CameraBodyH1@2x/@3x.png`) | 2026-11-25 | **Generated in-house** (2026-11-25): Antigravity `image-generator` (Gemini image generation) from original de-branded front-elevation studio prompt (matte graphite medium-format silhouette, silver lens ring, orange shutter button; explicitly prohibited all logos, lettering, and brand marks) + local Python flood-fill alpha cutout and Lanczos resize (`240×157`, `360×236`). | Original in-house AI-generated asset; no third-party stock or trademarked source | Verified at 2x/3x: zero logos, zero brand text, zero model lettering | **CONFIRMED** |
| `CameraBodyP3` (`CameraBodyP3@2x/@3x.png`) | 2026-11-25 | **Generated in-house** (2026-11-25): Antigravity `image-generator` (Gemini image generation) from original de-branded front-elevation studio prompt (dark gunmetal compact body, brushed titanium top plate, silver lens ring, subtle rose accent; explicitly prohibited all logos, lettering, and brand marks) + local Python flood-fill alpha cutout and Lanczos resize (`240×148`, `360×222`). | Original in-house AI-generated asset; no third-party stock or trademarked source | Verified at 2x/3x: zero logos, zero brand text, zero model lettering | **CONFIRMED** |

## What "confirmed" means

Record one of the following for each row:

- **Generated in-house**: tool/model, prompt or scene description, author, date,
  and confirmation that no third-party logo or distinctive trade dress was
  requested.
- **Licensed/sourced**: source URL or invoice, license name, territory and
  duration, and the original unedited file.
- **Replaced**: new asset with its own row.

Until a row is confirmed, removing that imageset is a safe stopgap: the picker
will render the vector body instead, so the app still ships without the image.

## Submission gate

Do not archive or submit a build while any row above says **BLOCKED**.
