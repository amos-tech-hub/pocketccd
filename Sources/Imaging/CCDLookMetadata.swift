import Foundation

extension CCDLook {
    var shortName: String {
        switch self { case .amber: "A7"; case .party: "A8"; case .chrome: "C1"; case .night: "N2"
        case .negative: "N1"
        case .medium: "H1"
        case .glow: "P3"
        case .compact: "G1"
        case .portrait: "D2"
        case .street: "R1"
        case .fujiNeg: "F1"
        case .fujiReala: "F2"
        case .filmLook: "S1"
        case .cinema: "K1"
        case .instant: "I1"
        case .kodak645: "K2"
        case .nostalgic: "F3"
        case .leica: "L1"
        case .seagull: "4A"
        case .pocket4: "V4"
        case .kodakGold: "K3"
        case .mono: "M1"
        }
    }

    /// Asset catalog name for the de-branded camera body thumbnail shown in `LookSelector`.
    /// Adding `CameraBody<shortName>.imageset` to `Assets.xcassets` automatically upgrades
    /// the corresponding card from the stylized body render to the real product photo.
    var bodyAssetName: String {
        "CameraBody\(shortName)"
    }

    /// Short iconic model badge shown as a micro-tag on camera cards and HUD chips.
    /// Distinct from `shortName` so asset lookup (`CameraBody<shortName>`) and persisted
    /// metadata remain 100% backward-compatible.
    var badgeCode: String {
        switch self {
        case .amber: "A70"
        case .party: "IX8"
        case .chrome: "W1"
        case .night: "F30"
        case .negative: "T3"
        case .medium: "X2D"
        case .glow: "P3"
        case .compact: "G12"
        case .portrait: "5D"
        case .street: "GR3"
        case .fujiNeg: "X100"
        case .fujiReala: "RA"
        case .filmLook: "S9"
        case .cinema: "5219"
        case .instant: "600"
        case .kodak645: "645D"
        case .nostalgic: "GFX"
        case .leica: "M11"
        case .seagull: "4A"
        case .pocket4: "PK4"
        case .kodakGold: "G200"
        case .mono: "GRD"
        }
    }

    /// The two-word name a camera is remembered by. `shortName` stays the model
    /// code quoted in metadata, receipts and purchase rows; this is the word
    /// people say out loud ("shoot it on Party Flash"). Two words keep it
    /// inside one strip card at 6.8 pt.
    var personality: LocalizedStringResource {
        switch self {
        case .amber: "A70 Warm"
        case .party: "IX8 Flash"
        case .chrome: "W1 Cool"
        case .night: "F30 Night"
        case .negative: "T3 Color"
        case .medium: "X2D Natural"
        case .glow: "P3 Mist"
        case .compact: "G12 Snap"
        case .portrait: "5D Portrait"
        case .street: "GR3 Street"
        case .fujiNeg: "X100 Neg"
        case .fujiReala: "RA True"
        case .filmLook: "S9 Cine"
        case .cinema: "5219 Cine"
        case .instant: "600 Instant"
        case .kodak645: "645D Studio"
        case .nostalgic: "GFX Amber"
        case .leica: "M11 Classic"
        case .seagull: "4A Twin"
        case .pocket4: "Pocket 4"
        case .kodakGold: "Gold 200"

        case .mono: "GRD Mono"
        }
    }

    /// Short scenario hint shown beneath each camera body in `LookSelector` so
    /// users immediately know which calibrated body fits daylight, street,
    /// portrait, or night-flash scenes.
    var sceneHint: LocalizedStringResource {
        switch self {
        case .amber: "Daylight · Everyday"
        case .party: "Night · Direct Flash"
        case .chrome: "Daylight · Crisp Sky"
        case .night: "Low Light · Neon"
        case .negative: "Daylight · Classic Film"
        case .medium: "Portrait · Soft Tone"
        case .glow: "Backlight · Dreamy"
        case .compact: "Everyday · Snapshot"
        case .portrait: "Portrait · Warm Skin"
        case .street: "Street · Urban"
        case .fujiNeg: "Travel · Retro Color"
        case .fujiReala: "Daylight · True Color"
        case .filmLook: "Moody · Cool Film"
        case .cinema: "Night · Cinema Green"
        case .instant: "Casual · Instant Print"
        case .kodak645: "Portrait · Medium Format"
        case .nostalgic: "Golden Hour · Amber"
        case .leica: "Street · Deep Rich"
        case .seagull: "6×6 · Vintage Soft"
        case .pocket4: "Vlog · Clean Skin"
        case .kodakGold: "Sunny · Warm Film"
        case .mono: "Street · High Contrast"
        }
    }

