# PocketCCD hero drafts

> Design reference for the prototype in this directory. See the [current app specification](../../docs/PRODUCT_SPEC.md) for shipped scope.

Eight App Store first-screenshot drafts, each rebuilt from one of the eight
top-ranked US retro-camera listings sampled on 2026-11-14. Same canvas
(1290 × 2796), same product claim: direct flash, burned-in date stamp, three CCD
mechanisms, one-time purchase.

| Draft | Formula borrowed from | Claim |
| --- | --- | --- |
| `01-ism-three-mechanisms` | ism (#20): light field, huge type, screen, option strip | 3 mechanisms, not 500 filters |
| `02-dazz-one-night` | Dazz (#21): dark collage, two-line copy | Analog CCD, one night |
| `03-kapi-split` | Kapi (#93): vertical before/after | The preview is the photo |
| `04-proccd-hardware` | ProCCD: body chrome, bracket title, stamp | One dial, no dashboard |
| `05-lofi-light-device` | LoFi: light ground, floating body, badges | Direct flash, no retouch |
| `06-ccdcam-grid` | CCD CAM: 2×2 contact grid, model chips | Analog CCD, honestly |
| `07-03mp-declaration` | 0.3MP: pure typographic statement | Not a filter, a camera |
| `08-oldroll-viewfinder` | OldRoll: full-bleed frame + mode bar | Night roll |

## Open before this becomes store art

- Every photo is an existing Night Roll sample, not a fresh capture. Replace
  `03` with a real phone-vs-PocketCCD pair shot in the same scene, and `02` /
  `06` with six frames that share one date stamp.
- The date stamp reads `14 11 '26` because the app renders the capture date. Do
  not ship a screenshot whose stamp disagrees with the sample's metadata.
- Pricing copy (`$9.99 once`) must match the shipping product configuration.
- `04` and `05` show a stylised camera body that is not the shipping UI. Either
  align it with the real viewfinder chrome or keep it as a mood-only cover.

## Files

- `*.png` — 1290 × 2796 renders.
- `*.html` — sources; assets referenced relatively (`../assets`, `../refinement-v3`).
- `sheet.png` — 4 × 2 contact sheet.
- `index.html` — gallery with the rationale for each draft.
