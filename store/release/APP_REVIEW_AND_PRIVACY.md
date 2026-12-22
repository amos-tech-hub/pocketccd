# Aurel review and privacy reference

Local submission target: **1.2.1 (4)**, iPhone, iOS 17+. The app registers the Aurel display name and keeps its existing bundle and StoreKit identifiers. The annual and lifetime products, trial saves and restore behavior are documented in the [purchase reference](../../docs/IAP_CONFIGURATION.en.md).

The [Info.plist](../../App/Info.plist) declares camera, microphone, add-only Photos, local network and when-in-use location permissions. Review privacy responses against the [privacy manifest](../../App/PrivacyInfo.xcprivacy) and the features enabled in the submitted binary. Production storefront answers, review status and device test results for build 4 have not been verified in this review.

## Archived review evidence for 1.0.0 (1)

Checked against Apple’s live documentation on 2026-11-16.

## November submission facts

- Build toolchain: Xcode 27.2 / iOS 27.2 SDK observed locally; Apple currently requires Xcode 26+ and iOS 26+ SDK for uploads after 2026-04-28.
- Deployment target: iOS 17.0.
- Device family: iPhone only (`TARGETED_DEVICE_FAMILY = 1`).
- Version/build: 1.0.0 (1).
- Login: none.
- Ads: none.
- Third-party SDKs: none observed in the Xcode project.
- Purchase: StoreKit 2 non-consumable `work.doublenine.pocketccd.full`.
- Privacy manifest: UserDefaults category with reason `CA92.1`; no tracking and no collected-data declarations.
- Entitlements file: empty.

## App Privacy answers

**Does this app or its third-party partners collect data?**  
Recommended answer: **No, we do not collect data from this app.**

Reasoning:

- Photos, videos, notes, roll metadata, calibration records, counters and preferences stay on device.
- Optional location is embedded into a new photo only when the user enables Location tag; Pocket CCD does not receive or retain it.
- Paired Capture transfers selected media directly between nearby user devices, not to a developer server.
- StoreKit purchase state comes from Apple and is cached locally.
- Sharing is explicitly initiated by the user through iOS or Instagram.
- The marketing website uses Google Tag Manager, but that code is not embedded in the app. Website analytics must remain disclosed in the website privacy policy, not declared as app collection unless a web view is later added to the app.

**Tracking**  
No. Do not include an ATT prompt or `NSUserTrackingUsageDescription` unless the binary later adds cross-app or cross-site tracking.

**Privacy Policy URL**  
`https://pocketccd.doublenine.work/privacy.html`

**Privacy Choices URL**  
Optional; leave blank. There is no Pocket CCD account or developer-held user record to manage.

### Evidence that must remain aligned

- `PrivacyInfo.xcprivacy`: no collected data, no tracking, UserDefaults `CA92.1`.
- App Store privacy label: Data Not Collected.
- In-app Privacy screen: local-only behavior.
- Public privacy policy: app does not send in-app analytics; website GTM disclosed separately.
- Runtime network audit: no unexpected server traffic from the app binary.

## Updated age-rating questionnaire

Recommended result: **4+**, subject to App Store Connect’s generated result.

Answer **None / No** for:

- violence, weapons, horror/fear themes;
- sexual content or nudity;
- profanity or crude humor;
- alcohol, tobacco or drug references;
- gambling, simulated gambling or loot boxes;
- medical or wellness advice;
- unrestricted web access;
- user-to-user messaging, public chat, social feed or public user-generated content;
- advertising.

App-specific clarifications:

- Users create photos locally, but Pocket CCD does not host or publish public user-generated content.
- Nearby Paired Capture is a direct, user-initiated device connection and is not an open social or messaging system.
- System sharing hands chosen media to another installed app; Pocket CCD does not operate the destination service.

## Export compliance

Pocket CCD uses Apple system frameworks, including encrypted MultipeerConnectivity sessions, and does not implement proprietary cryptography. The Account Holder should confirm the export-compliance questionnaire against the exact archive. The likely outcome is exempt/no documentation required when encryption is limited to Apple-provided operating-system functionality, but this is a legal/export declaration and should not be guessed during submission.

## App Review notes — paste into App Store Connect

Pocket CCD is an iPhone-only camera app with no login or account.

Core review path:
1. Launch the app and complete the three onboarding pages.
2. Allow Camera access to reach the live viewfinder.
3. A7 and A8 are free. Tap C1 or N2 to open the Pocket CCD Full paywall.
4. Pocket CCD Full is the non-consumable StoreKit 2 product `work.doublenine.pocketccd.full`; it permanently unlocks every other camera body. Restore Purchases is available from the paywall and Camera Setup → Pocket CCD.
5. Capture a photo, then use Save to Photos or Share. Photos permission is add-only.
6. Open Pocket Roll from the top-right roll control to review local roll, contact-sheet and backup features.

