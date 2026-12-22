# Aurel in-app purchase configuration

Local version 1.2.1 (4). A70, IX8, X100, GR3 and G200 are free. The other 17 bodies share six full-resolution trial saves. An active annual subscription or lifetime purchase unlocks all bodies, video recording and Recipe Studio.

| Product ID | Type |
| --- | --- |
| `work.doublenine.pocketccd.yearly` | Auto-renewable annual subscription |
| `work.doublenine.pocketccd.full` | Non-consumable lifetime purchase |

Use StoreKit's localized product price. Annual introductory offers depend on product configuration and customer eligibility. Restore synchronizes with the App Store and reloads entitlements. Check availability, regional prices and offer configuration in App Store Connect before submitting.

[StoreKit](../Sources/Infrastructure/ProductInfrastructure.swift) · [Paywall](../Sources/Infrastructure/UpgradeAndInfoViews.swift)
