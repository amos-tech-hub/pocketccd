import CoreImage
import CoreImage.CIFilterBuiltins
import Observation
import SwiftUI
import UIKit
import Vision

/// Four iconic screen-fill hues for night-out front-camera selfies.
enum SelfieFillColor: String, CaseIterable, Identifiable, Sendable {
    case warm
    case cool
    case rose
    case violet

    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .warm: "WARM"
        case .cool: "COOL"
        case .rose: "ROSE"
        case .violet: "PARTY"
        }
    }

    var swiftUIColor: Color {
        switch self {
        case .warm: Color(red: 1.0, green: 0.90, blue: 0.72)
        case .cool: Color(red: 0.92, green: 0.96, blue: 1.0)
        case .rose: Color(red: 1.0, green: 0.80, blue: 0.88)
        case .violet: Color(red: 0.86, green: 0.78, blue: 1.0)
        }
    }
}

/// Shareable photo border templates designed for organic IG/TikTok discovery.
enum ShareFrameStyle: String, CaseIterable, Identifiable, Sendable {
    case gallery
    case galleryDark
    case recipeCard
    case polaroid
    case filmStrip
    case digicam
    case none

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .gallery: "Gallery White"
        case .galleryDark: "Gallery Dark"
        case .recipeCard: "Recipe Card"
        case .polaroid: "Instant"
        case .filmStrip: "35mm Film"
        case .digicam: "Digicam"
        case .none: "No Border"
        }
    }
}

/// Video quality presets for the real-time CCD & 35mm Cinema REC mode.
enum CCDVideoQuality: String, CaseIterable, Identifiable, Sendable {
    case hd1080
    case cinema24
    case lofi480

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hd1080: "1080P"
        case .cinema24: "24P CINE"
        case .lofi480: "480P DV"
        }
    }

    var targetHeight: Int {
        switch self {
        case .hd1080, .cinema24: 1080
        case .lofi480: 480
        }
    }

    var averageBitRate: Int {
        switch self {
        case .hd1080: 14_000_000
        case .cinema24: 18_000_000
        case .lofi480: 3_200_000
        }
    }

    var targetFrameRate: Int {
        switch self {
        case .cinema24: 24
        case .hd1080, .lofi480: 30
        }
    }

    /// Enables real-time 35mm physical halation, subtle silver grain, and 2.39:1 cinema matte.
    var appliesCinema35mm: Bool {
        self == .cinema24
    }

    var next: CCDVideoQuality {
        switch self {
        case .hd1080: .cinema24
        case .cinema24: .lofi480
        case .lofi480: .hd1080
        }
    }
}

/// Non-destructive, shareable camera recipe built on top of any Aurel body.
struct CustomRecipe: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var name: String
    var baseLookRaw: String
    /// -1.0 (cooler) ... +1.0 (warmer)
    var warmth: Double
    /// -1.0 (softer) ... +1.0 (punchier)
    var contrast: Double
    /// -1.0 (muted) ... +1.0 (richer)
    var saturation: Double
    /// 0.0 ... 1.0 extra highlight halation / dream glow
    var halation: Double
    /// 0.0 ... 1.0 extra organic sensor grain
    var grain: Double
    /// 0.0 ... 1.0 extra lens vignette
    var vignette: Double
    /// Subtle warm-coral edge light leak
    var lightLeak: Bool
    /// Subtle 4-point highlight starburst shimmer
    var starburst: Bool

    init(
        id: UUID = UUID(),
        name: String,
        baseLook: CCDLook,
        warmth: Double = 0,
        contrast: Double = 0,
        saturation: Double = 0,
        halation: Double = 0.25,
        grain: Double = 0.15,
        vignette: Double = 0.15,
        lightLeak: Bool = false,
        starburst: Bool = false
    ) {
        self.id = id
        self.name = name
        self.baseLookRaw = baseLook.rawValue
        self.warmth = warmth
        self.contrast = contrast
        self.saturation = saturation
        self.halation = halation
        self.grain = grain
        self.vignette = vignette
        self.lightLeak = lightLeak
        self.starburst = starburst
    }

    var baseLook: CCDLook {
        CCDLook(rawValue: baseLookRaw) ?? .amber
    }

    var isNeutral: Bool {
        abs(warmth) < 0.01 && abs(contrast) < 0.01 && abs(saturation) < 0.01
            && halation < 0.01 && grain < 0.01 && vignette < 0.01
            && !lightLeak && !starburst
    }

    static let presets: [CustomRecipe] = [
        CustomRecipe(
            name: "NYC Flash 04",
            baseLook: .party,
            warmth: 0.22,
            contrast: 0.18,
            saturation: 0.14,
            halation: 0.45,
            grain: 0.25,
            vignette: 0.28,
            lightLeak: false,
            starburst: true
        ),
        CustomRecipe(
            name: "Tokyo Dream",
            baseLook: .glow,
            warmth: -0.10,
            contrast: 0.06,
            saturation: 0.12,
            halation: 0.65,
            grain: 0.18,
            vignette: 0.15,
            lightLeak: true,
            starburst: true
        ),
        CustomRecipe(
            name: "Late Cine",
            baseLook: .negative,
            warmth: -0.15,
            contrast: 0.16,
            saturation: 0.10,
            halation: 0.35,
            grain: 0.32,
            vignette: 0.24,
            lightLeak: true,
            starburst: false
        ),
        CustomRecipe(
            name: "Golden 2003",
            baseLook: .amber,
            warmth: 0.34,
            contrast: 0.10,
            saturation: 0.18,
            halation: 0.40,
            grain: 0.18,
            vignette: 0.16,
            lightLeak: true,
            starburst: false
        ),
        CustomRecipe(
            name: "Silver Street",
            baseLook: .mono,
            warmth: 0.0,
            contrast: 0.32,
            saturation: 0.0,
            halation: 0.20,
            grain: 0.42,
            vignette: 0.30,
            lightLeak: false,
            starburst: false
        ),
        CustomRecipe(
            name: "Neon Night",
            baseLook: .night,
            warmth: -0.18,
            contrast: 0.22,
            saturation: 0.15,
            halation: 0.55,
            grain: 0.35,
            vignette: 0.25,
            lightLeak: false,
            starburst: true
        ),
        CustomRecipe(
            name: "Clean Magazine",
            baseLook: .medium,
            warmth: 0.08,
            contrast: 0.14,
            saturation: 0.08,
            halation: 0.18,
            grain: 0.10,
            vignette: 0.14,
            lightLeak: false,
            starburst: false
        ),
    ]
}

