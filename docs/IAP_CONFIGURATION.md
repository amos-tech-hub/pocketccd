# Aurel 内购配置

本地版本 1.2.1（4）。A70、IX8、X100、GR3、G200 免费。其余 17 款共享 6 次全分辨率保存额度。有效年订阅或终身买断均解锁全机型、视频录制和配方工作室。

| 商品 ID | 类型 |
| --- | --- |
| `work.doublenine.pocketccd.yearly` | 自动续期年订阅 |
| `work.doublenine.pocketccd.full` | 非消耗型终身买断 |

商店地区决定实际显示价格。年订阅优惠以 StoreKit 返回的优惠和用户资格为准。恢复购买由 App Store 同步并重新读取权益。提审前需在 App Store Connect 核对两个商品的可售状态、地区价格及优惠配置。

[StoreKit](../Sources/Infrastructure/ProductInfrastructure.swift) · [Paywall](../Sources/Infrastructure/UpgradeAndInfoViews.swift)