    /// Five free starter cameras covering daily CCD, direct night flash, classic negative,
    /// urban street negative, and sunny gold film so users can feel real camera fidelity before unlocking all 22 bodies.
    var isFree: Bool {
        switch self {
        case .amber, .party, .fujiNeg, .street, .kodakGold: true
        default: false
        }
    }

    /// SF Symbol used by the in-app camera guide. Kept next to the body list so a
    /// new camera automatically gets a row without editing the guide view.
    var guideSymbol: String {
        switch self {
        case .amber: "sun.max.fill"
        case .party: "bolt.circle.fill"
        case .chrome: "snowflake"
        case .night: "moon.stars.fill"
        case .negative: "film.stack.fill"
        case .medium: "viewfinder.circle.fill"
        case .glow: "sparkles"
        case .compact: "camera.compact"
        case .portrait: "person.crop.circle.fill"
        case .street: "building.2.fill"
        case .fujiNeg: "film.fill"
        case .fujiReala: "photo.fill"
        case .filmLook: "camera.filters"
        case .cinema: "movieclapper.fill"
        case .instant: "photo.artframe"
        case .kodak645: "camera.metering.center.weighted"
        case .nostalgic: "sun.horizon.fill"
        case .leica: "camera.aperture"
        case .seagull: "square.grid.2x2"
        case .pocket4: "video.badge.waveform"
        case .kodakGold: "sun.and.horizon.fill"
        case .mono: "circle.lefthalf.filled"
        }
    }

    var characterCode: String {
        switch self { case .amber: "WARM"; case .party: "FLASH"; case .chrome: "COOL"; case .night: "NIGHT"
        case .negative: "FILM"
        case .medium: "MEDIUM"
        case .glow: "GLOW"
        case .compact: "CCD"
        case .portrait: "PORT"
        case .street: "STREET"
        case .fujiNeg: "CNEG"
        case .fujiReala: "REALA"
        case .filmLook: "FL2"
        case .cinema: "CINE"
        case .instant: "INST"
        case .kodak645: "K645"
        case .nostalgic: "NNEG"
        case .leica: "M11"
        case .seagull: "TLR"
        case .pocket4: "PK4"
        case .kodakGold: "G200"
        case .mono: "MONO"
        }
    }

    /// Functional one-liner for the camera's job. The strip now shows
    /// `personality` instead, so this is spoken by VoiceOver as the hint.
    /// Where this body belongs, in two words. The same information as
    /// `personality`, but phrased as a use case so a new user can pick a
    /// camera instead of reading four mood names.
    var sceneTag: LocalizedStringResource {
        switch self {
        case .amber: "Portrait · Street"
        case .party: "Party · Night"
        case .chrome: "Landscape · City"
        case .night: "Night · Rain"
        case .negative: "Street · Daylight"
        case .medium: "Portrait · Travel"
        case .glow: "Selfie · Daily"
        case .compact: "Daily · Daylight"
        case .portrait: "Portrait · Indoor"
        case .street: "Street · Urban"
        case .fujiNeg: "Film · Travel"
        case .fujiReala: "Travel · True"
        case .filmLook: "Mood · Blue"
        case .cinema: "Cinema · Teal"
        case .instant: "Vintage · Instant"
        case .kodak645: "Portrait · Medium"
        case .nostalgic: "Amber · Story"
        case .leica: "Street · Classic"
        case .seagull: "Vintage · 6×6"
        case .pocket4: "Vlog · Portrait"
        case .kodakGold: "Sunny · Travel"

        case .mono: "Street · Portrait"
        }
    }

    var stripCaption: String {
        switch self {
        case .amber: String(localized: "WARM FLASH")
        case .party: String(localized: "HARSH FLASH")
        case .chrome: String(localized: "SOFT DAY")
        case .night: String(localized: "NO FLASH")
        case .negative: String(localized: "COLOR FILM")
        case .medium: String(localized: "MEDIUM TONE")
        case .glow: String(localized: "SOFT GLOW")
        case .compact: String(localized: "CLASSIC CCD")
        case .portrait: String(localized: "SOFT PORTRAIT")
        case .street: String(localized: "STREET NEG")
        case .fujiNeg: String(localized: "CLASSIC NEG")
        case .fujiReala: String(localized: "REALA FILM")
        case .filmLook: String(localized: "FILM TEAL")
        case .cinema: String(localized: "CINEMA GREEN")
        case .instant: String(localized: "INSTANT FILM")
        case .kodak645: String(localized: "MEDIUM CCD")
        case .nostalgic: String(localized: "NOSTALGIC NEG")
        case .leica: String(localized: "CLASSIC M")
        case .seagull: String(localized: "TWIN LENS 4A")
        case .pocket4: String(localized: "POCKET 4 VLOG")
        case .kodakGold: String(localized: "GOLD 200 FILM")

        case .mono: String(localized: "MONOCHROME")
        }
    }

