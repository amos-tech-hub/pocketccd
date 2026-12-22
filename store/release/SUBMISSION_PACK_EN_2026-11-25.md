# Pocket CCD · App Store Submission Pack (English)

> Historical campaign material. For current release copy, see [Aurel 1.2.1](ASC_1_2_1.md).

Prepared: 2026-11-25 (Asia/Shanghai)
Version: **1.0.2 (build 5)** · Bundle `work.doublenine.pocketccd` · iPhone only · iOS 17+
Price: free download + one non-consumable in-app purchase **$9.99** (`work.doublenine.pocketccd.full`)
Primary language: English (U.S.) · Primary category: Photo & Video

> Every block below is copy-paste ready for App Store Connect. Character counts are exact.
> What changed this round: the three-page tour became a single welcome screen, and three more bodies
> (N1 Color Film, H1 Medium Tone, P3 Soft Glow) bring the set to eight. Both are visible in the
> screenshots, so the build you upload must contain all eight bodies.

---

## 1. App information

| Field | Value |
|---|---|
| Name | `Pocket CCD` (10/30) |
| Subtitle | `CCD Camera for Night Memories` (29/30) |
| Bundle ID | `work.doublenine.pocketccd` |
| SKU | `pocketccd-001` |
| Primary category | Photo & Video |
| Secondary category | — (leave empty) |
| Age rating | 4+ (see §6) |
| Copyright | `2026 DoubleNine` — confirm the exact legal seller name before entering |
| Price | Free |
| In-app purchase | `Pocket CCD Full` — non-consumable, $9.99, Family Sharing on |

Alternative subtitle if you want the new positioning in the title area (24/30):
`Eight cameras, one night`

---

## 2. URLs

| Field | Value |
|---|---|
| Marketing URL | `https://pocketccd.doublenine.work/` (checked 2026-11-25: 200) |
| Support URL | `https://pocketccd.doublenine.work/support.html` (307 → clean `/support`, 200) |
| Privacy Policy URL | `https://pocketccd.doublenine.work/privacy.html` (307 → clean `/privacy`, 200) |
| Support email | `support@doublenine.work` |

---

## 3. Promotional text — 151/170

```
Eight pocket cameras, one night. N1 Color Film, H1 Medium Tone and P3 Soft Glow join A7, A8, C1, N2 and M1 — each with its own colour, flash and grain.
```

---

## 4. Description — 1590 characters

```
Pocket CCD turns a night out into frames that look like they came off a real early-2000s digital camera — direct flash, honest grain, and a date stamp you did not add afterwards.

Pick up a pocket camera, frame the moment, press the shutter. Each body reacts to light, exposure and flash in its own way, with its own colour, noise, bloom, date treatment and shutter character.

EIGHT POCKET CAMERAS
A7 Warm 2003 · A8 Party Flash · C1 Cold Sharp · N2 Green Grain · N1 Color Film · H1 Medium Tone · P3 Soft Glow · M1 Silver Mono. A7 and A8 are free; one purchase unlocks the other six, including any body added later. No subscription.

BUILT FOR FRIENDS AFTER DARK
Flash Party takes a short burst and suggests a keeper on device. Flash Pair and Flash Sequence keep every original while turning one moment into a set worth sending.

YOUR DAY, AS A POCKET ROLL
Collect 12 or 24 frames, add short notes, export a restrained contact sheet, or turn a roll into a vertical Pocket Day video.

DIGITAL NEGATIVES
Every shot keeps the camera's untouched file, like a negative. Re-develop it with another body later, or re-run a newer tuning on an old photo.

A CAMERA, NOT AN EDITOR
Tap to focus, pinch to zoom, adjust exposure, switch lenses, use a date stamp, or import a photo. No beauty sliders, no feeds, no accounts, no filter store.

PRIVATE BY DESIGN
Rendering, face and detail analysis, best-frame suggestions and roll organisation all happen on your iPhone. Pocket CCD needs no account and sends no product analytics to a developer server.

Choose a camera. Press the shutter. Keep the night.
```

---

## 5. Keywords — 89/100

```
ccd,digicam,retro,vintage,y2k,flash,party,date stamp,grain,analog,film camera,point shoot
```

---

## 6. Age rating

Answer **None** to every content-description question. No user-generated content is posted or
shared inside the app; photos are written to the user's own library.

Recommended result: **4+**.

---

## 7. What's New — 1.0.2

