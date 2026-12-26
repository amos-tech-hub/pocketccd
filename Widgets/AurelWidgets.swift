import SwiftUI
import WidgetKit

// MARK: - Timeline Provider

private struct AurelWidgetEntry: TimelineEntry {
    let date: Date
}

private struct AurelStaticProvider: TimelineProvider {
    func placeholder(in context: Context) -> AurelWidgetEntry {
        AurelWidgetEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (AurelWidgetEntry) -> Void) {
        completion(AurelWidgetEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AurelWidgetEntry>) -> Void) {
        completion(Timeline(entries: [AurelWidgetEntry(date: .now)], policy: .never))
    }
}

// MARK: - Darkroom Palette

private enum AurelWidgetPalette {
    static let base = Color(red: 0.055, green: 0.048, blue: 0.045)
    static let card = Color(red: 0.115, green: 0.105, blue: 0.098)
    static let accent = Color(red: 0.94, green: 0.66, blue: 0.25)
    static let ember = Color(red: 0.88, green: 0.36, blue: 0.18)
    static let ink = Color(red: 0.96, green: 0.95, blue: 0.92)
    static let muted = Color(red: 0.62, green: 0.60, blue: 0.57)
}

private struct AurelDarkroomBackdrop: View {
    var body: some View {
        ZStack {
            AurelWidgetPalette.base
            RadialGradient(
                colors: [
                    AurelWidgetPalette.ember.opacity(0.28),
                    AurelWidgetPalette.accent.opacity(0.08),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 6,
                endRadius: 160
            )
        }
    }
}

private extension Image {
    /// Preserves realistic camera hardware detail under iOS 18+ Tinted Home Screen mode.
    @ViewBuilder
    func widgetFullColorCamera() -> some View {
        if #available(iOSApplicationExtension 18.0, *) {
            self.widgetAccentedRenderingMode(.fullColor)
        } else {
            self
        }
    }
}

// MARK: - Featured Camera Bodies (All 4 are Free-Tier Forever — Zero Paywall Friction)

private struct WidgetBodySlot: Identifiable {
    let id: String
    let code: String
    let assetName: String
    let titleZh: String
    let titleJa: String
    let titleEn: String
    let accent: Color

    var localizedTitle: String {
        let lang = Locale.preferredLanguages.first ?? "en"
        if lang.hasPrefix("zh") { return titleZh }
        if lang.hasPrefix("ja") { return titleJa }
        return titleEn
    }
}

private let featuredDeckBodies: [WidgetBodySlot] = [
    WidgetBodySlot(
        id: "G200", code: "G200", assetName: "CameraBodyK3",
        titleZh: "黄金 200", titleJa: "ゴールド 200", titleEn: "Gold 200",
        accent: Color(red: 0.94, green: 0.68, blue: 0.24)
    ),
    WidgetBodySlot(
        id: "X100", code: "X100", assetName: "CameraBodyF1",
        titleZh: "经典负片", titleJa: "クラシックネガ", titleEn: "Classic Neg",
        accent: Color(red: 0.34, green: 0.74, blue: 0.64)
    ),
    WidgetBodySlot(
        id: "GR3", code: "GR3", assetName: "CameraBodyR1",
        titleZh: "街头负片", titleJa: "GR3 ストリート", titleEn: "GR3 Street",
        accent: Color(red: 0.74, green: 0.76, blue: 0.78)
    ),
    WidgetBodySlot(
        id: "A70", code: "A70", assetName: "CameraBodyA7",
        titleZh: "暖调日常", titleJa: "A70 ウォーム", titleEn: "A70 Warm",
        accent: Color(red: 0.90, green: 0.42, blue: 0.24)
    ),
]

// MARK: - Unified Camera Deck Widget (Small + 4-Body Medium + Lock Screen)

struct AurelCameraDeckWidget: Widget {
    let kind = "AurelCameraDeckWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AurelStaticProvider()) { _ in
            AurelCameraDeckView()
        }
        .configurationDisplayName(isZh ? "Aurel 机身快门台" : (isJa ? "Aurel カメラデッキ" : "Aurel Camera Deck"))
        .description(isZh
            ? "在桌面摆放经典胶片机身，点击直接开拍。"
            : (isJa
                ? "ホーム画面にクラシックフィルム機を並べて、ワンタップで撮影。"
                : "Keep iconic 35mm film cameras on your Home Screen for one-tap shooting."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }

    private var isZh: Bool {
        Locale.preferredLanguages.first?.hasPrefix("zh") == true
    }

    private var isJa: Bool {
        Locale.preferredLanguages.first?.hasPrefix("ja") == true
    }
}