Hardware notes:
- Simulator camera capture is unavailable; please review capture behavior on a physical iPhone.
- Available lenses, flash, manual exposure values and simultaneous front/rear Dual Memory depend on the device. Unsupported Dual Memory devices show a clearly labeled guided sequential fallback.
- Pocket Moment requests microphone access only when recording its optional two-second clip with sound.
- Paired Capture requests local-network access only when the reviewer opens the nearby-device feature.
- Location is off by default and is requested only if Location tag is enabled.

The app has no external purchase link, subscription, advertising SDK, account, social feed or developer-operated cloud photo service.

Support: https://pocketccd.doublenine.work/support.html
Privacy: https://pocketccd.doublenine.work/privacy.html

## In-App Purchase review information

**Reference name**  
Pocket CCD Full

**Product ID**  
`work.doublenine.pocketccd.full`

**Type**  
Non-Consumable

**Family Sharing**  
Enable.

**English display name (≤30)**  
Pocket CCD Full

**English description (≤45)**  
Unlock every camera body forever.

**简体中文显示名称**  
Pocket CCD 完整版

**简体中文描述**  
永久解锁全部相机机身。

**繁體中文顯示名稱**  
Pocket CCD 完整版

**繁體中文描述**  
永久解鎖全部相機機身。

**IAP Review Notes — paste into the product**

This non-consumable unlocks every other camera body permanently. A7 and A8 remain free.

To locate the purchase:
1. Complete onboarding and allow Camera access.
2. On the camera screen, tap any locked camera card; or open Camera Setup → Pocket CCD.
3. The Pocket CCD Full paywall shows the localized App Store price and an UNLOCK FOREVER button.
4. Restore Purchases is visible on the paywall and in Camera Setup while locked.

No login is required. The app uses StoreKit 2 and recognizes only verified, non-revoked entitlements for product ID `work.doublenine.pocketccd.full`.

**Required review screenshot**  
Use the current paywall screenshot showing A7/A8 free, C1/N2/M1 locked, the localized purchase button and Restore Purchases. Current source: `store/review/iap-paywall.png` (1206×2622, re-captured 2026-11-19).

## Release method

Recommended for 1.0:

1. Internal TestFlight on at least two physical iPhones.
2. External TestFlight group for the 30-scene and real group/night validation.
3. Manual App Store release after approval, or a scheduled release only when launch communications are ready.
4. For later updates, consider Apple’s seven-day phased release; for a first launch, staged country availability is a separate product decision.

## Remaining blocking evidence

- Public DNS and public access for Support and Privacy URLs.
- App Store Connect IAP exists, is priced, localized and attached to the submission.
- Sandbox purchase + restore succeeds on a physical iPhone.
- Final archive validates and uploads with Distribution signing.
- Real camera, flash, Photos save, Instagram handoff and long-roll memory pass on device.
- Copyright/legal seller name and country availability are confirmed.

## Completed release evidence

- Screenshot copy approved on 2026-11-16.
- Seven English iPhone screenshots generated at 1206×2622, RGB, no alpha.
- Header and search creatives generated and visually checked, including the header safe area.
- Screenshots re-captured on 2026-11-16 from the XCUITest harness (iPhone 17 Pro, iOS 27.0) after the Simulator demo frame was rebuilt as a procedural night scene; 01-camera, 02-camera and 06-privacy were re-captured again on 2026-11-18 to carry the new camera names (Warm 2003 / Party Flash / Cold Sharp / Green Grain) and the `Pocket CCD` brand: blurred city backdrop, flash-lit table, no third-party photo, no real face. Hero screen 01 documents A8, matching the copy. Screen 07 is the exception to the synthetic scene: it is a 2×2 grid of real A7 daylight frames captured on 2026-11-19 (lake, park portrait, kayaks, beach), cropped by `store/tools/make_store_screens.py`; the in-app date stamp is part of the capture, not added in post.
- Creative badges changed from the internal markers `SAFE` / `CCD` to `NO SUBSCRIPTION` / `ON-DEVICE`; pill labels are now centre-anchored (the generator had been drawing them half-width off-centre).
- Keyword fields de-spaced and re-measured in characters (en 99/100, 简/繁 57/100).
- Release build succeeds without source compiler warnings; the final App Store upload still requires Distribution signing.

## Apple sources checked

- App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Upcoming requirements: https://developer.apple.com/news/upcoming-requirements/
- Screenshot specifications: https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
- Product page metadata: https://developer.apple.com/app-store/product-page/
- Platform version fields: https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/
- Manage app privacy: https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/
- IAP review information: https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/view-and-edit-in-app-purchase-information/

