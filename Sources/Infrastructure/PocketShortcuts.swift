import AppIntents
import AVFoundation
import Foundation
import Observation

/// Bridges iOS Action Button, Lock Screen Shortcuts, Control Center, and Siri
/// launches directly into `CameraScreen` without breaking strict concurrency.
@MainActor
@Observable
final class ShortcutLaunchRouter {
    struct Request: Equatable {
        let id = UUID()
        let look: CCDLook?
        let isVideoMode: Bool?
        let videoQuality: CCDVideoQuality?
        let forceFlashOn: Bool
        let openRecipeStudio: Bool
        let eventBanner: String?
    }

    static let shared = ShortcutLaunchRouter()
    var pendingRequest: Request?

    private init() {}

    func trigger(
        look: CCDLook? = nil,
        isVideoMode: Bool? = nil,
        videoQuality: CCDVideoQuality? = nil,
        forceFlashOn: Bool = false,
        openRecipeStudio: Bool = false,
        eventBanner: String? = nil
    ) {
        pendingRequest = Request(
            look: look,
            isVideoMode: isVideoMode,
            videoQuality: videoQuality,
            forceFlashOn: forceFlashOn,
            openRecipeStudio: openRecipeStudio,
            eventBanner: eventBanner
        )
    }

    /// Handles Home Screen & Lock Screen widget launches (`aurel://camera` or `aurel://camera?look=G200`).
    @discardableResult
    func handleWidgetURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "aurel",
              url.host?.lowercased() == "camera" else { return false }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let lookToken = components?.queryItems?
            .first(where: { $0.name.lowercased() == "look" || $0.name.lowercased() == "body" })?
            .value
        let matched = lookToken.flatMap { Self.matchLook($0.lowercased()) }
        TelemetryService.send("widgetLaunched", parameters: [
            "look": matched?.badgeCode ?? "default"
        ])
        trigger(look: matched, isVideoMode: false)
        return true
    }

    /// Handles App Store Connect In-App Event deep links:
    /// - `aurel://event/cinema24` · `aurel://event/recipes` · `aurel://event/gold200`
    /// - `https://pocketccd.doublenine.work/event/cinema24` (or `?slug=...&body=...`)
    @discardableResult
    func handleEventURL(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased()
        let host = url.host?.lowercased()
        let pathParts = url.pathComponents
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased() }
            .filter { !$0.isEmpty && $0 != "index.html" }

        let isCustomEvent = (scheme == "aurel" || scheme == "pocketccd") && host == "event"
        let isWebEvent = (scheme == "https" || scheme == "http")
            && host == "pocketccd.doublenine.work"
            && (pathParts.first == "event" || pathParts.first == "events")
        guard isCustomEvent || isWebEvent else { return false }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let query = Dictionary(
            uniqueKeysWithValues: (components?.queryItems ?? []).compactMap { item -> (String, String)? in
                guard let value = item.value, !value.isEmpty else { return nil }
                return (item.name.lowercased(), value.lowercased())
            }
        )

        let slug: String = {
            if let q = query["slug"] ?? query["mode"] ?? query["tab"] { return q }
            if isCustomEvent { return pathParts.first ?? "" }
            return pathParts.dropFirst().first ?? ""
        }()
        let bodyToken = query["body"] ?? query["look"] ?? query["camera"] ?? slug

        TelemetryService.send("inAppEventOpened", parameters: ["slug": slug.isEmpty ? "default" : slug])

        if slug == "cinema24" || slug == "24p" || slug == "cine" || slug == "video" {
            trigger(isVideoMode: true, videoQuality: .cinema24, eventBanner: "24P CINE · 35mm Cinema")
            return true
        }
        if slug == "recipes" || slug == "recipe-drop" || slug == "fx" {
            trigger(isVideoMode: false, openRecipeStudio: true, eventBanner: "Aurel Film Recipes")
            return true
        }
        if let matchedLook = Self.matchLook(bodyToken) {
            trigger(
                look: matchedLook,
                isVideoMode: false,
                forceFlashOn: matchedLook == .party,
                eventBanner: "\(matchedLook.badgeCode) · \(String(localized: matchedLook.personality))"
            )
            return true
        }

        // Generic event landing: open live viewfinder cleanly with Gold 200 ready
        trigger(look: .kodakGold, isVideoMode: false, eventBanner: "Aurel · Real Film & Optics")
        return true
    }

    private static func matchLook(_ token: String) -> CCDLook? {
        let cleaned = token.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "")
        guard !cleaned.isEmpty else { return nil }
        if cleaned == "gold200" || cleaned == "g200" { return .kodakGold }
        for look in CCDLook.allCases {
            if look.rawValue.lowercased() == cleaned
                || look.badgeCode.lowercased() == cleaned
                || look.shortName.lowercased().replacingOccurrences(of: " ", with: "") == cleaned {
                return look
            }
        }
        return nil
    }

    func consume() -> Request? {
        defer { pendingRequest = nil }
        return pendingRequest
    }
}