private struct AurelCameraDeckView: View {
    @Environment(\.widgetFamily) private var family

    private var isZh: Bool {
        Locale.preferredLanguages.first?.hasPrefix("zh") == true
    }

    private var isJa: Bool {
        Locale.preferredLanguages.first?.hasPrefix("ja") == true
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            lockScreenCircular
        case .systemSmall:
            smallHeroBody
        default:
            fourBodyMediumDeck
        }
    }

    private var lockScreenCircular: some View {
        ZStack {
            AccessoryWidgetBackground()
            Circle()
                .stroke(Color.primary.opacity(0.7), lineWidth: 1.5)
                .padding(5)
            Image(systemName: "camera.aperture")
                .font(.system(size: 22, weight: .semibold))
                .widgetAccentable()
        }
        .widgetURL(URL(string: "aurel://camera")!)
        .containerBackground(.clear, for: .widget)
    }

    /// 2x2 Home Screen Widget: WidgetKit only supports a single `.widgetURL`
    /// tap target on `.systemSmall`, so showcase the flagship G200 body cleanly.
    private var smallHeroBody: some View {
        let hero = featuredDeckBodies[0]
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("AUREL")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(AurelWidgetPalette.accent)
                Spacer()
                Text(hero.code)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(AurelWidgetPalette.muted)
            }

            Spacer(minLength: 4)

            ZStack {
                RadialGradient(
                    colors: [AurelWidgetPalette.accent.opacity(0.22), Color.clear],
                    center: .center,
                    startRadius: 4,
                    endRadius: 56
                )
                Image(hero.assetName)
                    .resizable()
                    .widgetFullColorCamera()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(height: 68)
                    .shadow(color: .black.opacity(0.55), radius: 8, y: 4)
            }

            Spacer(minLength: 4)

            VStack(alignment: .leading, spacing: 1) {
                Text(hero.localizedTitle)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(AurelWidgetPalette.ink)
                    .lineLimit(1)
                Text(isZh ? "点击直接开拍 · 35MM" : (isJa ? "タップして撮影 · 35MM" : "TAP TO SHOOT · 35MM"))
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(AurelWidgetPalette.muted)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .widgetURL(URL(string: "aurel://camera?look=\(hero.id)")!)
        .containerBackground(for: .widget) {
            AurelDarkroomBackdrop()
        }
    }

    /// 4x2 Home Screen Widget: 4 free-tier iconic real camera bodies with individual deep Links.
    private var fourBodyMediumDeck: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("AUREL · 35MM")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(AurelWidgetPalette.accent)
                Spacer()
                Text(isZh ? "点机身即拍" : (isJa ? "タップで即撮影" : "TAP TO SHOOT"))
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(AurelWidgetPalette.muted)
            }

            HStack(spacing: 8) {
                ForEach(featuredDeckBodies) { slot in
                    Link(destination: URL(string: "aurel://camera?look=\(slot.id)")!) {
                        VStack(spacing: 5) {
                            HStack {
                                Text(slot.code)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .tracking(0.5)
                                    .foregroundStyle(AurelWidgetPalette.muted)
                                Spacer(minLength: 0)
                                Circle()
                                    .fill(slot.accent)
                                    .frame(width: 5, height: 5)
                            }

                            ZStack {
                                RadialGradient(
                                    colors: [Color.white.opacity(0.12), Color.clear],
                                    center: .center,
                                    startRadius: 2,
                                    endRadius: 30
                                )
                                Image(slot.assetName)
                                    .resizable()
                                    .widgetFullColorCamera()
                                    .scaledToFit()
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .shadow(color: .black.opacity(0.5), radius: 5, y: 2)
                            }

                            Text(slot.localizedTitle)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AurelWidgetPalette.ink.opacity(0.92))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(AurelWidgetPalette.card.opacity(0.88))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 0.7)
                        )
                    }
                }
            }
        }
        .padding(13)
        .containerBackground(for: .widget) {
            AurelDarkroomBackdrop()
        }
    }
}

// MARK: - Bundle

@main
struct AurelWidgetsBundle: WidgetBundle {
    var body: some Widget {
        AurelCameraDeckWidget()
    }
}
