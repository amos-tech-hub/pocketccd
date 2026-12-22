# PocketCCD home-screen drafts

> Design reference for the prototype in this directory. See the [current app specification](../../docs/PRODUCT_SPEC.md) for shipped scope.

Direction **A (instrument)** is chosen; its six states live in `A-states/` with a spec.

Four directions for the app's first screen (the camera viewfinder), drawn on the
same 393 × 852 pt canvas and rendered at 3× (1179 × 2556).

| File | Direction | Control density |
| --- | --- | --- |
| `A-instrument` | readout + shutter only | lowest |
| `B-consumer` | three mechanism cards above the shutter | highest |
| `C-flash` | flash pill + vertical EV axis | medium |
| `D-body` | camera body chrome + hardware key row | high (skeuomorphic) |

## What the references say

The eight US listings split into two families. ProCCD, CCD CAM, OldRoll, LoFi and
0.3MP prove "this is a camera" with body chrome, key rows and a burned-in date
stamp. Kapi, ism and Dazz keep a full-bleed image with a single bottom bar.
PocketCCD's current prototype sits between them; A and D pull toward the
hardware family, B and C toward the modern one.

## Before shipping

- The status bar is hard-coded (9:41, full bars). Replace with a real device
  capture or the App Store preview convention.
- The date stamp in every draft reads `14 11 '26`; it must match the capture
  metadata once the screens are real.
- `B` compresses the viewfinder to 448 pt to fit the three cards — verify the
  composition rule still holds at 4:3 and 16:9.
- `D`'s key row is four buttons; the shipped UI has flash, timer, ratio and
  settings, so the labels need to match the final control set.

## Files

`*.png` renders, `*.html` sources (assets relative: `../assets/night-friends.png`),
`home-drafts.png` contact strip.
