import CoreImage
import Foundation

extension CCDLook {
    /// `CIContext` owns expensive GPU/compiler caches and is safe to reuse
    /// across renders. Creating one per shutter press delayed every result.
    /// Contrast applied to luminance only. `CIColorControls` scales R, G and B
    /// independently, so on a warm flash frame the channel that starts lowest
    /// (blue, then green) is the one that dies. A color cube applies one gain to
    /// all three channels, preserving their ratios without the deprecated Core
    /// Image Kernel Language API.
    /// Built per strength and cached: the old static cube hard-coded 1.18, so
    /// `lumaContrast` was decorative and every A8 shadow stayed at that knee.
    private static let lumaCubeLock = NSLock()
    nonisolated(unsafe) private static var lumaCubeCache: [LumaGrade: Data] = [:]
    nonisolated(unsafe) private static var lumaCubeOrder: [LumaGrade] = []

    private struct LumaGrade: Hashable {
        let strength: Double
        let brightness: Double
        let minimumGain: Double
    }

    /// A bounded luminance trim preserves channel ratios and visible shadows.
    /// The default keeps the existing contrast curve for the other looks.
    /// `luminance` is **perceptual sRGB**, not linear: the pivot has to sit at
    /// the tone the eye reads as middle, not at the tone that is middle in
    /// light energy. The old 0.18 sat in linear space, where it is sRGB 0.46 -
    /// so everything the eye called "shadow" was multiplied down and clamped
    /// into black (a 23/255 shadow came out 0).
    static func lumaTarget(luminance: Double, strength: Double,
                           brightness: Double = 0, minimumGain: Double = 0) -> Double {
        let pivot = 0.46
        return min(max(pivot + (luminance - pivot) * strength + brightness,
                       luminance * minimumGain), 1)
    }

    static func lumaContrastCube(strength: Double, brightness: Double = 0,
                                         minimumGain: Double = 0) -> Data {
        let grade = LumaGrade(strength: strength, brightness: brightness, minimumGain: minimumGain)
        lumaCubeLock.lock()
        defer { lumaCubeLock.unlock() }
        if let cached = lumaCubeCache[grade] { return cached }

        // 64³ is required here too: the tone/skin ratios move measurably with
        // a 33³ grid. Keep the quality and cap the cache instead.
        let dimension = 64
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)