enum PocketCameraShortcutOption: String, AppEnum {
    case lastUsed
    case a70WarmDaily
    case ix8PartyFlash
    case w1CrispCool
    case f30NightGreen
    case t3ColorFilm
    case x2MediumTone
    case p3SoftGlow
    case g12Classic
    case d2RosyPort
    case gr3StreetNeg
    case ncClassicNeg
    case raRealaFilm
    case fl2FilmTeal
    case gr4CineGreen
    case instant600
    case studio645
    case nostalgic
    case leicaM11
    case seagull4A
    case pocket4
    case kodakGold
    case bwSilverMono

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Camera Body"

    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .lastUsed: "Last Used Camera",
        .a70WarmDaily: "A70 · A70 Warm",
        .ix8PartyFlash: "IX8 · IX8 Flash",
        .w1CrispCool: "W1 · W1 Cool",
        .f30NightGreen: "F30 · F30 Night",
        .t3ColorFilm: "T3 · T3 Color",
        .x2MediumTone: "X2D · X2D Natural",
        .p3SoftGlow: "P3 · P3 Mist",
        .g12Classic: "G12 · G12 Snap",
        .d2RosyPort: "5D · 5D Portrait",
        .gr3StreetNeg: "GR3 · GR3 Street",
        .ncClassicNeg: "X100 · X100 Neg",
        .raRealaFilm: "RA · RA True",
        .fl2FilmTeal: "S9 · S9 Cine",
        .gr4CineGreen: "5219 · 5219 Cine",
        .instant600: "600 · 600 Instant",
        .studio645: "645D · 645D Studio",
        .nostalgic: "GFX · GFX Amber",
        .leicaM11: "M11 · M11 Classic",
        .seagull4A: "4A · 4A Twin",
        .pocket4: "PK4 · Pocket 4",
        .kodakGold: "G200 · Gold 200",
        .bwSilverMono: "GRD · GRD Mono",
    ]

    var ccdLook: CCDLook? {
        switch self {
        case .lastUsed: nil
        case .a70WarmDaily: .amber
        case .ix8PartyFlash: .party
        case .w1CrispCool: .chrome
        case .f30NightGreen: .night
        case .t3ColorFilm: .negative
        case .x2MediumTone: .medium
        case .p3SoftGlow: .glow
        case .g12Classic: .compact
        case .d2RosyPort: .portrait
        case .gr3StreetNeg: .street
        case .ncClassicNeg: .fujiNeg
        case .raRealaFilm: .fujiReala
        case .fl2FilmTeal: .filmLook
        case .gr4CineGreen: .cinema
        case .instant600: .instant
        case .studio645: .kodak645
        case .nostalgic: .nostalgic
        case .leicaM11: .leica
        case .seagull4A: .seagull
        case .pocket4: .pocket4
        case .kodakGold: .kodakGold
        case .bwSilverMono: .mono
        }
    }
}

struct OpenPocketCameraIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Aurel"
    static let description = IntentDescription(
        "Launch Aurel straight into the live viewfinder. Assign to the Action Button or Lock Screen."
    )
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Camera Body", default: .lastUsed)
    var camera: PocketCameraShortcutOption

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutLaunchRouter.shared.trigger(look: camera.ccdLook, isVideoMode: false, forceFlashOn: false)
        return .result()
    }
}

struct ShootDirectFlashIntent: AppIntent {
    static let title: LocalizedStringResource = "Shoot Direct Flash (IX8)"
    static let description = IntentDescription(
        "Open Aurel directly in IX8 Party Flash mode with direct flash ready."
    )
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutLaunchRouter.shared.trigger(look: .party, isVideoMode: false, forceFlashOn: true)
        return .result()
    }
}

struct RecordCCDVideoIntent: AppIntent {
    static let title: LocalizedStringResource = "Record 24P Cinema"
    static let description = IntentDescription(
        "Open Aurel straight into live 24fps 35mm cinema video mode."
    )
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutLaunchRouter.shared.trigger(look: nil, isVideoMode: true, forceFlashOn: false)
        return .result()
    }
}

struct PocketCCDShortcutsProvider: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .orange

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenPocketCameraIntent(),
            phrases: [
                "Open \(.applicationName)",
                "Shoot with \(.applicationName)",
                "Open camera in \(.applicationName)",
            ],
            shortTitle: "Open Camera",
            systemImageName: "camera.aperture"
        )
        AppShortcut(
            intent: ShootDirectFlashIntent(),
            phrases: [
                "Shoot direct flash in \(.applicationName)",
                "Party flash in \(.applicationName)",
            ],
            shortTitle: "Direct Flash",
            systemImageName: "bolt.circle.fill"
        )
        AppShortcut(
            intent: RecordCCDVideoIntent(),
            phrases: [
                "Record cinema video in \(.applicationName)",
                "Shoot 35mm video in \(.applicationName)",
            ],
            shortTitle: "24P Cinema",
            systemImageName: "video.fill"
        )
    }
}
