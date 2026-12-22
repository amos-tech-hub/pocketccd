# Aurel implementation status

Reviewed December 8, 2026 against application revision `e07bde8`. The Xcode project targets iPhone on iOS 17.0 or later. The local version is **1.2.1 (4)**. The bundle ID remains `work.doublenine.pocketccd`.

| Revision | Changes present in the repository |
| --- | --- |
| 1.1.4 (2) | 22 camera bodies, five free bodies, eight storefront localizations and iOS 17 refinements. |
| 1.2.0 | Aurel branding, RAW capture on supported cameras, Display P3 rendering, film halation and grain, 24P CINE, QR recipe cards and frames rendered into exports. |
| 1.2.1 (4) | Revised viewfinder controls, About and Guide screens, web recipe sharing, event routing and contextual system review requests. |

## Capture and access

The free bodies are A70, IX8, X100, GR3 and G200 (Gold 200). The other 17 share six trial full-resolution saves. An active annual subscription or a lifetime purchase unlocks the full catalog, video recording and Recipe Studio. StoreKit supplies regional prices and eligible introductory offers. See the [purchase configuration](IAP_CONFIGURATION.en.md).

Camera and RAW format availability depend on the active hardware. Pocket Roll retains captures and supports local backup and restore. Recipe QR codes carry an HTTPS link to the support site's `/r/` page. The app also accepts existing `pocketccd://recipe` and `aurel://recipe` links. Event landing pages use the site's `/event/` route.

## Release evidence

The checkout contains eight-language 1.2.0 store metadata and [1.2.1 release notes](../store/release/ASC_1_2_1.md). A local version number does not establish TestFlight, review or storefront status. The December 8 documentation review examined source only. Build, physical-device capture, sandbox purchases and live link handoff results for this revision have not been established here.

## References

- [Project build settings](../PocketCCD.xcodeproj/project.pbxproj) and [app identity and URL schemes](../App/Info.plist)
- [Camera catalog](../Sources/Imaging/CCDLookMetadata.swift) and [StoreKit implementation](../Sources/Infrastructure/ProductInfrastructure.swift)
- [Recipe URL encoding and decoding](../Sources/Imaging/CustomRecipes.swift) and [event routing](../Sources/Infrastructure/PocketShortcuts.swift)
- [November engineering log and device observations](IMPLEMENTATION_HISTORY_2026-11-16.md)