        for blueIndex in 0..<dimension {
            let blue = Float(blueIndex) / Float(dimension - 1)
            for greenIndex in 0..<dimension {
                let green = Float(greenIndex) / Float(dimension - 1)
                for redIndex in 0..<dimension {
                    let red = Float(redIndex) / Float(dimension - 1)
                    // Contrast in perceptual sRGB, then back to the linear
                    // working space the cube is sampled in.
                    let sr = linearToSRGB(red)
                    let sg = linearToSRGB(green)
                    let sb = linearToSRGB(blue)
                    let luminance = sr * 0.2126 + sg * 0.7152 + sb * 0.0722
                    let target = Float(lumaTarget(luminance: Double(luminance),
                                                 strength: strength, brightness: brightness, minimumGain: minimumGain))
                    let gain = luminance > 0.002 ? target / luminance : 1
                    values.append(srgbToLinear(min(max(sr * gain, 0), 1)))
                    values.append(srgbToLinear(min(max(sg * gain, 0), 1)))
                    values.append(srgbToLinear(min(max(sb * gain, 0), 1)))
                    values.append(1)
                }
            }
        }
        let data = values.withUnsafeBytes { Data($0) }
        lumaCubeCache[grade] = data
        lumaCubeOrder.append(grade)
        while lumaCubeCache.count > 4, let oldest = lumaCubeOrder.first {
            lumaCubeOrder.removeFirst()
            lumaCubeCache.removeValue(forKey: oldest)
        }
        return data
    }

    /// Flash-lit skin on this look measured R/G 1.9–2.1: the red channel runs
    /// out of headroom long before luminance does, so cheeks go orange and lips
    /// go fluorescent. The guard pulls saturated red toward its nearest
    /// neighbour, but only where red is already bright — the warm midtones that
    /// define the camera are left alone.
    /// How hard the red-highlight guard bites. Flash looks get the full
    /// correction; N2 stays gentle, because on a sodium street the red it would
    /// remove is the light itself, not skin.
    func redGuardStrength(flashed: Bool) -> Float {
        switch self {
        // Ambient skin needs a gentler correction across lit and shaded areas.
        // Keep the stronger correction for flash-lit highlights.
        case .amber: flashed ? 0.55 : 0.25
        case .party: flashed ? 0.65 : 0.55
        // C1 is already the cool body; a full guard took indoor skin down to
        // R/G 1.08, which reads grey rather than pale.
        case .chrome: 0.35
        case .night: 0.35
        case .negative: 0.30
        // X2D 100C ColorChecker measured Red #15 at (180,53,57); 0.30 redGuard crushed pure red to 123.
        case .medium: 0.15
        case .glow: 0.35
        case .compact, .portrait, .fujiReala, .kodak645: 0.20
        case .street, .fujiNeg, .filmLook, .cinema, .nostalgic: 0.25
        case .instant: 0.15
        case .leica: 0.10
        case .seagull: 0.20
        case .pocket4: 0.25
        case .kodakGold: 0.22

        case .mono: 0
        }
    }

    /// Most red a single pixel may lose. Without it, saturated scene light
    /// (street lamps, sunsets) desaturates as hard as skin does.
    private static let redGuardLimit: Float = 0.22

    nonisolated(unsafe) private static var redGuardCubes: [RedGuardGrade: Data] = [:]
    nonisolated(unsafe) private static var redGuardOrder: [RedGuardGrade] = []
    private struct RedGuardGrade: Hashable {
        let strength: Float
        let smoothHighlights: Bool
    }
    private static let redGuardLock = NSLock()

    /// Cube for one strength. Night gets a weaker guard so sodium light keeps
    /// its colour, while flash portraits keep the full correction.
    /// 64³ is required: the guard's knee is narrow enough that a 33³ grid
    /// shifted skin ratios outside their reviewed bands.
    static let redGuardDimension = 64

    /// Monotonic chroma compression: increasing red cannot turn a highlight grey.
    static func flashGuardedRed(red: Float, green: Float, blue: Float, strength: Float) -> Float {
        guard red > green, red > blue else { return red }
        let closest = max(green, blue) * 1.05
        let excess = max(0, red - closest)
        let knee = max(green, blue) * 0.30 + 0.02
        let compressed = excess / (1 + excess / knee)
        let gate = smoothstep(0.12, 0.30, blue / max(green, 0.02))
        return red - (excess - compressed) * min(max(strength, 0), 1) * gate
    }

    static func redGuardCube(strength: Float, smoothHighlights: Bool = false) -> Data {
        let grade = RedGuardGrade(strength: strength, smoothHighlights: smoothHighlights)
        redGuardLock.lock()
        defer { redGuardLock.unlock() }
        if let cached = redGuardCubes[grade] { return cached }

        let dimension = redGuardDimension
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)
        for blueIndex in 0..<dimension {
            let blue = Float(blueIndex) / Float(dimension - 1)
            for greenIndex in 0..<dimension {
                let green = Float(greenIndex) / Float(dimension - 1)
                for redIndex in 0..<dimension {
                    let red = Float(redIndex) / Float(dimension - 1)
                    var guardedRed = red
                    var guardedBlue = blue
                    if red > green, red > blue {
                        let closest = max(green, blue) * 1.05
                        let excess = max(0, red - closest)
                        // The cube runs in extended linear space, where midtone
                        // skin sits near 0.1–0.3. The old 0.30–0.65 gate meant
                        // only flash-bright faces were ever guarded; indoor and
                        // shadowed skin kept its red (measured R/G 2.3–2.7).
                        // The second gate keys on how red-dominant the pixel is,
                        // so a warm card (R/G ≈ 1.1) keeps its cast while skin
                        // (R/G ≈ 1.6–2) gets pulled.
                        let redness = red / max(green, 0.02)
                        // Skin keeps a real blue component (B/G ≈ 0.4–0.6);
                        // a sodium lamp is almost blue-free (B/G ≈ 0.1). The
                        // blue gate lets the guard work on faces without
                        // touching street light.
                        let skinGate = smoothstep(0.12, 0.30, blue / max(green, 0.02))
                        let pull = min(
                            excess * strength
                                * smoothstep(0.05, 0.18, red)
                                * smoothstep(1.30, 1.70, redness)
                                * skinGate,
                            redGuardLimit
                        )
                        guardedRed = smoothHighlights
                            ? flashGuardedRed(red: red, green: green, blue: blue, strength: strength)
                            : red - pull
                        // Compress chroma around green instead of subtracting
                        // red alone. Holding (R-G)/(G-B) preserves the warm hue;
                        // red-only removal rotated orange skin towards yellow.
                        if green > blue {
                            let chromaScale = (guardedRed - green) / max(red - green, 0.0001)
                            guardedBlue = green - (green - blue) * max(chromaScale, 0)
                        }
                    }
                    values.append(guardedRed)
                    values.append(green)
                    values.append(guardedBlue)
                    values.append(1)
                }
            }
        }
        let data = values.withUnsafeBytes { Data($0) }
        redGuardCubes[grade] = data
        redGuardOrder.append(grade)
        // Preview only needs the selected look's ambient + flash tables.
        // Keeping every look's 4 MB cube around cost ~48 MB; cap the cache.
        while redGuardCubes.count > 4, let oldest = redGuardOrder.first {
            redGuardOrder.removeFirst()
            redGuardCubes.removeValue(forKey: oldest)
        }
        return data
    }

    static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// Cyan-teal water sits between the sky and foliage gates: the sky gate
    /// needs blue to dominate green, the foliage gate needs green to dominate
    /// blue, and a lake at g ≈ b trips neither. Requiring blue over red keeps
    /// a green leaf out, and the g/b balance keeps a pure blue sky out.
    ///
    /// Internal rather than private so the selectivity of the gate is testable
    /// without rendering a frame through the whole grading chain.
    static func tealGate(red r: Float, green g: Float, blue b: Float, luma: Float) -> Float {
        smoothstep(0.03, 0.14, min(g, b) - r)
            * smoothstep(0.10, 0.22, b - r)
            * (1 - smoothstep(0.10, 0.28, abs(b - g)))
            * smoothstep(0.15, 0.55, luma)
    }

    /// Magenta (r ≈ b > g) is the complement of foliage and falls outside the
    /// warm gate, which requires green over blue. It is deliberately not
    /// luma-gated: mixed light leaves magenta in shadows, and the shadow
    /// weight at the call site already limits where it applies.
    static func magentaGate(red r: Float, green g: Float, blue b: Float) -> Float {
        smoothstep(0.02, 0.14, min(r, b) - g)
            * (1 - smoothstep(0.10, 0.28, abs(r - b)))
            * smoothstep(0.06, 0.20, max(r, max(g, b)) - min(r, min(g, b)))
    }

    /// Pixel-level skin selector used *only* inside a detected face mask.
    ///
    /// A radial ellipse around a Vision face box still covers dark hair, white
    /// teeth, collars and corners of background foliage; gating by skin chroma
    /// and a memory-luma window keeps those pixels untouched while admitting
    /// olive-green or violet-contaminated skin that drifted off the skin line.
    static func skinGate(red r: Float, green g: Float, blue b: Float, luma: Float) -> Float {
        let warmth = r - b
        let u = (g - b) / max(warmth, 0.0001)
        let spread = max(r, max(g, b)) - min(r, min(g, b))
        return smoothstep(0.05, 0.12, warmth)
            * smoothstep(-0.02, 0.04, r - g)
            * smoothstep(-0.42, -0.18, u)
            * (1 - smoothstep(0.88, 1.02, u))
            * (1 - smoothstep(0.48, 0.62, spread))
            * smoothstep(0.10, 0.20, luma)
            * (1 - smoothstep(0.82, 0.92, luma))
    }

    /// Pulls green/olive (`u > 0.56`, > 33.6°) or violet/magenta (`u < 0.30`,
    /// < 18°) casts on a face back to the healthy `[0.30, 0.56]` skin corridor
    /// at *exact* constant perceptual luminance `Y` and warmth span `R - B`.
    ///
    /// Holding `Y` invariant guarantees the feathered spatial face mask can
    /// never leave a brightness halo around the head, and the `[0.30, 0.56]`
    /// deadband leaves C1's cool porcelain and A7's warm peach skin untouched.
    static func skinCleansePixel(red sr: Float, green sg: Float, blue sb: Float) -> (Float, Float, Float) {
        let luma = 0.2126 * sr + 0.7152 * sg + 0.0722 * sb
        let gate = skinGate(red: sr, green: sg, blue: sb, luma: luma)
        guard gate > 0.0001 else { return (sr, sg, sb) }

        let c = sr - sb
        guard c > 0.0001 else { return (sr, sg, sb) }
        let u = (sg - sb) / c
        let uTarget: Float
        if u > 0.56 {
            uTarget = 0.56
        } else if u < 0.30 {
            uTarget = 0.30
        } else {
            return (sr, sg, sb)
        }

        let uOut = u + (uTarget - u) * gate
        let deltaG = (uOut - u) * c
        let shift = -0.7152 * deltaG
        return (
            min(max(sr + shift, 0), 1),
            min(max(sg + deltaG + shift, 0), 1),
            min(max(sb + shift, 0), 1)
        )
    }

    /// One shared 32³ unit-strength table (0.5 MB) for all bodies; per-look
    /// strength scales the spatial radial mask peak instead of duplicating cubes.
    private static let skinCleanseCube: Data = {
        let dimension = 32
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)
        for blueIdx in 0..<dimension {
            let srB = linearToSRGB(Float(blueIdx) / Float(dimension - 1))
            for greenIdx in 0..<dimension {
                let srG = linearToSRGB(Float(greenIdx) / Float(dimension - 1))
                for redIdx in 0..<dimension {
                    let srR = linearToSRGB(Float(redIdx) / Float(dimension - 1))
                    let (ro, go, bo) = skinCleansePixel(red: srR, green: srG, blue: srB)
                    values.append(srgbToLinear(ro))
                    values.append(srgbToLinear(go))
                    values.append(srgbToLinear(bo))
                    values.append(1)
                }
            }
        }
        return values.withUnsafeBytes { Data($0) }
    }()

    /// How strongly each body cleans out-of-corridor green/violet casts inside
    /// detected face boxes. N2 (tint +3 + emerald shadows) and C1 (cobalt darks)
    /// pull hardest; M1 is monochrome and skips face detection altogether.
    var faceSkinProtection: Float {
        switch self {
        case .night: 0.65
        case .chrome: 0.55
        case .negative: 0.50
        case .amber, .party, .medium, .glow: 0.45
        case .compact, .portrait, .kodak645: 0.35
        case .street, .fujiNeg, .fujiReala, .filmLook, .cinema, .nostalgic, .kodakGold: 0.20
        case .instant: 0.20
        case .leica, .seagull: 0.15
        case .pocket4: 0.30
        case .mono: 0.0
        }
    }

    func applyingFaceSkinProtection(_ image: CIImage, normalizedRects: [CGRect]) -> CIImage {
        let strength = CGFloat(faceSkinProtection)
        guard strength > 0, !normalizedRects.isEmpty else { return image }
        let extent = image.extent
        guard extent.width > 1, extent.height > 1 else { return image }

        let peakColor = CIColor(red: strength, green: strength, blue: strength, alpha: 1)
        let zeroColor = CIColor(red: 0, green: 0, blue: 0, alpha: 1)
        let mask: CIImage? = normalizedRects.reduce(nil) { combined, norm in
            let rect = CGRect(
                x: extent.minX + norm.minX * extent.width,
                y: extent.minY + norm.minY * extent.height,
                width: norm.width * extent.width,
                height: norm.height * extent.height
            ).intersection(extent)
            guard !rect.isEmpty else { return combined }
            let expanded = rect.insetBy(dx: -rect.width * 0.16, dy: -rect.height * 0.20)
                .intersection(extent)
            guard !expanded.isEmpty else { return combined }
            let radius = max(expanded.width, expanded.height) * 0.65
            guard let radial = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: expanded.midX, y: expanded.midY),
                "inputRadius0": radius * 0.45,
                "inputRadius1": radius,
                "inputColor0": peakColor,
                "inputColor1": zeroColor
            ])?.outputImage?.cropped(to: extent) else { return combined }
            guard let combined else { return radial }
            return radial.applyingFilter("CIMaximumCompositing", parameters: [
                kCIInputBackgroundImageKey: combined
            ]).cropped(to: extent)
        }
        guard let mask else { return image }

        let cleansed = image.applyingFilter("CIColorCube", parameters: [
            "inputCubeDimension": 32,
            "inputCubeData": Self.skinCleanseCube
        ])
        return cleansed.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: image,
            kCIInputMaskImageKey: mask
        ]).cropped(to: extent)
    }

    /// A7/A8's global saturation amplified already-warm skin into orange in
    /// the 1121 shop originals. Limit the extra saturation in warm midtones,
    /// while blue clothing, foliage and blue-free warm lights keep the recipe.
    private static let warmSaturationMask: Data = {
        let dimension = 32
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)
        for b in 0..<dimension { for g in 0..<dimension { for r in 0..<dimension {
            let red = Float(r) / Float(dimension - 1)
            let green = Float(g) / Float(dimension - 1)
            let blue = Float(b) / Float(dimension - 1)
            let ratio = red / max(green, 0.02)
            let blueRatio = blue / max(green, 0.02)
            let warm = smoothstep(1.02, 1.12, ratio)
                * smoothstep(0.10, 0.25, blueRatio)
                * (1 - smoothstep(0.95, 1.15, blueRatio))
                * smoothstep(0.025, 0.10, red)
            values.append(contentsOf: [warm, warm, warm, 1])
        } } }
        return values.withUnsafeBytes { Data($0) }
    }()

    static func warmSafeSaturation(_ image: CIImage, amount: Double) -> CIImage {
        let enriched = image.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: amount])
        guard amount > 1.04 else { return enriched }
        let restrained = image.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.04])
        let mask = image.applyingFilter("CIColorCube", parameters: [
            "inputCubeDimension": 32, "inputCubeData": warmSaturationMask
        ])
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [
                kCIInputRadiusKey: max(0.5, min(image.extent.width, image.extent.height) / 75)
            ])
            .cropped(to: image.extent)
        return restrained.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: enriched, kCIInputMaskImageKey: mask
        ]).cropped(to: image.extent)
    }

    /// One 33³ table for the whole pointwise tone stage. It is baked from the
    /// same CI filters the pipeline used to run on every frame — exposure,
    /// saturation/contrast/brightness, temperature, the tone curve, the
    /// luminance-contrast cube, the red guard and the first clamp — so the
    /// replacement is a cache of the existing maths, not a second
    /// implementation that can drift away from it.
    ///
    /// What is deliberately not in the table: the vignette, bloom, noise
    /// reduction, sharpening and grain. Those are spatial or seeded, and a
    /// pointwise table cannot represent them.
    static var halationScale: Double {
        let raw = UserDefaults.standard.object(forKey: "halationLevel") as? Int
        return (raw.flatMap(HalationLevel.init(rawValue:)) ?? .standard).scale
    }

    /// Daylight skies measured G/B 0.63 against the 0.72–0.85 a film sky
    /// holds: the blue survived the highlight roll-off and the cyan did not.
    /// This table lifts G and B together in the top of the curve, which turns
    /// the blue towards cyan without touching chroma elsewhere.
    nonisolated(unsafe) private static var skyTealData: Data?
    private static let skyTealLock = NSLock()

    private static func skyTealCube() -> Data {
        skyTealLock.lock()
        defer { skyTealLock.unlock() }
        if let skyTealData { return skyTealData }
        let dimension = 33
        func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
            let t = min(max((x - a) / (b - a), 0), 1)
            return t * t * (3 - 2 * t)
        }
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)
        for blue in 0..<dimension {
            for green in 0..<dimension {
                for red in 0..<dimension {
                    let r = Float(red) / Float(dimension - 1)
                    let g = Float(green) / Float(dimension - 1)
                    let b = Float(blue) / Float(dimension - 1)
                    let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    // Only blue-dominant pixels are sky. Without this gate the
                    // highlight lift also hit skin sheen and printed green
                    // patches on foreheads and cheeks.
                    let skyness = smoothstep(0.0, 0.08, b - r)
                    let lift = smoothstep(0.12, 0.35, luma) * 0.05 * skyness
                    values.append(r)
                    values.append(min(1, g + lift * 0.5))
                    values.append(min(1, b + lift))
                    values.append(1)
                }
            }
        }
        let data = values.withUnsafeBytes { Data($0) }
        skyTealData = data
        return data
    }

    nonisolated(unsafe) private static var toneCubes: [String: Data] = [:]
    private static let toneCubeLock = NSLock()

    private func toneCube() -> Data {
        Self.toneCubeLock.lock()
        defer { Self.toneCubeLock.unlock() }
        if let cached = Self.toneCubes[rawValue] { return cached }

        let dimension = 65
        var chain = CIImage(cgImage: Self.toneGrid(dimension: dimension))
            .applyingFilter("CIExposureAdjust", parameters: [
                kCIInputEVKey: exposureEV
            ])
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: saturation,
                kCIInputContrastKey: contrast,
                kCIInputBrightnessKey: brightness
            ])
            .applyingFilter("CIToneCurve", parameters: toneCurveParameters)
        chain = chain.applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: blackClamp, y: blackClamp, z: blackClamp, w: 0),
            "inputMaxComponents": CIVector(x: whiteClamp, y: whiteClamp, z: whiteClamp, w: 1)
        ])
        // Fold the local sky/highlight desaturation into the same table: a
        // separate runtime pass added a second trilinear sample and moved the
        // boundary skin tests by 0.1%, which is enough to fail them.
        chain = chain.applyingFilter("CIColorCube", parameters: [
            "inputCubeDimension": 33,
            "inputCubeData": Self.skyDesaturationCube()
        ])
        let data = Self.cubeData(from: chain, dimension: dimension)
        Self.toneCubes[rawValue] = data
        return data
    }

    /// Red-fastest, blue-slowest: the order `CIColorCube` reads and the same
    /// order the shoulder cube already used.
    ///
    /// The grid is written in the **linear** working space, because that is
    /// what `CIColorCube` samples: it linearises its input and indexes the
    /// table with the linear value. A grid written as sRGB-encoded values
    /// samples the wrong part of the table — the first attempt at this read
    /// the midtone card back 12% dark and the amber cast as neutral.
    private static let linearSpace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!

    private static func toneGrid(dimension: Int) -> CGImage {
        let width = dimension, height = dimension * dimension
        var pixels = [UInt16](repeating: 0, count: width * height * 4)
        func encoded(_ value: Double) -> UInt16 { UInt16((value * 65535).rounded()) }
        for blue in 0..<dimension {
            for green in 0..<dimension {
                for red in 0..<dimension {
                    let x = red, y = green + blue * dimension
                    let i = (y * width + x) * 4
                    pixels[i] = encoded(Double(red) / Double(dimension - 1))
                    pixels[i + 1] = encoded(Double(green) / Double(dimension - 1))
                    pixels[i + 2] = encoded(Double(blue) / Double(dimension - 1))
                    pixels[i + 3] = 65535
                }
            }
        }
        let data = pixels.withUnsafeBytes { Data($0) }
        let provider = CGDataProvider(data: data as CFData)!
        return CGImage(
            width: width, height: height, bitsPerComponent: 16, bitsPerPixel: 64,
            bytesPerRow: width * 8, space: linearSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
                .union(.byteOrder16Little),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
    }

    private static func cubeData(from image: CIImage, dimension: Int) -> Data {
        let width = dimension, height = dimension * dimension
        var pixels = [Float](repeating: 0, count: width * height * 4)
        renderContext.render(
            image, toBitmap: &pixels, rowBytes: width * 16,
            bounds: CGRect(x: 0, y: 0, width: width, height: height),
            format: .RGBAf, colorSpace: linearSpace
        )
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)
        for blue in 0..<dimension {
            for green in 0..<dimension {
                for red in 0..<dimension {
                    let x = red, y = green + blue * dimension
                    let i = (y * width + x) * 4
                    values.append(pixels[i])
                    values.append(pixels[i + 1])
                    values.append(pixels[i + 2])
                    values.append(1)
                }
            }
        }
        return values.withUnsafeBytes { Data($0) }
    }

    /// Local desaturation: the sky and the brightest highlights give up some
    /// saturation, everything else keeps its colour. A global `saturation`
    /// reduction was tried and rejected — it moved skin R/G with it and broke
    /// the sodium-lamp and C1-skin gates. This table keys on blue dominance
    /// (B > R, which no skin has) and on luminance, so a face cannot be
    /// touched.
    nonisolated(unsafe) private static var skyCube: Data?
    private static let skyCubeLock = NSLock()

    private static func skyDesaturationCube() -> Data {
        skyCubeLock.lock()
        defer { skyCubeLock.unlock() }
        if let skyCube { return skyCube }

        let dimension = 33
        func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
            let t = min(max((x - a) / (b - a), 0), 1)
            return t * t * (3 - 2 * t)
        }
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)
        for blue in 0..<dimension {
            for green in 0..<dimension {
                for red in 0..<dimension {
                    let r = Float(red) / Float(dimension - 1)
                    let g = Float(green) / Float(dimension - 1)
                    let b = Float(blue) / Float(dimension - 1)
                    let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    // Linear: a daylight sky sits around luma 0.10–0.35 with B
                    // well above R; skin at 0.27 has R above B and stays at 0.
                    let sky = smoothstep(0.03, 0.15, b - r) * smoothstep(0.08, 0.22, luma)
                    let highlight = smoothstep(0.55, 0.85, luma) * 0.25
                    let mask = min(max(sky, highlight), 1)
                    let keep: Float = 1 - 0.0 * mask
                    values.append(luma + (r - luma) * keep)
                    values.append(luma + (g - luma) * keep)
                    values.append(luma + (b - luma) * keep)
                    values.append(1)
                }
            }
        }
        let data = values.withUnsafeBytes { Data($0) }
        skyCube = data
        return data
    }

    /// Pre-warm static 3D color cubes for the active camera body (and default A7)
    /// to avoid first-frame hiccups without eagerly inflating all 18 bodies into RAM.
    static func prewarmCubes() {
        let activeLook = ShootingIdentity.look()
        let initialLooks: [CCDLook] = activeLook == .amber ? [.amber] : [activeLook, .amber]
        for look in initialLooks {
            if let spec = look.bundledLUT {
                _ = bundledLUTCube(for: spec, flashed: false)
            } else {
                _ = cameraCharacterCube(for: look, daylight: false)
            }
            _ = shoulderCube(
                white: look.whiteClamp,
                chromaRolloff: look.highlightChromaRolloff,
                skinProtection: look.skinToneProtection,
                shadowToeFloor: look.shadowToeFloor,
                aesthetic: look.filmAesthetic
            )
        }
        _ = skinCleanseCube
    }

    /// Warms the two red-guard tables for the look the camera is about to use.
    /// The cache keeps at most four entries, so switching bodies does not
    /// accumulate 4 MB cubes for every look.
    static func prewarmRedGuard(for look: CCDLook) {
        Task.detached(priority: .utility) {
            _ = redGuardCube(strength: Float(look.redGuardStrength(flashed: false)))
            _ = redGuardCube(strength: Float(look.redGuardStrength(flashed: true)),
                             smoothHighlights: look == .amber || look == .party)
        }
    }

    /// Per-camera perceptual 3D color grading cube (33³).
    ///
    /// Core Image runs in `extendedLinearSRGB`, where perceptual midtones sit near
    /// 0.18–0.21 rather than 0.50. Each grid point is therefore converted to sRGB,
    /// graded in perceptual space (luminance-preserving monotone S-curve, shadow/
    /// midtone/highlight split toning, and hue-selective remapping), and converted
    /// back to linear sRGB. This gives every camera body a distinct, authentic
    /// photographic signature matching its real-world prototype in a single GPU pass.
    private struct CharacterCubeKey: Hashable {
        let look: CCDLook
        let daylight: Bool
    }
    nonisolated(unsafe) private static var characterCubes: [CharacterCubeKey: Data] = [:]
    private static let characterCubeLock = NSLock()

    private static func linearToSRGB(_ x: Float) -> Float {
        let v = min(max(x, 0), 1)
        return v <= 0.0031308 ? 12.92 * v : 1.055 * powf(v, 1.0 / 2.4) - 0.055
    }

    private static func srgbToLinear(_ x: Float) -> Float {
        let v = min(max(x, 0), 1)
        return v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4)
    }

    /// Fritsch–Carlson monotone cubic spline evaluation on 5 sorted (x, y) knots.
    private static func evalMonotoneCurve(_ x: Float, knots: [(Float, Float)]) -> Float {
        let v = min(max(x, 0), 1)
        let n = knots.count
        var secants = [Float](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) {
            let dx = max(knots[i + 1].0 - knots[i].0, 1e-5)
            secants[i] = (knots[i + 1].1 - knots[i].1) / dx
        }
        var tangents = [Float](repeating: 0, count: n)
        tangents[0] = secants[0]
        tangents[n - 1] = secants[n - 2]
        for i in 1..<(n - 1) {
            if secants[i - 1] * secants[i] <= 0 {
                tangents[i] = 0
            } else {
                tangents[i] = 0.5 * (secants[i - 1] + secants[i])
            }
        }
        for i in 0..<(n - 1) {
            if abs(secants[i]) < 1e-6 {
                tangents[i] = 0
                tangents[i + 1] = 0
            } else {
                let a = tangents[i] / secants[i]
                let b = tangents[i + 1] / secants[i]
                let sumSq = a * a + b * b
                if sumSq > 9.0 {
                    let tau = 3.0 / sqrtf(sumSq)
                    tangents[i] = tau * a * secants[i]
                    tangents[i + 1] = tau * b * secants[i]
                }
            }
        }
        var seg = n - 2
        for i in 0..<(n - 1) {
            if v <= knots[i + 1].0 {
                seg = i
                break
            }
        }
        let x0 = knots[seg].0, x1 = knots[seg + 1].0
        let y0 = knots[seg].1, y1 = knots[seg + 1].1
        let h = max(x1 - x0, 1e-5)
        let t = min(max((v - x0) / h, 0), 1)
        let t2 = t * t, t3 = t2 * t
        let h00 = 2 * t3 - 3 * t2 + 1
        let h10 = t3 - 2 * t2 + t
        let h01 = -2 * t3 + 3 * t2
        let h11 = t3 - t2
        return min(max(h00 * y0 + h10 * h * tangents[seg] + h01 * y1 + h11 * h * tangents[seg + 1], 0), 1)
    }

    static func cameraCharacterCube(for look: CCDLook, daylight: Bool = false) -> Data {
        let key = CharacterCubeKey(look: look, daylight: daylight)
        characterCubeLock.lock()
        defer { characterCubeLock.unlock() }
        if let cached = characterCubes[key] { return cached }

        let dimension = 33
        // Data-calibrated perceptual sRGB S-curves: decisively pull down Apple Smart HDR's
        // over-lifted 0.20–0.40 shadow band (dropping dark clothing from ~82/255 into
        // real CCD/film velvety 32–50/255) while sculpting luminous midtones and highlights.
        let knots: [(Float, Float)]
        switch look {
        case .amber:
            // Canon PowerShot A70 / U2: open matte film toe (no dead <8 black at night), glowing skin midtones, sparkling highlights.
            knots = [(0.0, 0.045), (0.28, 0.21), (0.55, 0.59), (0.80, 0.88), (1.0, 0.995)]
        case .party:
            // Canon IXUS direct flash: punchy darks with shadow detail retained, hot specular flash core.
            // The 0.28 anchor sat at 0.155, which mapped the whole bottom fifth of
            // the input range into the floor: a 0–45% grey ramp came out 0/0/0 at
            // 5/10/20% input, and daylight frames clipped 5–38% of the frame to
            // pure black. 0.19 keeps the flash punch but restores the darks.
            knots = [(0.0, 0.018), (0.28, 0.155), (0.54, 0.62), (0.78, 0.90), (1.0, 0.995)]
        case .chrome:
            // Sony Cyber-shot: crisp high-contrast early CCD, clean darks, bright porcelain highlights.
            knots = [(0.0, 0.025), (0.28, 0.185), (0.54, 0.59), (0.78, 0.88), (1.0, 0.99)]
        case .night:
            // Fujifilm FinePix F30: lifted matte cinema night toe so sky & buildings retain detail, glowing streetlamps.
            knots = [(0.0, 0.048), (0.28, 0.195), (0.54, 0.53), (0.80, 0.86), (1.0, 0.99)]
        case .mono:
            // Ricoh GR Digital Moriyama high-contrast B&W: deep dramatic blacks, sparkling silver midtones.
            knots = [(0.0, 0.012), (0.28, 0.135), (0.52, 0.57), (0.76, 0.91), (1.0, 0.995)]
        case .negative:
            // Contax T3 + Portra 400: lifted velvety film toe (~42–46/255), clean open highlights (~240/255).
            knots = [(0.0, 0.068), (0.28, 0.22), (0.54, 0.56), (0.80, 0.86), (1.0, 0.99)]
        case .medium:
            // Calibrated to Hasselblad X2D 100C ISO 100 HNCS ColorChecker:
            // open 36/76 shadow detail, faithful 123 midtone, early silky highlight roll-off.
            knots = [(0.0, 0.024), (0.28, 0.235), (0.54, 0.555), (0.80, 0.840), (1.0, 0.985)]
        case .glow:
            if daylight {
                // Outdoor daylight variant. The 2026-11-26 re-shoot measured P3
                // sitting +6.4 L* over the peer median across nine daylight
                // scenes, consistently. These two anchors take ~6 L* out of the
                // 30–60 L* band while the 0.80 / 1.0 anchors keep the creamy
                // highlight the body is sold on.
                knots = [(0.0, 0.044), (0.28, 0.210), (0.54, 0.555), (0.80, 0.895), (1.0, 0.994)]
            } else {
                // Modern translucent portrait compact: airy lifted shadows, luminous skin midtones, creamy highlights.
                knots = [(0.0, 0.044), (0.28, 0.262), (0.54, 0.61), (0.80, 0.895), (1.0, 0.994)]
            }
        case .leica:
            // German rangefinder: deep authoritative blacks, sculpted luminous midtones, crisp highlight roll-off.
            knots = [(0.0, 0.008), (0.28, 0.165), (0.54, 0.555), (0.80, 0.875), (1.0, 0.992)]
        case .seagull:
            // Classic 6x6 twin-lens reflex: vintage matte shadows without lifting pure night skies into purple-gray haze.
            knots = [(0.0, 0.042), (0.28, 0.248), (0.54, 0.578), (0.80, 0.845), (1.0, 0.948)]
        case .pocket4:
            // 1-inch pocket gimbal cinema: bright open shadows, glowing porcelain-clean midtones, controlled HDR highlights.
            knots = [(0.0, 0.024), (0.28, 0.282), (0.54, 0.602), (0.80, 0.885), (1.0, 0.988)]
        case .compact, .portrait, .street, .fujiNeg, .fujiReala, .filmLook, .cinema, .instant, .kodak645, .nostalgic, .kodakGold:
            // Bundled 3D LUT bodies handle their tone curve inside `bundledLUTCube(for:)`.
            knots = [(0.0, 0.0), (0.28, 0.28), (0.54, 0.54), (0.80, 0.80), (1.0, 1.0)]
        }

        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)

        for blueIdx in 0..<dimension {
            let bLin = Float(blueIdx) / Float(dimension - 1)
            let sb0 = linearToSRGB(bLin)
            for greenIdx in 0..<dimension {
                let gLin = Float(greenIdx) / Float(dimension - 1)
                let sg0 = linearToSRGB(gLin)
                for redIdx in 0..<dimension {
                    let rLin = Float(redIdx) / Float(dimension - 1)
                    let sr0 = linearToSRGB(rLin)

                    // 1. Luminance-preserving perceptual S-curve with additive matte film toe.
                    // Never multiply near-black RGB by (floor / y0), which explodes shadow
                    // chroma 10x+ into neon purple/blue blotches. Blending the matte floor
                    // additively in the shadow toe preserves exact luminance y1 while keeping
                    // deep shadows clean neutral charcoal and midtones fully saturated.
                    let y0 = 0.2126 * sr0 + 0.7152 * sg0 + 0.0722 * sb0
                    let y1 = evalMonotoneCurve(y0, knots: knots)
                    let blackFloor = knots[0].1
                    let toeAdd = blackFloor * (1.0 - smoothstep(0.0, 0.35, y0))
                    var sr: Float
                    var sg: Float
                    var sb: Float
                    if y0 > 1e-4 {
                        let gain = min(max(0, y1 - toeAdd) / y0, 1.8)
                        sr = toeAdd + sr0 * gain
                        sg = toeAdd + sg0 * gain
                        sb = toeAdd + sb0 * gain
                    } else {
                        sr = y1
                        sg = y1
                        sb = y1
                    }

                    // Soft gamut preservation if gain pushes a channel past 1.0
                    let peak = max(sr, max(sg, sb))
                    if peak > 1.0 {
                        let excess = peak - 1.0
                        let mixT = min(excess / max(peak - y1, 1e-4), 1.0)
                        sr = min(1.0, sr + (y1 - sr) * mixT)
                        sg = min(1.0, sg + (y1 - sg) * mixT)
                        sb = min(1.0, sb + (y1 - sb) * mixT)
                    }

                    // 2. Per-camera split toning & chroma-gated hue remapping in sRGB.
                    // `colorGate` keeps neutral white walls and white clothing crisp and
                    // clean (no cheap yellow wash) while letting skin, foliage, skies,
                    // and fabrics take on rich, unmistakable film/CCD character.
                    // Gate shadowW on input y0 so pure black stays neutral matte charcoal.
                    let shadowW = (1.0 - smoothstep(0.08, 0.42, y1)) * smoothstep(0.01, 0.08, y0)
                    let midW = smoothstep(0.12, 0.45, y1) * (1.0 - smoothstep(0.58, 0.92, y1))
                    let highW = smoothstep(0.52, 0.92, y1) * (1.0 - smoothstep(0.95, 1.0, y1))

                    let chroma = max(sr, max(sg, sb)) - min(sr, min(sg, sb))
                    let colorGate = smoothstep(0.03, 0.14, chroma)
                    let skyGate = smoothstep(0.03, 0.18, sb - max(sr, sg)) * smoothstep(0.18, 0.55, y1)
                    let foliageGate = smoothstep(0.03, 0.16, sg - max(sr, sb))
                    let warmGate = smoothstep(0.04, 0.20, sr - sb) * smoothstep(0.01, 0.12, sg - sb)
                    // The two families the six-hue wheel leaves uncovered:
                    // cyan-teal (between sky and foliage) and magenta (opposite
                    // foliage, outside warm). Kept as gates so a look can clean
                    // one hue without touching the other five.
                    let teal = Self.tealGate(red: sr, green: sg, blue: sb, luma: y1)
                    let magenta = Self.magentaGate(red: sr, green: sg, blue: sb)

                    switch look {
                    case .amber:
                        // Canon PowerShot A70 / U2: clean neutral walls, warm sunlit-peach skin without yellow cast, restrained cyan-blue sky.
                        let warmSkin = (midW + highW * 0.72) * warmGate
                        sr += warmSkin * 0.022 + midW * 0.005 + shadowW * 0.004
                        sg += warmSkin * 0.014 + midW * 0.002
                        sb += -(warmSkin * 0.034 + midW * 0.009 + shadowW * 0.006)
                        // Restrained cyan-turquoise sky shift (avoids pushing blue sky -32° into green-cyan)
                        sg += skyGate * 0.044
                        sr -= skyGate * 0.014
                        // Gently warmed foliage
                        sr += foliageGate * 0.010
                        sg += foliageGate * 0.008
                        sb -= foliageGate * 0.008

                    case .party:
                        // Canon IXUS direct flash: hard shadow drop-off, crisp xenon white-warm core, punchy colors.
                        let desat = (1.0 - smoothstep(0.0, 0.26, y1)) * 0.45
                        sr = sr + (y1 - sr) * desat
                        sg = sg + (y1 - sg) * desat
                        sb = sb + (y1 - sb) * desat
                        sr += highW * colorGate * 0.020
                        sg += highW * colorGate * 0.010
                        // Slight turquoise sky retention if used outdoors
                        sg += skyGate * 0.032

                    case .chrome:
                        // Sony Cyber-shot W1: crisp contrast, cool cobalt-cyan shadows & porcelain highlights,
                        // with red-hue protection so pure reds stay punchy W1 red instead of drifting magenta.
                        let redGate = smoothstep(0.05, 0.22, sr - max(sg, sb))
                        sr += -(shadowW * 0.018 + highW * 0.008) + redGate * 0.028
                        sg += shadowW * 0.006 + highW * 0.004 + redGate * 0.014
                        sb += shadowW * 0.032 + highW * 0.018 - redGate * 0.044
                        // Mixed light leaves magenta in the darks; C1's identity
                        // is clean cobalt-cyan shadows, so pull the magenta axis
                        // back toward the shadow luma rather than flattening the
                        // whole frame's saturation.
                        let magentaShadow = magenta * shadowW * 0.10
                        sr = sr + (y1 - sr) * magentaShadow
                        sg = sg + (y1 - sg) * magentaShadow
                        sb = sb + (y1 - sb) * magentaShadow
                        // Punchy cobalt skies & crisp foliage
                        sb += skyGate * 0.034 + foliageGate * 0.014
                        sg += skyGate * 0.016

                    case .night:
                        // Fujifilm FinePix F30: cinema emerald/cyan-green locked to shadows so faces stay clean F30 neutral,
                        // plus rich amber-gold sodium streetlamps in highlights.
                        let nonWarmMid = midW * (1.0 - warmGate)
                        sr += -shadowW * 0.028 - nonWarmMid * 0.006 + highW * colorGate * 0.016
                        sg += shadowW * 0.036 + nonWarmMid * 0.008 + highW * colorGate * 0.008
                        sb += shadowW * 0.006 + nonWarmMid * 0.002 - highW * colorGate * 0.016
                        // Sodium streetlamps glow rich amber-gold
                        sr += warmGate * highW * 0.038
                        sg += warmGate * highW * 0.016
                        sb -= warmGate * highW * 0.032

                    case .negative:
                        // Contax T3 + Portra 400: clean neutral walls, warm-peach skin (not yellow),
                        // classic film cyan sky and cool emerald foliage.
                        let deepShadowDesat = (1.0 - smoothstep(0.0, 0.16, y1)) * 0.55
                        sr = sr + (y1 - sr) * deepShadowDesat
                        sg = sg + (y1 - sg) * deepShadowDesat
                        sb = sb + (y1 - sb) * deepShadowDesat
                        let skinWarm = (midW + highW * 0.72) * warmGate
                        sr += -shadowW * 0.003 + skinWarm * 0.022
                        sg += shadowW * 0.004 + skinWarm * 0.012
                        sb += shadowW * 0.002 - skinWarm * 0.034
                        // Portra-calibrated cool emerald foliage & cyan sky
                        sr -= foliageGate * 0.034
                        sg += foliageGate * 0.024 + skyGate * 0.056
                        sb += foliageGate * 0.042
                        // Lake water reads as cyan-teal (g ≈ b > r), which the
                        // sky and foliage gates both miss. Pull red out — the
                        // complement of cyan — instead of adding blue, which
                        // would violet the water and lift it off the scene.
                        sr -= teal * 0.022
                        sg += teal * 0.004
                        sb += teal * 0.008

                    case .medium:
                        // Calibrated to Hasselblad X2D 100C ISO 100 HNCS:
                        // neutral skin (-1.5°), warm restrained olive-moss foliage (-8.2°), crisp slightly cool sky (-4.1°), lush clean red (+1.8°).
                        let skinNatural = (midW + highW * 0.55) * warmGate
                        sr += -shadowW * 0.002 + skinNatural * 0.008
                        sg += skinNatural * 0.003
                        sb += shadowW * 0.006 - skinNatural * 0.004
                        // Real X2D foliage is restrained warm olive-moss (not cool cyan-green)
                        let foliageDesat = foliageGate * 0.14
                        sr = sr + (y1 - sr) * foliageDesat + foliageGate * 0.016
                        sg = sg + (y1 - sg) * foliageDesat - foliageGate * 0.004
                        sb = sb + (y1 - sb) * foliageDesat - foliageGate * 0.018
                        // Clean Nordic blue sky (-4° cyan-slate)
                        sr -= skyGate * 0.010
                        sg += skyGate * 0.008
                        sb += skyGate * 0.022

                    case .glow:
                        // Translucent clean portrait glow: luminous cool-rosy skin (lifts B with R/G
                        // to clear yellow dullness), fresh airy skies and clean daylight greens.
                        let luminousSkin = (midW + highW * 0.8) * warmGate
                        sr += luminousSkin * 0.014
                        sg += luminousSkin * 0.010
                        sb += luminousSkin * 0.022
                        // Fresh airy blue sky & clean bright foliage
                        sg += skyGate * 0.018 + foliageGate * 0.016
                        sb += skyGate * 0.026 + foliageGate * 0.008

                    case .mono:
                        // Ricoh GR Digital: pure neutral silver monochrome (tone curve already provides dramatic contrast).
                        let monoY = 0.2126 * sr + 0.7152 * sg + 0.0722 * sb
                        sr = monoY
                        sg = monoY
                        sb = monoY
                    case .leica:
                        // German rangefinder signature: velvety deep reds & cobalt blues, restrained olive greens, crisp cool shadows.
                        let redGate = smoothstep(0.05, 0.20, sr - max(sg, sb))
                        sr += redGate * 0.042 + highW * 0.006 - shadowW * 0.010
                        sg -= redGate * 0.012 + foliageGate * 0.024
                        sb += skyGate * 0.036 + shadowW * 0.012 - warmGate * 0.014
                        let shadowCalm = shadowW * 0.14
                        sr = sr + (y1 - sr) * shadowCalm
                        sg = sg + (y1 - sg) * shadowCalm
                        sb = sb + (y1 - sb) * shadowCalm

                    case .seagull:
                        // Classic 6x6 twin-lens vintage color: calm ALL deep shadows (including y0 < 0.08)
                        // so high-ISO night skies and dark fabrics never explode into purple-blue blotches.
                        let deepCalm = (1.0 - smoothstep(0.05, 0.35, y1)) * 0.80
                        sr = sr + (y1 - sr) * deepCalm
                        sg = sg + (y1 - sg) * deepCalm
                        sb = sb + (y1 - sb) * deepCalm
                        sr += highW * 0.066 + midW * colorGate * 0.032 + shadowW * 0.004
                        sg += highW * 0.042 + midW * colorGate * 0.018 + shadowW * 0.005
                        sb -= highW * 0.086 + midW * colorGate * 0.040 + shadowW * 0.008
                        sg += skyGate * 0.044
                        sb -= skyGate * 0.036

                    case .pocket4:
                        // 1-inch pocket gimbal cinema: luminous porcelain-peach skin, crisp cyan-azure sky, clean fresh foliage.
                        let cleanSkin = (midW + highW * 0.70) * warmGate
                        sr += cleanSkin * 0.048 + highW * 0.014
                        sg += cleanSkin * 0.032 + skyGate * 0.038 + foliageGate * 0.034
                        sb += cleanSkin * 0.022 + skyGate * 0.065 - foliageGate * 0.014
                        let cleanShadow = shadowW * 0.16
                        sr = sr + (y1 - sr) * cleanShadow
                        sg = sg + (y1 - sg) * cleanShadow
                        sb = sb + (y1 - sb) * cleanShadow

                    case .compact, .portrait, .street, .fujiNeg, .fujiReala, .filmLook, .cinema, .instant, .kodak645, .nostalgic, .kodakGold:
                        break
                    }

                    values.append(srgbToLinear(sr))
                    values.append(srgbToLinear(sg))
                    values.append(srgbToLinear(sb))
                    values.append(1)
                }
            }
        }
        let data = values.withUnsafeBytes { Data($0) }
        characterCubes[key] = data
        return data
    }

    /// Soft shoulder, built per look because every look has its own white point
    /// (A7 0.94, A8 0.93, C1 0.97, N2 0.95). A single global curve pushed flash
    /// skin past its red ceiling and lifted C1's white shirt above the reviewed
    /// 242 limit; compressing into each look's own white point avoids both.
    ///
    /// Below 75% of the white point the value is untouched. Above it, the slope
    /// eases to zero at the white point, so neon and window light roll off
    /// instead of stopping dead.
    nonisolated(unsafe) private static var shoulderCubes: [String: Data] = [:]
    nonisolated(unsafe) private static var shoulderCubeOrder: [String] = []
    private static let shoulderLock = NSLock()
    private static var maxCachedShoulderCubes: Int {
        DeviceMemoryTier.isConstrainedMemory ? 4 : 16
    }

    /// How strongly saturated highlights converge toward the look's white point
    /// inside the top 28% shoulder. Crisp CCD/flash bodies release more chroma
    /// so red clothes and bright skies do not posterise; film/glow bodies retain
    /// a creamy tint; N2 stays minimal so sodium streetlamps keep their amber core.
    /// Per-body skin-tone hue & luminance protection baked into the 3D shoulder LUT
    /// (zero extra GPU pass; keeps human skin clean & translucent under strong film LUTs).
    var skinToneProtection: Float {
        switch self {
        case .mono:
            0.0
        case .portrait, .leica, .medium, .kodakGold, .fujiNeg, .fujiReala, .party, .glow:
            0.85
        case .cinema, .night, .negative, .filmLook, .nostalgic, .amber, .street:
            0.65
        default:
            0.55
        }
    }

    /// Subtle perceptual-space (Display P3 / sRGB) filmic shadow toe floor baked
    /// into the 3D finishing cube. Keeps deep night shadows velvety (1.8%–2.8%)
    /// without crushing to dead 0% iron black or washing out to 10% grey.
    var shadowToeFloor: Float {
        switch self {
        case .leica, .street, .mono:
            0.018
        case .cinema, .night, .kodakGold, .fujiNeg, .party, .negative, .filmLook, .nostalgic:
            0.028
        default:
            0.022
        }
    }

    var highlightChromaRolloff: Float {
        switch self {
        case .medium: 0.38
        case .party: 0.36
        case .kodakGold: 0.34
        case .fujiNeg, .cinema, .filmLook, .nostalgic, .negative: 0.30
        case .chrome: 0.28
        case .leica, .kodak645, .street, .portrait, .amber, .glow: 0.24
        case .compact, .fujiReala, .seagull, .pocket4: 0.18
        case .instant: 0.14
        case .night: 0.10
        case .mono: 0.0
        }
    }

    /// Maps one linear-RGB triplet through the highlight shoulder while holding
    /// linear hue ratios constant and easing excess chroma toward `peakOut`.
    ///
    /// Applying the 1D shoulder curve to R, G and B independently twisted bright
    /// golden-orange toward lemon yellow and deep sky toward cyan whenever two
    /// channels entered the knee at different rates, and left single-channel
    /// primaries pinned as flat colour blobs. Scaling by `peakOut / peak` and
    /// interpolating straight toward `(peakOut, peakOut, peakOut)` keeps
    /// `(R - G) / (G - B)` invariant and restores tonal modulation inside hot
    /// primaries without ever crossing `white`.
    static func shoulderPixel(
        red r: Float,
        green g: Float,
        blue b: Float,
        white w: Float,
        chromaRolloff: Float
    ) -> (Float, Float, Float) {
        // Perceptual Display P3 / sRGB shoulder knee at 0.82 (top 18% bright highlights).
        let knee: Float = 0.82
        let peak = max(r, max(g, b))
        let u = peak / max(w, 0.0001)
        if u <= knee { return (r, g, b) }

        let delta = 1.0 - knee
        let t = min(max((u - knee) / delta, 0), 1)
        // g(t) = t * (1 + t - t^2) ensures g'(0) = 1 (C1 continuity at the knee)
        // and g'(1) = 0 (smooth horizontal roll-off at the white point).
        let gCurve = t * (1.0 + t - t * t)
        let peakOut = w * (knee + delta * gCurve)
        let scale = peakOut / max(peak, 0.0001)
        let r1 = r * scale
        let g1 = g * scale
        let b1 = b * scale

        guard chromaRolloff > 0 else { return (r1, g1, b1) }

        // Sunlit skin sits in a narrow r > g > b band with substantial blue
        // floor (unlike neon red/orange where b/r < 0.15). Damp chroma rolloff
        // there so bright foreheads stay peach-cream rather than chalky white.
        let span = r - b
        let greenPos = span > 0.02 ? (r - g) / span : 0
        let blueFloor = r > 0.05 ? b / r : 0
        let skinShield = smoothstep(0.04, 0.12, r - g)
            * smoothstep(0.02, 0.08, g - b)
            * smoothstep(0.35, 0.52, greenPos)
            * (1 - smoothstep(0.75, 0.90, greenPos))
            * smoothstep(0.22, 0.36, blueFloor)
        let desat = chromaRolloff * (t * t) * (1 - 0.60 * skinShield)
        // Highlight Purity: ease ONLY near-neutral highlight casts (clouds, white
        // walls, ceramic plates, paper cups where sat < 0.20) toward clean white,
        // so vivid golden sunsets & bright azure skies keep 100% of their color.
        let minC = min(r1, min(g1, b1))
        let hiSat = peakOut > 0.001 ? (peakOut - minC) / peakOut : 0
        let neutralHighlightMask = 1.0 - smoothstep(0.08, 0.22, hiSat)
        let purityDesat = 0.42 * smoothstep(0.84, 0.97, u) * neutralHighlightMask * (1.0 - 0.65 * skinShield)
        let totalDesat = min(0.80, desat + purityDesat * (1.0 - desat))

        return (
            r1 + (peakOut - r1) * totalDesat,
            g1 + (peakOut - g1) * totalDesat,
            b1 + (peakOut - b1) * totalDesat
        )
    }

    /// Leica/Fujifilm-style skin-tone hue & luminance protection:
    /// Preserves rich environmental film color (skies, foliage, neon, architecture) while
    /// keeping human skin tones (all ethnicities, hue 8°–44°, moderate saturation 0.10–0.62)
    /// free from muddy yellow-green or sunburned red shifts, with a subtle translucent glow.
    static func protectSkinTone(
        red r: Float,
        green g: Float,
        blue b: Float,
        strength: Float
    ) -> (Float, Float, Float) {
        guard strength > 0.001 else { return (r, g, b) }
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        guard maxC > 0.12, delta > 0.02 else { return (r, g, b) }

        let sat = delta / maxC
        // Compute hue in degrees [0, 360)
        var hue: Float
        if maxC == r {
            hue = 60.0 * (((g - b) / delta).truncatingRemainder(dividingBy: 6.0))
        } else if maxC == g {
            hue = 60.0 * (((b - r) / delta) + 2.0)
        } else {
            hue = 60.0 * (((r - g) / delta) + 4.0)
        }
        if hue < 0 { hue += 360.0 }

        // Signed hue around 0° (-180..+180) so pink/magenta cheek redness
        // (346°..360° -> -14°..0°) is smoothly included in the portrait skin band.
        let signedHue = hue > 180.0 ? hue - 360.0 : hue

        // Smooth skin-tone mask: signedHue -12°..46°, sat 0.08..0.66, val 0.14..0.96
        let hueMask = smoothstep(-12.0, 4.0, signedHue) * (1.0 - smoothstep(38.0, 48.0, signedHue))
        let satMask = smoothstep(0.08, 0.16, sat) * (1.0 - smoothstep(0.54, 0.68, sat))
        let valMask = smoothstep(0.14, 0.24, maxC) * (1.0 - smoothstep(0.88, 0.96, maxC))
        let weight = hueMask * satMask * valMask * strength
        guard weight > 0.001 else { return (r, g, b) }

        // 1. Portrait skin hue unification (Fuji/Kodak Portra style):
        //    - Pull muddy yellow-green skin (> 25°) gently back toward warm healthy peach (~21°)
        //    - Pull pinkish-magenta cheek blotches (< 15°, including -12°..0°) gently toward warm peach (~19°)
        var targetSignedHue = signedHue
        if signedHue > 25.0 {
            targetSignedHue = signedHue - (signedHue - 21.0) * 0.44 * weight
        } else if signedHue < 15.0 {
            targetSignedHue = signedHue + (19.0 - signedHue) * 0.42 * weight
        }
        let targetHue = targetSignedHue < 0 ? targetSignedHue + 360.0 : targetSignedHue

        // 2. Tame excess red/orange cheek saturation spikes under indoor overhead LEDs
        //    so skin stays even and creamy without flattening natural warmth.
        let excessSat = max(0, sat - 0.33)
        let targetSat = max(0, sat - excessSat * 0.28 * weight)

        // 3. Airy, luminous portrait skin lift (+4.6% peak in midtones) matching
        //    clean film portrait brightness without washing out natural shadow contour.
        let midtoneBell = smoothstep(0.18, 0.44, maxC) * (1.0 - smoothstep(0.74, 0.93, maxC))
        let targetVal = min(1.0, maxC + 0.046 * midtoneBell * weight)

        // Convert HSV back to RGB
        let c = targetVal * targetSat
        let hPrime = targetHue / 60.0
        let x = c * (1.0 - abs(hPrime.truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = targetVal - c
        let (r1, g1, b1): (Float, Float, Float)
        switch hPrime {
        case 0..<1: (r1, g1, b1) = (c, x, 0)
        case 1..<2: (r1, g1, b1) = (x, c, 0)
        case 2..<3: (r1, g1, b1) = (0, c, x)
        case 3..<4: (r1, g1, b1) = (0, x, c)
        case 4..<5: (r1, g1, b1) = (x, 0, c)
        default:    (r1, g1, b1) = (c, 0, x)
        }
        return (min(1, max(0, r1 + m)), min(1, max(0, g1 + m)), min(1, max(0, b1 + m)))
    }

    /// Smooth C1 filmic shadow toe in perceptual Display P3 / sRGB space:
    /// gently rescues dead-black shadows (0.00..0.14) into deep velvety film
    /// density without lifting midtones or washing blacks into grey.
    static func filmicShadowToe(
        red r: Float,
        green g: Float,
        blue b: Float,
        floor: Float
    ) -> (Float, Float, Float) {
        guard floor > 0.0001 else { return (r, g, b) }
        let knee: Float = 0.14
        func lift(_ x: Float) -> Float {
            guard x < knee else { return x }
            let t = 1.0 - max(0, x) / knee
            return x + floor * t * t
        }
        return (lift(r), lift(g), lift(b))
    }

    /// Subtractive Film Color Density & Anti-Jump Hue Convergence:
    /// Replaces garish digital RGB saturation spikes with calm, print-like film
    /// density — pulling neon greens toward olive/forest, harsh magentas toward
    /// brick terracotta, and electric blues toward airy cyan-cobalt while gently
    /// deepening luminance on rich midtone colors so busy scenes never "jump".
    static func applyFilmColorDensity(
        red r: Float,
        green g: Float,
        blue b: Float,
        strength: Float
    ) -> (Float, Float, Float) {
        guard strength > 0.001 else { return (r, g, b) }
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        guard maxC > 0.06, delta > 0.02 else { return (r, g, b) }

        let sat = delta / maxC
        var hue: Float
        if maxC == r {
            hue = 60.0 * (((g - b) / delta).truncatingRemainder(dividingBy: 6.0))
        } else if maxC == g {
            hue = 60.0 * (((b - r) / delta) + 2.0)
        } else {
            hue = 60.0 * (((r - g) / delta) + 4.0)
        }
        if hue < 0 { hue += 360.0 }

        var targetHue = hue
        var satScale: Float = 1.0

        // 1. Hue Convergence (tame plastic digital primaries; skip skin 12°–40°)
        //    Plastic neon-green foliage (78°–142°) -> calm forest/olive-emerald
        let greenMask = smoothstep(72.0, 92.0, hue) * (1.0 - smoothstep(138.0, 158.0, hue))
        if greenMask > 0.001 {
            // Pull harsh yellow-greens subtly toward calmer olive/pine and ease peak chroma
            let shift = (128.0 - hue) * 0.14 * greenMask * strength
            targetHue += shift
            satScale -= 0.14 * greenMask * strength * smoothstep(0.32, 0.65, sat)
        }
        //    Garish magenta-red (332°–360° & 0°–4°) -> rich brick/terracotta,
        //    leaving warm orange/terracotta (10°–35°) rich and alive.
        let redMagentaMask = smoothstep(330.0, 350.0, hue) + (1.0 - smoothstep(3.0, 9.0, hue))
        if redMagentaMask > 0.001 {
            let clampedMask = min(1.0, redMagentaMask)
            if hue >= 330.0 {
                targetHue = (targetHue + (365.0 - hue) * 0.16 * clampedMask * strength).truncatingRemainder(dividingBy: 360.0)
            } else if hue < 6.0 {
                targetHue += (6.0 - hue) * 0.20 * clampedMask * strength
            }
            satScale -= 0.06 * clampedMask * strength * smoothstep(0.50, 0.82, sat)
        }
        //    Electric violet-blue (224°–262°) -> clean cyan-cobalt sky
        let blueMask = smoothstep(220.0, 236.0, hue) * (1.0 - smoothstep(256.0, 272.0, hue))
        if blueMask > 0.001 {
            targetHue -= (hue - 216.0) * 0.16 * blueMask * strength
        }

        // 2. Soft Gamut Compression (Vibrance Rolloff): tame only >0.65 extreme neon spikes
        var targetSat = sat * satScale
        if targetSat > 0.65 {
            let excess = targetSat - 0.65
            targetSat = 0.65 + excess * (1.0 - 0.12 * strength)
        }

        // 3. Subtractive Film Density: gently deepen rich midtone chroma (-6.5% max)
        let midBell = smoothstep(0.16, 0.42, maxC) * (1.0 - smoothstep(0.78, 0.94, maxC))
        let chromaWeight = smoothstep(0.38, 0.78, sat)
        let targetVal = maxC * (1.0 - 0.065 * chromaWeight * midBell * strength)

        let c = targetVal * max(0, min(1, targetSat))
        let hPrime = (targetHue < 0 ? targetHue + 360.0 : targetHue) / 60.0
        let x = c * (1.0 - abs(hPrime.truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = targetVal - c
        let (r1, g1, b1): (Float, Float, Float)
        switch hPrime {
        case 0..<1: (r1, g1, b1) = (c, x, 0)
        case 1..<2: (r1, g1, b1) = (x, c, 0)
        case 2..<3: (r1, g1, b1) = (0, c, x)
        case 3..<4: (r1, g1, b1) = (0, x, c)
        case 4..<5: (r1, g1, b1) = (x, 0, c)
        default:    (r1, g1, b1) = (c, 0, x)
        }
        return (min(1, max(0, r1 + m)), min(1, max(0, g1 + m)), min(1, max(0, b1 + m)))
    }

    /// Per-camera cinematic Split-Toning & filmic contrast signature baked directly
    /// into the perceptual Display P3 finishing cube (zero extra GPU pass).
    struct FilmAestheticProfile: Equatable, Sendable {
        let shadowR: Float
        let shadowG: Float
        let shadowB: Float
        let highlightR: Float
        let highlightG: Float
        let highlightB: Float
        let filmContrast: Float
        let midtoneLift: Float
        let hueSignature: Float

        static let neutral = FilmAestheticProfile(
            shadowR: 0, shadowG: 0, shadowB: 0,
            highlightR: 0, highlightG: 0, highlightB: 0,
            filmContrast: 0.06, midtoneLift: 0, hueSignature: 0.5
        )
    }

    var filmAesthetic: FilmAestheticProfile {
        switch self {
        // --- 8 ICONIC FLAGSHIP BODIES ---
        case .fujiNeg:
            // X100 Neg: Japanese airy Classic Negative — signature emerald-cyan shadows + creamy apricot highlights
            FilmAestheticProfile(shadowR: -0.024, shadowG: 0.011, shadowB: 0.022,
                                 highlightR: 0.018, highlightG: 0.008, highlightB: -0.011,
                                 filmContrast: 0.15, midtoneLift: 0.024, hueSignature: 1.0)
        case .kodakGold:
            // Gold 200: Flagship golden-hour 35mm — crisp slate-blue shadows + luminous honey sunlight highlights
            FilmAestheticProfile(shadowR: -0.014, shadowG: 0.003, shadowB: 0.020,
                                 highlightR: 0.032, highlightG: 0.015, highlightB: -0.022,
                                 filmContrast: 0.13, midtoneLift: 0.022, hueSignature: 0.95)
        case .street:
            // GR3 Street: Ricoh GR3 Negative — bold architectural micro-contrast + silver-teal shadows
            FilmAestheticProfile(shadowR: -0.020, shadowG: 0.005, shadowB: 0.024,
                                 highlightR: 0.006, highlightG: 0.003, highlightB: -0.003,
                                 filmContrast: 0.19, midtoneLift: 0.010, hueSignature: 0.95)
        case .leica:
            // M11 Classic: sculptural German obsidian depth + luminous ivory highlights
            FilmAestheticProfile(shadowR: -0.008, shadowG: -0.005, shadowB: 0.006,
                                 highlightR: 0.011, highlightG: 0.004, highlightB: -0.005,
                                 filmContrast: 0.21, midtoneLift: -0.016, hueSignature: 0.78)
        case .medium:
            // X2D Natural: dimensional medium-format air + silky neutral-warm highlight roll-off
            FilmAestheticProfile(shadowR: -0.008, shadowG: 0.003, shadowB: 0.012,
                                 highlightR: 0.012, highlightG: 0.006, highlightB: -0.006,
                                 filmContrast: 0.12, midtoneLift: 0.024, hueSignature: 0.70)
        case .filmLook:
            // S9 Cine (250D Daylight Cinema): calm, airy, non-greasy Hollywood daylight movie still
            FilmAestheticProfile(shadowR: -0.018, shadowG: 0.007, shadowB: 0.022,
                                 highlightR: 0.012, highlightG: 0.006, highlightB: -0.006,
                                 filmContrast: 0.14, midtoneLift: 0.016, hueSignature: 0.95)
        case .pocket4:
            // Pocket 4: crisp, airy modern vlog & effortless everyday clarity (iPhone 5s / gimbal clean)
            FilmAestheticProfile(shadowR: -0.004, shadowG: 0.002, shadowB: 0.008,
                                 highlightR: 0.006, highlightG: 0.003, highlightB: -0.002,
                                 filmContrast: 0.07, midtoneLift: 0.024, hueSignature: 0.55)
        case .seagull:
            // 4A Twin (6x6 TLR): creamy matte warm vintage shadows + soft alabaster highlights
            FilmAestheticProfile(shadowR: 0.006, shadowG: 0.004, shadowB: -0.006,
                                 highlightR: 0.016, highlightG: 0.010, highlightB: -0.010,
                                 filmContrast: 0.07, midtoneLift: 0.018, hueSignature: 0.85)

        // --- 6 CLASSIC CCD BODIES ---
        case .amber:
            // A70 Warm: nostalgic 2003 compact CCD — warm sunlit midtones with gentle cool shadow balance
            FilmAestheticProfile(shadowR: -0.006, shadowG: 0.002, shadowB: 0.010,
                                 highlightR: 0.018, highlightG: 0.010, highlightB: -0.012,
                                 filmContrast: 0.09, midtoneLift: 0.016, hueSignature: 0.80)
        case .party:
            // IX8 Flash: direct-flash party CCD — punchy luminous skin + deep crisp night background
            FilmAestheticProfile(shadowR: -0.010, shadowG: -0.002, shadowB: 0.012,
                                 highlightR: 0.010, highlightG: 0.005, highlightB: -0.006,
                                 filmContrast: 0.13, midtoneLift: 0.010, hueSignature: 0.78)
        case .chrome:
            // W1 Cool: crisp early-digital cool daylight CCD — clean azure sky + silver neutrality
            FilmAestheticProfile(shadowR: -0.014, shadowG: 0.002, shadowB: 0.018,
                                 highlightR: -0.002, highlightG: 0.002, highlightB: 0.006,
                                 filmContrast: 0.11, midtoneLift: 0.014, hueSignature: 0.75)
        case .compact:
            // G12 Snap: bright flagship compact CCD — airy everyday clarity & clear daylight blues
            FilmAestheticProfile(shadowR: -0.008, shadowG: 0.002, shadowB: 0.012,
                                 highlightR: 0.008, highlightG: 0.004, highlightB: -0.004,
                                 filmContrast: 0.09, midtoneLift: 0.020, hueSignature: 0.72)
        case .glow:
            // P3 Mist: dreamy soft-focus portrait CCD — luminous peach-milk skin + soft misty highlight glow
            FilmAestheticProfile(shadowR: -0.004, shadowG: 0.003, shadowB: 0.010,
                                 highlightR: 0.012, highlightG: 0.007, highlightB: -0.004,
                                 filmContrast: 0.06, midtoneLift: 0.026, hueSignature: 0.65)
        case .night:
            // F30 Night: atmospheric high-ISO night CCD — emerald-cyan shadows + warm tungsten highlights
            FilmAestheticProfile(shadowR: -0.018, shadowG: 0.012, shadowB: 0.014,
                                 highlightR: 0.014, highlightG: 0.008, highlightB: -0.010,
                                 filmContrast: 0.10, midtoneLift: 0.006, hueSignature: 0.85)

        // --- 2 STUDIO & PORTRAIT BODIES ---
        case .portrait:
            // 5D Portrait: rosy classic full-frame portrait — luminous warm-rose skin + clean neutral backdrop
            FilmAestheticProfile(shadowR: -0.004, shadowG: -0.002, shadowB: 0.006,
                                 highlightR: 0.014, highlightG: 0.005, highlightB: -0.004,
                                 filmContrast: 0.08, midtoneLift: 0.022, hueSignature: 0.70)
        case .kodak645:
            // 645D Studio: Kodak CCD medium-format back — creamy studio skin + rich azure skies
            FilmAestheticProfile(shadowR: -0.008, shadowG: 0.001, shadowB: 0.012,
                                 highlightR: 0.011, highlightG: 0.006, highlightB: -0.005,
                                 filmContrast: 0.10, midtoneLift: 0.018, hueSignature: 0.75)

        // --- 4 FILM, 1 CINEMA, 1 INSTANT ---
        case .negative:
            // T3 Color: Contax T3 / 35mm point-and-shoot negative — airy cyan shadows + warm nostalgic pop
            FilmAestheticProfile(shadowR: -0.014, shadowG: 0.006, shadowB: 0.016,
                                 highlightR: 0.014, highlightG: 0.008, highlightB: -0.008,
                                 filmContrast: 0.11, midtoneLift: 0.016, hueSignature: 0.92)
        case .fujiReala:
            // RA True: documentary Reala Ace — faithful neutral whites + crisp natural tonal separation
            FilmAestheticProfile(shadowR: -0.006, shadowG: 0.003, shadowB: 0.008,
                                 highlightR: 0.004, highlightG: 0.003, highlightB: -0.002,
                                 filmContrast: 0.10, midtoneLift: 0.016, hueSignature: 0.70)
        case .nostalgic:
            // GFX Amber: Fujifilm Nostalgic Neg — warm amber-peach highlights + deep chocolate-teal shadows
            FilmAestheticProfile(shadowR: -0.008, shadowG: 0.004, shadowB: 0.012,
                                 highlightR: 0.020, highlightG: 0.009, highlightB: -0.012,
                                 filmContrast: 0.10, midtoneLift: 0.014, hueSignature: 0.88)
        case .mono:
            // GRD Mono: crisp silver-gelatin street monochrome — deep obsidian blacks + luminous highlights
            FilmAestheticProfile(shadowR: 0, shadowG: 0, shadowB: 0,
                                 highlightR: 0, highlightG: 0, highlightB: 0,
                                 filmContrast: 0.18, midtoneLift: 0.0, hueSignature: 0.0)
        case .cinema:
            // 5219 Cine: Vision3 500T -> 2383 Print — classic teal shadows + warm tungsten-gold highlights
            FilmAestheticProfile(shadowR: -0.024, shadowG: 0.009, shadowB: 0.022,
                                 highlightR: 0.020, highlightG: 0.011, highlightB: -0.014,
                                 filmContrast: 0.14, midtoneLift: -0.004, hueSignature: 1.0)
        case .instant:
            // 600 Instant: vintage Polaroid 600 — dreamy violet-cyan lifted shadows + creamy warm print highlights
            FilmAestheticProfile(shadowR: 0.004, shadowG: -0.002, shadowB: 0.018,
                                 highlightR: 0.014, highlightG: 0.009, highlightB: -0.008,
                                 filmContrast: 0.06, midtoneLift: 0.022, hueSignature: 0.82)
        }
    }

    /// Applies perceptual filmic S-curve contrast, midtone openness, and smooth
    /// Split-Toning (cool shadows / warm creamy highlights, tapering cleanly to
    /// pure white above 0.94 so clouds and white plates never stain).
    static func applySplitToneAndContrast(
        red r: Float,
        green g: Float,
        blue b: Float,
        profile: FilmAestheticProfile
    ) -> (Float, Float, Float) {
        let luma = r * 0.2126 + g * 0.7152 + b * 0.0722
        // 1. Filmic luminance S-curve + midtone openness (preserves hue ratios!)
        let pivot: Float = 0.48
        let sDelta = (luma - pivot) * profile.filmContrast * (1.0 - abs(luma - pivot) * 1.4)
        let midBell = smoothstep(0.08, 0.36, luma) * (1.0 - smoothstep(0.72, 0.95, luma))
        let targetLuma = min(1.0, max(0.0, luma + sDelta + profile.midtoneLift * midBell))
        let gain = luma > 0.004 ? targetLuma / luma : 1.0
        var ro = min(1.0, max(0.0, r * gain))
        var go = min(1.0, max(0.0, g * gain))
        var bo = min(1.0, max(0.0, b * gain))

        // 2. Split Toning: cool shadow tint (0.04..0.44) + warm creamy highlight tint (0.50..0.90)
        //    Both taper smoothly to 0 at deep black (0.0) and pure white (0.96+)!
        let shWeight = smoothstep(0.02, 0.14, targetLuma) * (1.0 - smoothstep(0.28, 0.50, targetLuma))
        let hiWeight = smoothstep(0.48, 0.68, targetLuma) * (1.0 - smoothstep(0.84, 0.97, targetLuma))
        ro = min(1.0, max(0.0, ro + profile.shadowR * shWeight + profile.highlightR * hiWeight))
        go = min(1.0, max(0.0, go + profile.shadowG * shWeight + profile.highlightG * hiWeight))
        bo = min(1.0, max(0.0, bo + profile.shadowB * shWeight + profile.highlightB * hiWeight))
        return (ro, go, bo)
    }

    static func shoulderCube(
        white: CGFloat,
        chromaRolloff: Float = 0.18,
        skinProtection: Float = 0.0,
        shadowToeFloor: Float = 0.0,
        aesthetic: FilmAestheticProfile = .neutral
    ) -> Data {
        let key = String(
            format: "%.3f-%.2f-%.2f-%.4f-%.3f-%.3f-%.2f-p3v4",
            Double(white), Double(chromaRolloff), Double(skinProtection), Double(shadowToeFloor),
            Double(aesthetic.shadowB), Double(aesthetic.highlightR), Double(aesthetic.filmContrast)
        )
        shoulderLock.lock()
        defer { shoulderLock.unlock() }
        if let cached = shoulderCubes[key] {
            if let existing = shoulderCubeOrder.firstIndex(of: key) {
                shoulderCubeOrder.remove(at: existing)
                shoulderCubeOrder.append(key)
            }
            return cached
        }

        let dimension = 32
        let w = Float(white)
        let densityStrength: Float = skinProtection > 0.01 ? aesthetic.hueSignature : 0.0
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)
        for blueIndex in 0..<dimension {
            for greenIndex in 0..<dimension {
                for redIndex in 0..<dimension {
                    let r = Float(redIndex) / Float(dimension - 1)
                    let g = Float(greenIndex) / Float(dimension - 1)
                    let b = Float(blueIndex) / Float(dimension - 1)
                    let (ra, ga, ba) = applySplitToneAndContrast(red: r, green: g, blue: b, profile: aesthetic)
                    let (rt, gt, bt) = filmicShadowToe(red: ra, green: ga, blue: ba, floor: shadowToeFloor)
                    let (rd, gd, bd) = applyFilmColorDensity(red: rt, green: gt, blue: bt, strength: densityStrength)
                    let (rs, gs, bs) = protectSkinTone(red: rd, green: gd, blue: bd, strength: skinProtection)
                    let (ro, go, bo) = shoulderPixel(red: rs, green: gs, blue: bs,
                                                     white: w, chromaRolloff: chromaRolloff)
                    values.append(ro)
                    values.append(go)
                    values.append(bo)
                    values.append(1)
                }
            }
        }
        let data = values.withUnsafeBytes { Data($0) }
        shoulderCubes[key] = data
        shoulderCubeOrder.append(key)
        while shoulderCubes.count > maxCachedShoulderCubes, !shoulderCubeOrder.isEmpty {
            let evicted = shoulderCubeOrder.removeFirst()
            shoulderCubes.removeValue(forKey: evicted)
        }
        return data
    }

}