/// Core Image pass that layers Custom Recipe tweaks, Halation, Light Leak, and Starburst
/// cleanly on top of any CCDLook output (live preview, still capture, or video frames).
enum RecipeFXPipeline {
    static func apply(
        _ image: CIImage,
        recipe: CustomRecipe?,
        lightLeakOverride: Bool = false,
        starburstOverride: Bool = false
    ) -> CIImage {
        let extent = image.extent
        guard extent.width > 1, extent.height > 1 else { return image }

        let warmth = recipe?.warmth ?? 0
        let contrast = recipe?.contrast ?? 0
        let saturation = recipe?.saturation ?? 0
        let halation = recipe?.halation ?? 0
        let grain = recipe?.grain ?? 0
        let vignette = recipe?.vignette ?? 0
        let wantsLightLeak = (recipe?.lightLeak ?? false) || lightLeakOverride
        let wantsStarburst = (recipe?.starburst ?? false) || starburstOverride

        guard abs(warmth) >= 0.01 || abs(contrast) >= 0.01 || abs(saturation) >= 0.01
                || halation >= 0.01 || grain >= 0.01 || vignette >= 0.01
                || wantsLightLeak || wantsStarburst else {
            return image
        }

        var out = image

        // 1. Warmth shift (temperature)
        if abs(warmth) >= 0.01 {
            let temp = CIFilter.temperatureAndTint()
            temp.inputImage = out
            temp.neutral = CIVector(x: 6500, y: 0)
            temp.targetNeutral = CIVector(x: 6500 - warmth * 1450, y: warmth * 8)
            if let res = temp.outputImage { out = res.cropped(to: extent) }
        }

        // 2. Contrast & saturation
        if abs(contrast) >= 0.01 || abs(saturation) >= 0.01 {
            let controls = CIFilter.colorControls()
            controls.inputImage = out
            controls.contrast = Float(1.0 + contrast * 0.28)
            controls.saturation = Float(1.0 + saturation * 0.35)
            if let res = controls.outputImage { out = res.cropped(to: extent) }
        }

        // 3. Warm filmic halation / glow around specular highlights
        if halation >= 0.01 {
            let bloom = CIFilter.bloom()
            bloom.inputImage = out
            bloom.radius = Float(max(8, min(extent.width, extent.height) * 0.022 * (0.5 + halation)))
            bloom.intensity = Float(halation * 0.42)
            if let res = bloom.outputImage { out = res.cropped(to: extent) }
        }

        // 4. Subtle 4-point highlight starburst shimmer
        if wantsStarburst {
            let star = CIFilter.bloom()
            star.inputImage = out
            star.radius = Float(max(12, min(extent.width, extent.height) * 0.036))
            star.intensity = 0.28
            if let res = star.outputImage { out = res.cropped(to: extent) }
        }

        // 5. Extra organic grain
        if grain >= 0.01, let noise = CIFilter.randomGenerator().outputImage?.cropped(to: extent) {
            let mono = CIFilter.colorControls()
            mono.inputImage = noise
            mono.saturation = 0
            mono.contrast = 1.4
            if let grayNoise = mono.outputImage {
                let matrix = CIFilter.colorMatrix()
                matrix.inputImage = grayNoise
                let alpha = CGFloat(grain * 0.075)
                matrix.aVector = CIVector(x: 0, y: 0, z: 0, w: alpha)
                if let fadedNoise = matrix.outputImage {
                    let blend = CIFilter.softLightBlendMode()
                    blend.inputImage = fadedNoise
                    blend.backgroundImage = out
                    if let res = blend.outputImage { out = res.cropped(to: extent) }
                }
            }
        }

        // 6. Extra vignette
        if vignette >= 0.01 {
            let vig = CIFilter.vignette()
            vig.inputImage = out
            vig.intensity = Float(vignette * 1.15)
            vig.radius = Float(max(extent.width, extent.height) * 0.65)
            if let res = vig.outputImage { out = res.cropped(to: extent) }
        }

        // 7. Organic warm-amber edge light leak
        if wantsLightLeak {
            let grad = CIFilter.radialGradient()
            grad.center = CGPoint(x: extent.minX + extent.width * 0.06, y: extent.minY + extent.height * 0.62)
            grad.radius0 = Float(extent.width * 0.04)
            grad.radius1 = Float(extent.width * 0.56)
            grad.color0 = CIColor(red: 1.0, green: 0.42, blue: 0.14, alpha: 0.42)
            grad.color1 = CIColor(red: 1.0, green: 0.24, blue: 0.08, alpha: 0.0)
            if let leak = grad.outputImage?.cropped(to: extent) {
                let screen = CIFilter.screenBlendMode()
                screen.inputImage = leak
                screen.backgroundImage = out
                if let res = screen.outputImage { out = res.cropped(to: extent) }
            }
        }

        return out.cropped(to: extent)
    }

    static func apply(
        to uiImage: UIImage,
        recipe: CustomRecipe?,
        lightLeakOverride: Bool = false,
        starburstOverride: Bool = false,
        context: CIContext
    ) -> UIImage {
        guard let cg = uiImage.cgImage else { return uiImage }
        let input = CIImage(cgImage: cg)
        let output = apply(
            input,
            recipe: recipe,
            lightLeakOverride: lightLeakOverride,
            starburstOverride: starburstOverride
        )
        let isWideGamut = cg.colorSpace?.name == ImagingColorPipeline.displayP3.name
        guard output !== input,
              let rendered = ImagingColorPipeline.displayImage(output, using: context, wideGamut: isWideGamut) else {
            return uiImage
        }
        return UIImage(cgImage: rendered, scale: uiImage.scale, orientation: uiImage.imageOrientation)
    }
}

@MainActor
@Observable
final class CustomRecipeStore {
    static let shared = CustomRecipeStore()
    private static let storageKey = "pocketCCD.customRecipes.v1"
    private static let dismissedPresetsKey = "pocketCCD.dismissedPresetRecipes.v1"

    private(set) var recipes: [CustomRecipe] = []
    var activeRecipeID: UUID? = nil

    var activeRecipe: CustomRecipe? {
        guard let id = activeRecipeID else { return nil }
        return recipes.first(where: { $0.id == id })
    }

    private init() {
        load()
    }