    var proofMark: String {
        switch self {
        case .amber: "A7 MEMORY PROOF"
        case .party: "A8 PARTY PROOF"
        case .chrome: "C1 DIGITAL PROOF"
        case .night: "N2 NIGHT PROOF"
        case .negative: "N1 NEGATIVE PROOF"
        case .medium: "H1 MEDIUM PROOF"
        case .glow: "P3 GLOW PROOF"
        case .compact: "G1 COMPACT PROOF"
        case .portrait: "D2 PORTRAIT PROOF"
        case .street: "R1 STREET PROOF"
        case .fujiNeg: "F1 CLASSIC NEG PROOF"
        case .fujiReala: "F2 REALA PROOF"
        case .filmLook: "S1 FILM TEAL PROOF"
        case .cinema: "K1 CINEMA PROOF"
        case .instant: "I1 INSTANT PROOF"
        case .kodak645: "K2 645 PROOF"
        case .nostalgic: "F3 NOSTALGIC PROOF"
        case .leica: "L1 CLASSIC M PROOF"
        case .seagull: "4A TWIN LENS PROOF"
        case .pocket4: "PK4 POCKET PROOF"
        case .kodakGold: "G200 GOLD PROOF"

        case .mono: "M1 SILVER PROOF"
        }
    }

    var accent: ColorToken {
        switch self {
        case .amber: .amber
        case .party: .red
        case .chrome: .blue
        case .night: .pink
        case .negative: .teal
        case .medium: .copper
        case .glow: .rose
        case .compact: .blue
        case .portrait: .rose
        case .street: .silver
        case .fujiNeg: .amber
        case .fujiReala: .copper
        case .filmLook: .blue
        case .cinema: .teal
        case .instant: .pink
        case .kodak645: .amber
        case .nostalgic: .copper
        case .leica: .red
        case .seagull: .amber
        case .pocket4: .blue
        case .kodakGold: .amber

        case .mono: .silver
        }
    }

    var summary: LocalizedStringResource {
        switch self {
        case .amber: "Warm sunlit skin and golden-hour nostalgia for everyday trips"
        case .party: "Crisp night flash, deep velvet shadows, and late-night party energy"
        case .chrome: "Cool, clear daylight blues with a fresh early-2000s pocket snap"
        case .night: "Moody streetlamps, quiet green shadows, no flash needed for night walks"
        case .negative: "Airy teal shadows and creamy highlights for cafés, streets, and sun"
        case .medium: "Silky light, effortless skin, and calm medium-format depth"
        case .glow: "Translucent glowing skin, dreamy soft light, and gentle morning mist"
        case .compact: "Bright, effortless portraits and clear blue skies straight from your pocket"
        case .portrait: "Soft rosy skin and gentle studio light made for close-up portraits"
        case .street: "Quiet, understated street contrast with clean greys and raw city mood"
        case .fujiNeg: "Punchy greens, warm sunlit highlights, and unmistakable 35mm film character"
        case .fujiReala: "True-to-life documentary color with honest skin and crisp daylight clarity"
        case .filmLook: "Clean daylight cinema — calm, airy, never greasy, made for cafés and coast"
        case .cinema: "Moody emerald shadows and subtle red glow for dusk and neon nights"
        case .instant: "Dreamy faded blacks and soft cream tones like an instant print in your hand"
        case .kodak645: "Creamy portrait skin, deep sky blues, and rich medium-format warmth"
        case .nostalgic: "Amber afternoon light, poetic shadows, and slow-living film warmth"
        case .leica: "Deep obsidian blacks, rich reds and blues, and unmistakable rangefinder presence"
        case .seagull: "Warm 6×6 vintage charm with soft matte shadows and gentle corner glow"
        case .pocket4: "Clean luminous skin, crisp azure skies, and effortless everyday clarity"
        case .kodakGold: "Sunny golden-hour warmth, glowing skin, and classic 35mm weekend memories"

        case .mono: "Timeless silver monochrome with clean highlights and soulful shadow detail"
        }
    }

}