```
Pocket CCD 1.0.2 — Eight Bodies

• N1 Color Film, H1 Medium Tone and P3 Soft Glow join the set. Eight pocket cameras, eight ways the night can look. Both new bodies are included in Pocket CCD Full.
• One-page welcome: the three-page tour is gone. The first screen now shows the same night frame on three bodies, then drops you straight into the viewfinder.
• Softer sharpening and a smoother highlight shoulder — skin, hair and bright skies stop showing halos.
• Grain reshaped around mid-grey; a new foliage separation keeps night skin from going green-grey.
• Direct flash is held at 1/45 s or faster, so hand-held flash frames stay crisp.
• Fixes: 50 mm preview parity, a stutter on the first preview frame, and Pocket Roll backups.
```

---

## 8. Screenshots (iPhone 6.3" slot only)

The app is iPhone-only, so there is exactly one screenshot slot to fill: **1206 × 2622**.
Upload all three, in this order.

| # | File | Headline | What it shows |
|---|---|---|---|
| 01 | `store/iphone/en/01-warm-green-silver.png` | Warm, green, or silver. | Same night frame on A7 / N2 / M1 |
| 02 | `store/iphone/en/02-flash-cold-glow.png` | Flash, cold, or glow. | Same night frame on A8 / C1 / P3 |
| 03 | `store/iphone/en/03-film-medium-silver.png` | Film, medium, or silver. | Same night frame on N1 / H1 / M1 |

All three are 1206 × 2622, RGB, no alpha. Regenerate with:

```bash
$PY store/tools/make_compare_screens.py --out store/iphone/en
```

Optional creative assets (not screenshot slots, use for the product-page header / search results if
your account has those placements): `store/creative/header-3840x1646.png`,
`store/creative/search-1920x1280.png`.

---

## 9. App Privacy

**Data Not Collected.** No tracking, no ATT prompt, no third-party SDKs.

| Question | Answer |
|---|---|
| Do you or your third-party partners collect data from this app? | No |
| Used for tracking? | No |
| Advertising SDKs / analytics sent to a server | None |
| Accounts | None — the app never asks you to sign in |

Local-only items that do **not** need a privacy label: camera frames and rendered photos, roll
notes, and `UserDefaults` flags (onboarding completion, entitlement cache, product counters).
`PrivacyInfo.xcprivacy` already declares `UserDefaults` (`CA92.1`) and no tracking domains.

---

## 10. App Review Information

| Field | Value |
|---|---|
| Sign-in required | No — the app has no accounts |
| Contact | Adam · `support@doublenine.work` |
| Demo account | Not needed |
| Notes | See below |

```
Pocket CCD is a camera app with no account, no server and no ads. Everything is processed on device.

To review the main flow:
1. Launch the app. The first screen shows one night frame on three camera bodies; tap
   "Shoot your first photo on A7" to open the viewfinder.
2. Grant camera access, then press the shutter. The photo is processed on device and the result sheet
   lets you save it to Photos.
3. The camera strip under the viewfinder switches bodies. A7 and A8 are free; the other six show a
   lock and open the Pocket CCD Full purchase sheet (non-consumable, $9.99, restore supported).

Camera note: on the Simulator the viewfinder shows a "camera unavailable" placeholder because there is
no camera device. Please test capture on a physical iPhone.

Photos are only written to the library with add-only access when the user taps Save. The app sends no
product analytics to a server.
```

---

## 11. Pre-submission checklist

| Item | Status |
|---|---|
| Marketing / support / privacy URLs reachable without login | ✅ 200 / 307→200 on 2026-11-25 |
| `MARKETING_VERSION` = 1.0.2, `CURRENT_PROJECT_VERSION` = 5 | ✅ in project |
| Build contains all eight bodies (A7 A8 C1 N2 N1 H1 P3 M1) | ⚠️ N1 / H1 / P3 are in the working tree, uncommitted — build from this tree, not from the last tag |
| Screenshots uploaded: 3 × 1206 × 2622 | ✅ `store/iphone/en/` |
| `PrivacyInfo.xcprivacy` present, no tracking | ✅ |
| IAP `work.doublenine.pocketccd.full` created, priced $9.99, Family Sharing on | required in ASC |
| Review notes pasted (§10) | ✅ above |
| Export compliance | already answered: uses only standard HTTPS, no custom cryptography |

---

## 12. Open item

Section 4 and 7 claim **eight** camera bodies. If the build you upload still ships four or five
bodies, either upload the eight-body build or change:

- Description bullet `EIGHT POCKET CAMERAS` → list only the bodies present;
- Promotional text → drop the bodies that do not exist yet;
- Screenshot 01 / 03 → use only bodies that ship.

Nothing else in this pack depends on the body count.