    private func dismissedPresetNames() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: Self.dismissedPresetsKey) ?? [])
    }

    private func markPresetDismissed(_ name: String) {
        guard CustomRecipe.presets.contains(where: { $0.name == name }) else { return }
        var dismissed = dismissedPresetNames()
        if dismissed.insert(name).inserted {
            UserDefaults.standard.set(Array(dismissed), forKey: Self.dismissedPresetsKey)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           var decoded = try? JSONDecoder().decode([CustomRecipe].self, from: data) {
            // Seed any newly introduced curated presets on app updates, while
            // respecting presets the user explicitly deleted or renamed.
            let existingNames = Set(decoded.map(\.name))
            let dismissed = dismissedPresetNames()
            let missing = CustomRecipe.presets.filter {
                !existingNames.contains($0.name) && !dismissed.contains($0.name)
            }
            if !missing.isEmpty {
                decoded.append(contentsOf: missing)
                recipes = decoded
                save()
            } else {
                recipes = decoded
            }
        } else {
            recipes = CustomRecipe.presets
            save()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(recipes) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    func upsert(_ recipe: CustomRecipe) {
        if let index = recipes.firstIndex(where: { $0.id == recipe.id }) {
            let oldName = recipes[index].name
            if oldName != recipe.name {
                markPresetDismissed(oldName)
            }
            recipes[index] = recipe
        } else {
            recipes.insert(recipe, at: 0)
            TelemetryService.send("recipeCreated", parameters: ["baseLook": recipe.baseLook.shortName])
        }
        activeRecipeID = recipe.id
        save()
    }

    func delete(_ recipe: CustomRecipe) {
        markPresetDismissed(recipe.name)
        recipes.removeAll { $0.id == recipe.id }
        if activeRecipeID == recipe.id { activeRecipeID = nil }
        save()
    }

    nonisolated private static let maxRecipePayloadLength = 4096

    nonisolated static func shareURL(for recipe: CustomRecipe) -> URL? {
        guard let data = try? JSONEncoder().encode(recipe) else { return nil }
        let b64 = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        guard b64.count <= maxRecipePayloadLength else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "pocketccd.doublenine.work"
        components.path = "/r/"
        components.queryItems = [URLQueryItem(name: "d", value: b64)]
        return components.url
    }

    nonisolated static func decodeRecipeURL(_ url: URL) -> CustomRecipe? {
        let scheme = url.scheme?.lowercased()
        let host = url.host?.lowercased()
        let isCustomScheme = (scheme == "aurel" || scheme == "pocketccd") && host == "recipe"
        let isWebRecipeLink = (scheme == "https" || scheme == "http")
            && host == "pocketccd.doublenine.work"
            && (url.path == "/r" || url.path == "/r/" || url.path == "/r/index.html" || url.path == "/recipe.html")
        guard isCustomScheme || isWebRecipeLink,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let encoded = components.queryItems?.first(where: { $0.name == "d" })?.value,
              encoded.count <= maxRecipePayloadLength else {
            return nil
        }
        var b64 = encoded
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64.append("=") }
        guard let data = Data(base64Encoded: b64) else { return nil }
        return try? JSONDecoder().decode(CustomRecipe.self, from: data)
    }

    @discardableResult
    func importFromURL(_ url: URL) -> CustomRecipe? {
        guard let recipe = Self.decodeRecipeURL(url) else { return nil }
        return importRecipe(recipe)
    }

    func importRecipe(_ recipe: CustomRecipe) -> CustomRecipe {
        var decoded = recipe
        decoded.id = UUID()
        recipes.insert(decoded, at: 0)
        activeRecipeID = decoded.id
        save()
        TelemetryService.send("recipeImported", parameters: ["baseLook": decoded.baseLook.shortName])
        return decoded
    }
}

/// Renders a shareable museum-grade editorial Recipe Card with graded sample,
/// real optical EXIF telemetry, recipe parameters, and 1-tap `aurel://` QR code.
enum RecipeCardRenderer {
    static func render(
        recipe: CustomRecipe,
        sample: UIImage?,
        opticalReadout: String? = nil,
        date: Date = .now
    ) -> UIImage {
        let size = CGSize(width: 1080, height: 1440)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .automatic
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            // Editorial Warm Gallery Ivory paper (#F6F2EA)
            UIColor(red: 0.965, green: 0.949, blue: 0.918, alpha: 1).setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            let primaryInk = UIColor(red: 0.086, green: 0.086, blue: 0.078, alpha: 1)
            let mutedInk = UIColor(red: 0.43, green: 0.43, blue: 0.40, alpha: 1)
            let emberInk = UIColor(red: 0.85, green: 0.34, blue: 0.16, alpha: 1)

            // Top brand bar
            let headerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 21, weight: .bold),
                .foregroundColor: mutedInk,
                .kern: 2.2,
            ]
            NSString(string: "AUREL · FILM RECIPE CARD").draw(at: CGPoint(x: 56, y: 44), withAttributes: headerAttrs)

            let dateBadge = date.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits))
            let rightTopAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 20, weight: .semibold),
                .foregroundColor: emberInk,
                .kern: 1.4,
            ]
            let rightNS = NSString(string: opticalReadout ?? "\(dateBadge) · DISPLAY P3")
            let rightSz = rightNS.size(withAttributes: rightTopAttrs)
            rightNS.draw(at: CGPoint(x: size.width - 56 - rightSz.width, y: 44), withAttributes: rightTopAttrs)

            // Sample photo frame
            let photoRect = CGRect(x: 56, y: 96, width: 968, height: 840)
            UIColor(red: 0.92, green: 0.90, blue: 0.86, alpha: 1).setFill()
            cg.fill(photoRect)
            if let sample {
                let upright = sample.withOrientationBakedIn()
                let scale = max(photoRect.width / upright.size.width, photoRect.height / upright.size.height)
                let drawSize = CGSize(width: upright.size.width * scale, height: upright.size.height * scale)
                let drawRect = CGRect(
                    x: photoRect.midX - drawSize.width / 2,
                    y: photoRect.midY - drawSize.height / 2,
                    width: drawSize.width,
                    height: drawSize.height
                )
                cg.saveGState()
                cg.clip(to: photoRect)
                upright.draw(in: drawRect)
                cg.restoreGState()
            }
            UIColor(white: 0, alpha: 0.08).setStroke()
            cg.setLineWidth(2)
            cg.stroke(photoRect)

            // Signature ember dot + Recipe title
            emberInk.setFill()
            cg.fillEllipse(in: CGRect(x: 56, y: 988, width: 18, height: 18))

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 48, weight: .bold),
                .foregroundColor: primaryInk,
            ]
            NSString(string: recipe.name).draw(at: CGPoint(x: 86, y: 966), withAttributes: titleAttrs)

            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 21, weight: .semibold),
                .foregroundColor: mutedInk,
                .kern: 1.4,
            ]
            let fxTags = [
                recipe.lightLeak ? "LIGHT LEAK" : nil,
                recipe.starburst ? "STARBURST" : nil,
            ].compactMap { $0 }.joined(separator: " · ")
            let baseName = "\(recipe.baseLook.badgeCode) · \(String(localized: recipe.baseLook.personality))"
            let subtitle = fxTags.isEmpty
                ? "BODY: \(baseName.uppercased())"
                : "BODY: \(baseName.uppercased()) · \(fxTags)"
            NSString(string: subtitle).draw(at: CGPoint(x: 56, y: 1034), withAttributes: subAttrs)

            // Parameter readout
            let params = String(
                format: "WARM %+.0f%%   CON %+.0f%%   SAT %+.0f%%\nHALATION %.0f%%   GRAIN %.0f%%   VIG %.0f%%",
                recipe.warmth * 100, recipe.contrast * 100, recipe.saturation * 100,
                recipe.halation * 100, recipe.grain * 100, recipe.vignette * 100
            )
            let paramStyle = NSMutableParagraphStyle()
            paramStyle.lineSpacing = 14
            let paramAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 21, weight: .medium),
                .foregroundColor: primaryInk.withAlphaComponent(0.86),
                .paragraphStyle: paramStyle,
            ]
            NSString(string: params).draw(in: CGRect(x: 56, y: 1094, width: 700, height: 140), withAttributes: paramAttrs)

            // Crisp scannable QR code card for 1-tap recipe import
            if let url = CustomRecipeStore.shareURL(for: recipe),
               let qr = makeQRCode(url.absoluteString) {
                let cardRect = CGRect(x: 794, y: 1018, width: 230, height: 230)
                let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: 20)
                UIColor.white.setFill()
                cardPath.fill()
                UIColor(white: 0, alpha: 0.08).setStroke()
                cardPath.lineWidth = 2
                cardPath.stroke()
                qr.draw(in: cardRect.insetBy(dx: 16, dy: 16))
            }

            // Hairline divider + viral scan CTA
            UIColor(white: 0, alpha: 0.09).setFill()
            cg.fill(CGRect(x: 56, y: 1326, width: size.width - 112, height: 1.5))

            let footerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 19, weight: .bold),
                .foregroundColor: emberInk,
                .kern: 1.4,
            ]
            NSString(string: "SCAN QR IN AUREL TO SHOOT THIS EXACT LOOK").draw(at: CGPoint(x: 56, y: 1354), withAttributes: footerAttrs)
        }
    }

    private static func makeQRCode(_ string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let ctx = CCDLook.sharedRenderContext
        guard let cg = ctx.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// Renders Gallery, Instant, 35mm Film Strip, or Digicam share borders around any finished photo.
enum StylizedFrameRenderer {
    static func render(_ image: UIImage, style: ShareFrameStyle, camera: CCDLook, date: Date, recipeName: String? = nil, opticalReadout: String? = nil) -> UIImage {
        switch style {
        case .none:
            return image
        case .gallery:
            return renderGallery(image, camera: camera, date: date, recipeName: recipeName, opticalReadout: opticalReadout, isDark: false)
        case .galleryDark:
            return renderGallery(image, camera: camera, date: date, recipeName: recipeName, opticalReadout: opticalReadout, isDark: true)
        case .recipeCard:
            let cardRecipe = CustomRecipe(
                name: recipeName ?? "\(camera.badgeCode) · \(String(localized: camera.personality))",
                baseLook: camera,
                halation: 0.25,
                grain: 0.18,
                vignette: 0.12
            )
            return RecipeCardRenderer.render(
                recipe: cardRecipe,
                sample: image,
                opticalReadout: opticalReadout,
                date: date
            )
        case .digicam:
            return ShareBorderRenderer.render(image, camera: camera, date: date)
        case .polaroid:
            return renderPolaroid(image, camera: camera, date: date, recipeName: recipeName)
        case .filmStrip:
            return renderFilmStrip(image, camera: camera, date: date, recipeName: recipeName)
        }
    }

    /// Museum-grade Leica/Hasselblad-inspired gallery frame with clean bottom
    /// optical bar carrying `AUREL`, body signature dot, model name, and
    /// real EXIF optical telemetry (`24mm f/1.8 1/125s ISO 64`) + date readout.
    private static func renderGallery(_ image: UIImage, camera: CCDLook, date: Date, recipeName: String?, opticalReadout: String?, isDark: Bool) -> UIImage {
        let upright = image.withOrientationBakedIn()
        let imgW = upright.size.width
        let imgH = upright.size.height
        let sidePad = round(imgW * 0.045)
        let topPad = sidePad
        let bottomPad = round(imgW * 0.165)
        let canvas = CGSize(width: imgW + sidePad * 2, height: imgH + topPad + bottomPad)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .automatic
        return UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            let cg = ctx.cgContext
            let bgColor = isDark
                ? UIColor(red: 0.055, green: 0.058, blue: 0.052, alpha: 1)
                : UIColor(red: 0.985, green: 0.984, blue: 0.978, alpha: 1)
            bgColor.setFill()
            cg.fill(CGRect(origin: .zero, size: canvas))

            let photoRect = CGRect(x: sidePad, y: topPad, width: imgW, height: imgH)
            upright.draw(in: photoRect)
            (isDark ? UIColor(white: 1, alpha: 0.10) : UIColor(white: 0, alpha: 0.06)).setStroke()
            cg.setLineWidth(max(1.5, imgW * 0.0015))
            cg.stroke(photoRect)

            let primaryInk = isDark
                ? UIColor(red: 0.95, green: 0.945, blue: 0.92, alpha: 1)
                : UIColor(red: 0.09, green: 0.095, blue: 0.09, alpha: 1)
            let secondaryInk = isDark
                ? UIColor(red: 0.62, green: 0.63, blue: 0.60, alpha: 1)
                : UIColor(red: 0.45, green: 0.46, blue: 0.44, alpha: 1)
            let accentDot: UIColor = switch camera.accent {
            case .red: UIColor(red: 0.88, green: 0.22, blue: 0.20, alpha: 1)
            case .amber: UIColor(red: 0.92, green: 0.66, blue: 0.18, alpha: 1)
            case .copper: UIColor(red: 0.82, green: 0.56, blue: 0.30, alpha: 1)
            case .blue: UIColor(red: 0.28, green: 0.64, blue: 0.92, alpha: 1)
            case .teal: UIColor(red: 0.22, green: 0.72, blue: 0.62, alpha: 1)
            case .rose: UIColor(red: 0.88, green: 0.48, blue: 0.58, alpha: 1)
            case .pink: UIColor(red: 0.86, green: 0.40, blue: 0.62, alpha: 1)
            case .silver: UIColor(red: 0.60, green: 0.62, blue: 0.64, alpha: 1)
            }

            let barTop = topPad + imgH
            let midY = barTop + bottomPad * 0.50
            let titleSize = max(24, round(imgW * 0.028))
            let subSize = max(18, round(imgW * 0.019))

            // Signature dot + bold camera body model on left
            let dotSize = round(titleSize * 0.44)
            let dotRect = CGRect(x: sidePad, y: midY - titleSize * 0.62, width: dotSize, height: dotSize)
            accentDot.setFill()
            cg.fillEllipse(in: dotRect)

            let bodyTitle = (recipeName ?? "\(camera.badgeCode) · \(String(localized: camera.personality))").uppercased()
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: titleSize, weight: .bold),
                .foregroundColor: primaryInk,
                .kern: 1.4,
            ]
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: subSize, weight: .medium),
                .foregroundColor: secondaryInk,
                .kern: 1.6,
            ]
            NSAttributedString(string: bodyTitle, attributes: titleAttrs)
                .draw(at: CGPoint(x: sidePad + dotSize + round(titleSize * 0.36), y: midY - titleSize * 0.85))
            NSAttributedString(string: "AUREL · DISPLAY P3", attributes: subAttrs)
                .draw(at: CGPoint(x: sidePad, y: midY + titleSize * 0.22))

            // Right-aligned optical telemetry (EXIF when available) + date/format readout
            let dateStr = date.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits))
            let topRightText = opticalReadout ?? dateStr
            let bottomRightText = opticalReadout != nil ? "\(dateStr) · ZERO-ISP" : "ZERO-ISP · JPEG"
            let rightTop = NSAttributedString(string: topRightText, attributes: [
                .font: UIFont.monospacedSystemFont(ofSize: subSize * 1.05, weight: .semibold),
                .foregroundColor: primaryInk,
                .kern: 1.0,
            ])
            let rightBottom = NSAttributedString(string: bottomRightText, attributes: subAttrs)
            let rtSize = rightTop.size()
            let rbSize = rightBottom.size()
            rightTop.draw(at: CGPoint(x: canvas.width - sidePad - rtSize.width, y: midY - titleSize * 0.72))
            rightBottom.draw(at: CGPoint(x: canvas.width - sidePad - rbSize.width, y: midY + titleSize * 0.22))
        }
    }

    private static func renderPolaroid(_ image: UIImage, camera: CCDLook, date: Date, recipeName: String?) -> UIImage {
        let upright = image.withOrientationBakedIn()
        let imgW = upright.size.width
        let imgH = upright.size.height
        let sidePad = round(imgW * 0.065)
        let topPad = sidePad
        let bottomPad = round(imgW * 0.24)
        let canvas = CGSize(width: imgW + sidePad * 2, height: imgH + topPad + bottomPad)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            let cg = ctx.cgContext
            // Warm cream instant-film paper
            UIColor(red: 0.965, green: 0.955, blue: 0.93, alpha: 1).setFill()
            cg.fill(CGRect(origin: .zero, size: canvas))

            let photoRect = CGRect(x: sidePad, y: topPad, width: imgW, height: imgH)
            upright.draw(in: photoRect)
            UIColor(white: 0, alpha: 0.08).setStroke()
            cg.setLineWidth(max(2, imgW * 0.002))
            cg.stroke(photoRect)

            let caption = recipeName ?? "AUREL · \(camera.badgeCode)"
            let dateStr = date.formatted(.dateTime.day(.twoDigits).month(.abbreviated).year()).uppercased()
            let fontSize = max(24, round(imgW * 0.032))
            let leftAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: fontSize, weight: .bold),
                .foregroundColor: UIColor(red: 0.16, green: 0.16, blue: 0.15, alpha: 0.85),
                .kern: 1.6,
            ]
            let rightAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: fontSize * 0.85, weight: .semibold),
                .foregroundColor: UIColor(red: 0.42, green: 0.41, blue: 0.39, alpha: 0.85),
                .kern: 1.2,
            ]
            let y = topPad + imgH + (bottomPad - fontSize) * 0.48
            NSString(string: caption.uppercased()).draw(at: CGPoint(x: sidePad, y: y), withAttributes: leftAttrs)
            let dateNS = NSString(string: dateStr)
            let dSize = dateNS.size(withAttributes: rightAttrs)
            dateNS.draw(at: CGPoint(x: canvas.width - sidePad - dSize.width, y: y + fontSize * 0.08), withAttributes: rightAttrs)
        }
    }

    private static func renderFilmStrip(_ image: UIImage, camera: CCDLook, date: Date, recipeName: String?) -> UIImage {
        let upright = image.withOrientationBakedIn()
        let imgW = upright.size.width
        let imgH = upright.size.height
        let sidePad = round(imgW * 0.095)
        let topPad = round(imgW * 0.06)
        let bottomPad = round(imgW * 0.10)
        let canvas = CGSize(width: imgW + sidePad * 2, height: imgH + topPad + bottomPad)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            let cg = ctx.cgContext
            UIColor(red: 0.04, green: 0.04, blue: 0.04, alpha: 1).setFill()
            cg.fill(CGRect(origin: .zero, size: canvas))

            // Draw 35mm sprocket holes along left & right edges
            let holeW = sidePad * 0.46
            let holeH = holeW * 1.38
            let step = holeH * 1.9
            UIColor(red: 0.14, green: 0.14, blue: 0.13, alpha: 1).setFill()
            var y = topPad * 0.6
            while y + holeH < canvas.height - topPad * 0.4 {
                let leftHole = UIBezierPath(roundedRect: CGRect(x: (sidePad - holeW) * 0.5, y: y, width: holeW, height: holeH), cornerRadius: holeW * 0.22)
                let rightHole = UIBezierPath(roundedRect: CGRect(x: canvas.width - sidePad + (sidePad - holeW) * 0.5, y: y, width: holeW, height: holeH), cornerRadius: holeW * 0.22)
                leftHole.fill()
                rightHole.fill()
                y += step
            }

            let photoRect = CGRect(x: sidePad, y: topPad, width: imgW, height: imgH)
            upright.draw(in: photoRect)

            let fontSize = max(20, round(imgW * 0.025))
            let rebateAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: fontSize, weight: .bold),
                .foregroundColor: UIColor(red: 0.94, green: 0.68, blue: 0.24, alpha: 0.92),
                .kern: 1.8,
            ]
            let stamp = "AUREL · \(recipeName?.uppercased() ?? camera.badgeCode) · \(date.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year(.twoDigits)))"
            let ns = NSString(string: stamp)
            let sz = ns.size(withAttributes: rebateAttrs)
            ns.draw(at: CGPoint(x: (canvas.width - sz.width) * 0.5, y: topPad + imgH + (bottomPad - sz.height) * 0.5), withAttributes: rebateAttrs)
        }
    }
}

// MARK: - Iconic Optical Lenses (v1.4.0)

/// Mountable optical lenses & iconic film formats that pair with any of the
/// 22 calibrated camera bodies in both 60fps live preview and full-res capture.
enum OpticalLens: String, CaseIterable, Identifiable, Sendable {
    /// Enabled in v1.4.0 — exposes the 6-lens optical mount UI & pipeline.
    static let isReleaseEnabled = true

    case standard
    case bokeh
    case xpan
    case anamorphic
    case halfFrame
    case fisheye
    case swirly

    var id: Self { self }

    /// Compact pill code shown in the camera HUD.
    var badgeCode: String {
        switch self {
        case .standard:   "35MM"
        case .bokeh:      "F1.4"
        case .xpan:       "XPAN"
        case .anamorphic: "ANAM"
        case .halfFrame:  "HALF"
        case .fisheye:    "8MM"
        case .swirly:     "58MM"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .standard:   "35mm Standard"
        case .bokeh:      "f/1.4 Bokeh"
        case .xpan:       "XPan 65:24"
        case .anamorphic: "Anamorphic 1.33×"
        case .halfFrame:  "Half-Frame 17mm"
        case .fisheye:    "Fisheye 8mm"
        case .swirly:     "Helios 58mm"
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .standard:   "Native full-frame optics"
        case .bokeh:      "Creamy optical shallow depth"
        case .xpan:       "2.7:1 cinematic panoramic"
        case .anamorphic: "2.39:1 widescreen · blue flare"
        case .halfFrame:  "2-shot 35mm diptych story"
        case .fisheye:    "Circular 8mm street distortion"
        case .swirly:     "Vintage swirling outer bokeh"
        }
    }

    var symbolName: String {
        switch self {
        case .standard:   "camera.aperture"
        case .bokeh:      "f.cursive.circle"
        case .xpan:       "pano"
        case .anamorphic: "sparkles.tv"
        case .halfFrame:  "rectangle.split.2x1"
        case .fisheye:    "circle.dashed"
        case .swirly:     "hurricane"
        }
    }

    var isActive: Bool { self != .standard }
}

enum OpticalLensRenderer {
    /// Applies real-time 60fps optical lens physics & framing to the live
    /// viewfinder `CIImage` (preserving extended linear / Display P3 quality).
    nonisolated static func applyPreview(_ image: CIImage, lens: OpticalLens) -> CIImage {
        switch lens {
        case .standard, .halfFrame:
            return image
        case .bokeh:
            return applyFastAperturePreview(image)
        case .xpan:
            return applyLetterboxMask(image, targetAspect: 65.0 / 24.0)
        case .anamorphic:
            let flared = applyAnamorphicFlare(image)
            return applyLetterboxMask(flared, targetAspect: 2.39)
        case .fisheye:
            return applyFisheye(image)
        case .swirly:
            return applySwirlyBokeh(image)
        }
    }

    /// Applies full-resolution optical lens rendering and true panoramic /
    /// widescreen cropping to a finished still `UIImage` (preserving Display P3).
    nonisolated static func applyCapture(
        to image: UIImage,
        lens: OpticalLens,
        context: CIContext
    ) -> UIImage {
        guard lens != .standard, lens != .halfFrame else { return image }
        let sourceCSName = image.cgImage?.colorSpace?.name
        let isWideGamut = sourceCSName == CGColorSpace.displayP3
            || sourceCSName == CGColorSpace.extendedDisplayP3
            || sourceCSName == CGColorSpace.extendedSRGB
        let upright = uprightImage(image)
        guard let ci = CIImage(image: upright) else { return upright }

        let output: CIImage
        switch lens {
        case .standard, .halfFrame:
            return upright
        case .bokeh:
            output = applyOpticalDepthBokeh(ci, sourceCGImage: upright.cgImage, swirl: false)
        case .xpan:
            output = cropToAspect(ci, targetAspect: 65.0 / 24.0)
        case .anamorphic:
            output = cropToAspect(applyAnamorphicFlare(ci), targetAspect: 2.39)
        case .fisheye:
            output = cropToAspect(applyFisheye(ci), targetAspect: 1.0)
        case .swirly:
            output = applyOpticalDepthBokeh(ci, sourceCGImage: upright.cgImage, swirl: true)
        }
        guard let cg = ImagingColorPipeline.displayImage(output, using: context, wideGamut: isWideGamut) else {
            return upright
        }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }

    /// Stitches two vertical half-frame shots into a single authentic 35mm
    /// half-frame diptych with a darkroom black film septum divider.
    nonisolated static func stitchHalfFrame(left: UIImage, right: UIImage) -> UIImage {
        let lUp = uprightImage(left)
        let rUp = uprightImage(right)
        let targetFrameW: CGFloat = 1500
        let targetFrameH: CGFloat = 2250 // classic 2:3 vertical half-frame
        let outerPad: CGFloat = 44
        let septum: CGFloat = 34
        let canvasSize = CGSize(
            width: outerPad * 2 + targetFrameW * 2 + septum,
            height: outerPad * 2 + targetFrameH
        )

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .extended

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            UIColor(red: 0.04, green: 0.04, blue: 0.045, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let leftRect = CGRect(x: outerPad, y: outerPad, width: targetFrameW, height: targetFrameH)
            let rightRect = CGRect(x: outerPad + targetFrameW + septum, y: outerPad, width: targetFrameW, height: targetFrameH)
            drawAspectFill(lUp, in: leftRect, context: ctx.cgContext)
            drawAspectFill(rUp, in: rightRect, context: ctx.cgContext)
        }
    }

    // MARK: - Optical Shaders

    private nonisolated static func applyAnamorphicFlare(_ image: CIImage) -> CIImage {
        let extent = image.extent
        guard extent.width > 8, extent.height > 8 else { return image }

        // 1. Isolate luminous point lights (lamps, headlights, neon, chrome speculars > 0.625)
        let highlights = image
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 3.6, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 3.6, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 3.6, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: -2.25, y: -2.25, z: -2.25, w: 0)
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])

        // Normalize to (0, 0) so anisotropic horizontal squeeze/stretch stays pixel-aligned.
        let toOrigin = CGAffineTransform(translationX: -extent.minX, y: -extent.minY)
        let fromOrigin = CGAffineTransform(translationX: extent.minX, y: extent.minY)
        let preBlurRadius = max(1.4, extent.width * 0.0012)
        let baseHighlights = highlights
            .transformed(by: toOrigin)
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: preBlurRadius])
            .cropped(to: CGRect(origin: .zero, size: extent.size))

        // 2. Anisotropic horizontal squeeze -> Gaussian blur -> stretch-back.
        // Unlike CIMotionBlur, squeezing preserves peak energy of small 6px streetlamps
        // while rendering razor-thin, silky Panavision horizontal streaks at 60fps.
        let coreSX: CGFloat = 0.075
        let coreBlur = max(2.0, extent.width * 0.0022)
        let coreStreak = baseHighlights
            .transformed(by: CGAffineTransform(scaleX: coreSX, y: 1.0))
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: coreBlur])
            .transformed(by: CGAffineTransform(scaleX: 1.0 / coreSX, y: 1.0))
            .transformed(by: fromOrigin)
            .cropped(to: extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.42, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0.92, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1.48, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ])

        let wideSX: CGFloat = 0.025
        let wideBlur = max(2.6, extent.width * 0.0030)
        let wideStreak = baseHighlights
            .transformed(by: CGAffineTransform(scaleX: wideSX, y: 1.0))
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: wideBlur])
            .transformed(by: CGAffineTransform(scaleX: 1.0 / wideSX, y: 1.0))
            .transformed(by: fromOrigin)
            .cropped(to: extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.16, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0.64, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1.32, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ])

        let withCore = coreStreak
            .applyingFilter("CIAdditionCompositing", parameters: [
                kCIInputBackgroundImageKey: image
            ])
            .cropped(to: extent)

        return wideStreak
            .applyingFilter("CIAdditionCompositing", parameters: [
                kCIInputBackgroundImageKey: withCore
            ])
            .cropped(to: extent)
    }

    private nonisolated static func applyFisheye(_ image: CIImage) -> CIImage {
        let extent = image.extent
        let minSide = min(extent.width, extent.height)
        guard minSide > 8 else { return image }
        let center = CIVector(x: extent.midX, y: extent.midY)
        let distorted = image
            .clampedToExtent()
            .applyingFilter("CIBumpDistortion", parameters: [
                kCIInputCenterKey: center,
                kCIInputRadiusKey: minSide * 0.56,
                kCIInputScaleKey: 0.58
            ])
            .cropped(to: extent)

        // Authentic circular 8mm optical barrel matte
        let mask = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": center,
            "inputRadius0": minSide * 0.445,
            "inputRadius1": minSide * 0.485,
            "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 1),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 1)
        ])?.outputImage?.cropped(to: extent)
        let blackBg = CIImage(color: CIColor(red: 0.02, green: 0.02, blue: 0.022, alpha: 1)).cropped(to: extent)
        guard let mask else { return distorted }
        return distorted
            .applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: blackBg,
                kCIInputMaskImageKey: mask
            ])
            .cropped(to: extent)
    }

    private nonisolated static func applySwirlyBokeh(_ image: CIImage) -> CIImage {
        let extent = image.extent
        let minSide = min(extent.width, extent.height)
        guard minSide > 8 else { return image }
        let center = CIVector(x: extent.midX, y: extent.midY)
        let blurRadius = max(1.4, minSide * 0.0030)
        let bloomRadius = max(8.0, minSide * 0.014)
        let swirled = image
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blurRadius])
            .applyingFilter("CIBloom", parameters: [
                kCIInputRadiusKey: bloomRadius,
                kCIInputIntensityKey: 0.16
            ])
            .applyingFilter("CITwirlDistortion", parameters: [
                kCIInputCenterKey: center,
                kCIInputRadiusKey: minSide * 0.64,
                kCIInputAngleKey: 0.28
            ])
            .cropped(to: extent)

        // Center stays 100% tack-sharp; outer ring blooms into vintage Helios 44-2 swirl
        let mask = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": center,
            "inputRadius0": minSide * 0.30,
            "inputRadius1": minSide * 0.62,
            "inputColor0": CIColor(red: 0, green: 0, blue: 0, alpha: 1),
            "inputColor1": CIColor(red: 1, green: 1, blue: 1, alpha: 1)
        ])?.outputImage?.cropped(to: extent)
        guard let mask else { return image }
        let blended = swirled
            .applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask
            ])
            .cropped(to: extent)

        // Subtle vintage full-frame optical falloff for 3D center subject pop
        return blended
            .applyingFilter("CIVignetteEffect", parameters: [
                kCIInputCenterKey: center,
                kCIInputRadiusKey: minSide * 0.64,
                kCIInputIntensityKey: 0.22,
                "inputFalloff": 0.65
            ])
            .cropped(to: extent)
    }

    /// Lightweight 60fps viewfinder preview for `f/1.4 Bokeh` (gentle wide-aperture
    /// radial falloff + optical spotlight without blocking the 60fps render budget).
    private nonisolated static func applyFastAperturePreview(_ image: CIImage) -> CIImage {
        let extent = image.extent
        let minSide = min(extent.width, extent.height)
        guard minSide > 8 else { return image }
        let center = CIVector(x: extent.midX, y: extent.midY)
        let blurred = image.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(1.6, minSide * 0.0042)])
            .cropped(to: extent)
        guard let mask = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": center,
            "inputRadius0": minSide * 0.32,
            "inputRadius1": minSide * 0.72,
            "inputColor0": CIColor(red: 0, green: 0, blue: 0, alpha: 1),
            "inputColor1": CIColor(red: 0.78, green: 0.78, blue: 0.78, alpha: 1)
        ])?.outputImage?.cropped(to: extent) else { return image }
        return blurred
            .applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask
            ])
            .applyingFilter("CIVignetteEffect", parameters: [
                kCIInputCenterKey: center,
                kCIInputRadiusKey: minSide * 0.78,
                kCIInputIntensityKey: 0.16,
                "inputFalloff": 0.72
            ])
            .cropped(to: extent)
    }

    /// All-iPhone (Pro & Non-Pro, ProRAW & Multi-frame ISP, Front & Back)
    /// subject-guided optical depth bokeh using Vision's Neural foreground
    /// instance mask + `CIMaskedVariableBlur` progressive optical aperture blur
    /// + soft highlight bokeh-disc bloom (with optional vintage Helios swirl).
    private nonisolated static func applyOpticalDepthBokeh(
        _ image: CIImage,
        sourceCGImage: CGImage?,
        swirl: Bool
    ) -> CIImage {
        let extent = image.extent
        let minSide = min(extent.width, extent.height)
        guard minSide > 16 else { return image }

        // Extract foreground subject mask on Apple Neural Engine (works for
        // people, flowers, pets, coffee cups, and everyday objects on iOS 17+).
        guard let cg = sourceCGImage,
              let subjectMask = generateForegroundMask(from: cg, targetExtent: extent) else {
            return swirl ? applySwirlyBokeh(image) : applyFastAperturePreview(image)
        }

        let center = CIVector(x: extent.midX, y: extent.midY)
        let edgeBlurRadius = max(1.8, minSide * 0.0024)
        // Outward-only edge feathering: remap blurred subject mask so 100% of
        // the foreground interior clamps to 1.0 (0.0 background blur — hair,
        // ears, glasses, and subject contours stay tack-sharp) while feathering
        // smoothly strictly across the outer 1–6 px boundary.
        let blurredSubject = subjectMask.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: edgeBlurRadius])
            .cropped(to: extent)
        let outwardSubject = blurredSubject
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 2.05, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 2.05, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 2.05, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: -0.06, y: -0.06, z: -0.06, w: 0)
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])
        let featheredBg = outwardSubject
            .applyingFilter("CIColorInvert")
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])
            .cropped(to: extent)

        // Progressive optical depth ramp: background blur strengthens organically
        // toward the outer frame while keeping the immediate focus plane gentle.
        let depthRamp = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": center,
            "inputRadius0": minSide * 0.18,
            "inputRadius1": minSide * 0.78,
            "inputColor0": CIColor(red: 0.62, green: 0.62, blue: 0.62, alpha: 1),
            "inputColor1": CIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1)
        ])?.outputImage?.cropped(to: extent)

        let opticalMask = depthRamp.map { ramp in
            featheredBg.applyingFilter("CIMultiplyCompositing", parameters: [
                kCIInputBackgroundImageKey: ramp
            ]).cropped(to: extent)
        } ?? featheredBg

        // Halo-free background pre-fill (normalized convolution via 4x self-over
        // alpha doubling): extrudes pure background color ~25 px inside the subject
        // silhouette so dark jackets or bright fruit NEVER bleed ghost halos into
        // the blurred background wall.
        let maxBlurRadius = max(4.0, minSide * (swirl ? 0.0085 : 0.0115))
        let clearCanvas = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: extent)
        var bgPremul = image
            .applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: clearCanvas,
                kCIInputMaskImageKey: featheredBg
            ])
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: maxBlurRadius * 1.25])
            .cropped(to: extent)
        for _ in 0..<4 {
            bgPremul = bgPremul.composited(over: bgPremul)
        }
        let extrudedBg = bgPremul.composited(over: image).cropped(to: extent)
        let haloFreeBase = extrudedBg.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: image,
            kCIInputMaskImageKey: outwardSubject
        ]).cropped(to: extent)

        // 1. Progressive variable-radius optical bokeh blur (CIMaskedVariableBlur)
        var bgBokeh = haloFreeBase.clampedToExtent()
            .applyingFilter("CIMaskedVariableBlur", parameters: [
                "inputMask": opticalMask,
                kCIInputRadiusKey: maxBlurRadius
            ])
            .cropped(to: extent)

        // 2. Specular-only bokeh highlight orbs (strictly > 0.78 luminance so
        //    white paper and light walls stay crisp and haze-free while real
        //    lamps, glass glints, and sunlit speculars softly bloom).
        let specGain: CGFloat = 4.5
        let specBias: CGFloat = -0.78 * specGain
        let orbWeight: CGFloat = swirl ? 0.24 : 0.18
        let specularOrbs = bgBokeh
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: specGain, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: specGain, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: specGain, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: specBias, y: specBias, z: specBias, w: 0)
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(6.0, minSide * 0.010)])
            .cropped(to: extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: orbWeight, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: orbWeight, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: orbWeight, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
            ])
        let maskedOrbs = specularOrbs.applyingFilter("CIMultiplyCompositing", parameters: [
            kCIInputBackgroundImageKey: opticalMask
        ]).cropped(to: extent)
        bgBokeh = maskedOrbs.applyingFilter("CIScreenBlendMode", parameters: [
            kCIInputBackgroundImageKey: bgBokeh
        ]).cropped(to: extent)

        // 3. Optional vintage Helios 44-2 tangential swirl strictly on out-of-focus background
        if swirl {
            let swirledBg = bgBokeh.clampedToExtent()
                .applyingFilter("CITwirlDistortion", parameters: [
                    kCIInputCenterKey: center,
                    kCIInputRadiusKey: minSide * 0.66,
                    kCIInputAngleKey: 0.24
                ])
                .cropped(to: extent)
            bgBokeh = swirledBg.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: bgBokeh,
                kCIInputMaskImageKey: opticalMask
            ]).cropped(to: extent)
        }

        // Composite 100% tack-sharp foreground back over creamy optical bokeh
        let composited = bgBokeh.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: image,
            kCIInputMaskImageKey: featheredBg
        ]).cropped(to: extent)

        return composited
            .applyingFilter("CIVignetteEffect", parameters: [
                kCIInputCenterKey: center,
                kCIInputRadiusKey: minSide * 0.80,
                kCIInputIntensityKey: swirl ? 0.22 : 0.14,
                "inputFalloff": 0.72
            ])
            .cropped(to: extent)
    }

    private nonisolated static func generateForegroundMask(
        from cgImage: CGImage,
        targetExtent: CGRect
    ) -> CIImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first,
                  !observation.allInstances.isEmpty else { return nil }
            let maskBuffer = try observation.generateScaledMaskForImage(
                forInstances: observation.allInstances,
                from: handler
            )
            let rawMask = CIImage(cvPixelBuffer: maskBuffer)
            let sx = targetExtent.width / max(1, rawMask.extent.width)
            let sy = targetExtent.height / max(1, rawMask.extent.height)
            return rawMask
                .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                .transformed(by: CGAffineTransform(translationX: targetExtent.minX, y: targetExtent.minY))
                .cropped(to: targetExtent)
        } catch {
            return nil
        }
    }

    private nonisolated static func applyLetterboxMask(_ image: CIImage, targetAspect: CGFloat) -> CIImage {
        let extent = image.extent
        let cropH = min(extent.height, extent.width / targetAspect)
        let stripRect = CGRect(
            x: extent.minX,
            y: extent.midY - cropH * 0.5,
            width: extent.width,
            height: cropH
        ).integral
        let blackBg = CIImage(color: CIColor(red: 0.02, green: 0.02, blue: 0.022, alpha: 1)).cropped(to: extent)
        let strip = image.cropped(to: stripRect)
        return strip
            .applyingFilter("CISourceOverCompositing", parameters: [
                kCIInputBackgroundImageKey: blackBg
            ])
            .cropped(to: extent)
    }

    private nonisolated static func cropToAspect(_ image: CIImage, targetAspect: CGFloat) -> CIImage {
        let extent = image.extent
        let cropH = min(extent.height, extent.width / targetAspect)
        let stripRect = CGRect(
            x: extent.minX,
            y: extent.midY - cropH * 0.5,
            width: extent.width,
            height: cropH
        ).integral
        return image
            .cropped(to: stripRect)
            .transformed(by: CGAffineTransform(translationX: -stripRect.minX, y: -stripRect.minY))
    }

    private nonisolated static func uprightImage(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        fmt.preferredRange = .extended
        return UIGraphicsImageRenderer(size: image.size, format: fmt).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private nonisolated static func drawAspectFill(_ image: UIImage, in rect: CGRect, context: CGContext) {
        let imgW = max(1, image.size.width)
        let imgH = max(1, image.size.height)
        let scale = max(rect.width / imgW, rect.height / imgH)
        let drawW = imgW * scale
        let drawH = imgH * scale
        let drawRect = CGRect(
            x: rect.midX - drawW * 0.5,
            y: rect.midY - drawH * 0.5,
            width: drawW,
            height: drawH
        )
        context.saveGState()
        context.addPath(UIBezierPath(roundedRect: rect, cornerRadius: 10).cgPath)
        context.clip()
        image.draw(in: drawRect)
        context.restoreGState()
    }
}
