import CoreImage
import Metal
import UIKit

enum CCDLook: String, CaseIterable, Identifiable, Equatable {
    case amber = "POCKET A7"
    /// Harsh direct flash: the party look the EU/US CCD trend is built on.
    /// Deliberately its own camera so A7 keeps its warmer family-trip recipe.
    case party = "POCKET A8"
    case chrome = "POCKET C1"
    case night = "POCKET N2"
    case mono = "POCKET M1"
    case negative = "POCKET N1"
    /// Medium-format natural colour: restrained greens, silky highlights, true-to-life skin.
    case medium = "POCKET H1"
    /// Translucent clean portrait glow: airy shadows, luminous skin, gentle black-mist bloom.
    case glow = "POCKET P3"
    /// Classic compact CCD: bright clean skin, crisp daylight blues, effortless everyday snap.
    case compact = "POCKET G1"
    /// Warm rosy portrait: soft skin roll-off and gentle studio warmth.
    case portrait = "POCKET D2"
    /// Street negative: muted modern contrast, clean greys, subtle cyan-emerald undertone.
    case street = "POCKET R1"
    /// Classic color negative film: punchy nostalgic greens, rich reds and warm highlights.
    case fujiNeg = "POCKET F1"
    /// True-to-life documentary film: faithful neutral skin with crisp tonal separation.
    case fujiReala = "POCKET F2"
    /// Film teal-blue straight-out-of-camera look: deep shadows and cool atmospheric tones.
    case filmLook = "POCKET S1"
    /// Cinema green-teal mood: moody emerald shadows with clean, restrained skin tones.
    case cinema = "POCKET K1"
    /// Vintage instant film: lifted violet-blue blacks, creamy low-contrast highlights.
    case instant = "POCKET I1"
    /// Medium-format Kodak CCD portrait back: creamy skin, rich blues, silky highlight roll-off.
    case kodak645 = "POCKET K2"
    /// Medium-format nostalgic negative: warm amber highlights with restrained tonal depth.
    case nostalgic = "POCKET F3"
    /// Iconic German rangefinder look: deep obsidian blacks, velvety reds & blues, strong optical micro-contrast.
    case leica = "POCKET L1"
    /// Classic 6×6 twin-lens reflex look: lifted warm matte shadows, creamy vintage highlights, soft corner falloff.
    case seagull = "POCKET 4A"
    /// 1-inch pocket gimbal cinema look: luminous clean skin, crisp azure skies, smooth dynamic range & near-zero grain.
    case pocket4 = "POCKET V4"
    /// Classic consumer 200-speed color negative: golden-amber sunlight, warm nostalgic skin, organic film grain.
    case kodakGold = "POCKET K3"

    static var sharedRenderContext: CIContext { ImagingColorPipeline.sharedContext }
    static var renderContext: CIContext { ImagingColorPipeline.sharedContext }

    var id: Self { self }

    static func stabilizedInput(_ input: CIImage, colorAnchor: CaptureColorAnchor?,
                                consistencyStrength: CGFloat) -> CIImage {
        guard let colorAnchor, consistencyStrength > 0 else { return input }
        return colorAnchor.stabilizing(input, strength: consistencyStrength)
    }

    /// Measures the scene's own endpoints on a 32 px proxy. One small readback
    /// per capture (and every 0.5 s in the preview); the full-resolution frame
    /// is never sampled.
    static func measureToneAnchor(_ image: CIImage) -> SceneToneAnchor? {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0,
              extent.width.isFinite, extent.height.isFinite else { return nil }
        let scale = 32 / max(extent.width, extent.height)
        let proxy = image
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale])
        let width = max(1, Int(extent.width * scale))
        let height = max(1, Int(extent.height * scale))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        Self.renderContext.render(proxy, toBitmap: &pixels, rowBytes: width * 4,
                                  bounds: CGRect(x: 0, y: 0, width: width, height: height),
                                  format: .RGBA8, colorSpace: ImagingColorPipeline.output)
        return Self.toneAnchor(fromRGBA8: pixels)
    }

    /// Percentile helper shared with the preview, which already holds the same
    /// RGBA8 proxy after metering.
    static func toneAnchor(fromRGBA8 pixels: [UInt8]) -> SceneToneAnchor? {
        guard pixels.count >= 4 else { return nil }
        var histogram = [Int](repeating: 0, count: 256)
        var clipped = 0
        let count = pixels.count / 4
        for index in stride(from: 0, to: pixels.count - 3, by: 4) {
            let r = Double(pixels[index]) / 255
            let g = Double(pixels[index + 1]) / 255
            let b = Double(pixels[index + 2]) / 255
            let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
            histogram[min(255, max(0, Int((luma * 255).rounded())))] += 1
            if max(r, max(g, b)) > 0.985 { clipped += 1 }
        }
        guard count > 0 else { return nil }
        func percentile(_ fraction: Double) -> Double {
            let target = max(1, Int((fraction * Double(count)).rounded()))
            var running = 0
            for (level, hits) in histogram.enumerated() {
                running += hits
                if running >= target { return Double(level) / 255 }
            }
            return 1
        }
        return SceneToneAnchor(shadowPoint: percentile(0.005),
                               highlightPoint: percentile(0.995),
                               highlightFraction: Double(clipped) / Double(count))
    }

    func livePreview(
        _ input: CIImage,
        sensor: SensorIdentity,
        flashStrength: Double = 0,
        colorAnchor: CaptureColorAnchor? = nil,
        consistencyStrength: CGFloat = 0,
        balanceGain: Double? = nil,
        conditions: CaptureImagingConditions = .init(),
        effects: RenderEffects = .all
    ) -> CIImage {
        // Both capture-only inputs are passed in: the flash falloff and the
        // roll colour anchor. Leaving them out made a night-flash frame look
        // like an ambient one in the viewfinder and then change after the
        // shutter — the two inputs were the whole difference.
        //
        // Stabilising measures the incoming frame, so it is skipped when the
        // strength is zero (it would be an identity pass 24 times a second).
        let stabilized = Self.stabilizedInput(input, colorAnchor: colorAnchor,
                                             consistencyStrength: consistencyStrength)
        let preview = lensCharacter(
            processed(
                stabilized,
                sensorSeed: sensor.seed,
                flashed: flashStrength > 0.5,
                balanceGain: balanceGain,
                effects: effects,
                conditions: conditions
            ),
            flashed: flashStrength > 0.5,
            flashStrength: flashStrength
        )
        return preview.applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: blackClamp, y: blackClamp, z: blackClamp, w: 0),
            "inputMaxComponents": CIVector(x: whiteClamp, y: whiteClamp, z: whiteClamp, w: 1)
        ])
    }

    func videoFrame(_ input: CIImage, sensor: SensorIdentity,
                    balanceGain: Double? = nil,
                    conditions: CaptureImagingConditions = .init()) -> CIImage {
        // A Moment is one clip, not a sequence of stills: measuring the scene
        // on every frame made blue gain jump between 0.92 and 1.08 and the
        // colour visibly breathe. The caller measures the first frame once and
        // passes that gain for the whole export.
        processed(input, sensorSeed: sensor.seed, balanceGain: balanceGain,
                  conditions: conditions).cropped(to: input.extent)
    }

    /// Stage controls for calibration; defaults match the normal camera path.
    struct RenderEffects: OptionSet, Sendable {
        let rawValue: Int
        static let redGuard = Self(rawValue: 1 << 0)
        static let bloom = Self(rawValue: 1 << 1)
        static let halation = Self(rawValue: 1 << 2)
        static let diffusion = Self(rawValue: 1 << 3)
        static let shoulder = Self(rawValue: 1 << 4)
        static let temperature = Self(rawValue: 1 << 5)
        static let saturation = Self(rawValue: 1 << 6)
        static let brightness = Self(rawValue: 1 << 7)
        static let lumaContrast = Self(rawValue: 1 << 8)
        static let toneCurve = Self(rawValue: 1 << 9)
        static let flashFalloff = Self(rawValue: 1 << 10)
        static let denoise = Self(rawValue: 1 << 11)
        static let grain = Self(rawValue: 1 << 12)
        static let all: Self = [.redGuard, .bloom, .halation, .diffusion, .shoulder, .temperature,
                                .saturation, .brightness, .lumaContrast, .toneCurve, .flashFalloff, .denoise, .grain]
        /// Real-time viewfinder path: keeps 100% of the calibrated 3D LUT,
        /// halation, mist diffusion, vignette, flash falloff, and fine grain so
        /// the viewfinder matches the saved photograph, while skipping heavy
        /// still-only bilateral denoise & double unsharp-mask passes on already
        /// ISP-processed live video frames.
        static let livePreviewFast: Self = [.redGuard, .bloom, .halation, .diffusion, .shoulder, .temperature,
                                            .saturation, .brightness, .lumaContrast, .toneCurve, .flashFalloff, .grain]
        /// Real-time 1080P 30fps video path: keeps 100% of the calibrated 3D LUT,
        /// white balance, tone curve, highlight shoulder, and organic grain while
        /// skipping heavy still-only multi-pass convolutions (bilateral denoise,
        /// halation, diffusion) that stall 30fps GPU frame budgets.
        static let videoFast: Self = [.redGuard, .bloom, .shoulder, .temperature,
                                      .saturation, .brightness, .lumaContrast, .toneCurve, .grain]
    }

    #if DEBUG
    /// Test hook: makes `render` take the ungraded fallback path, so the
    /// "a capture is never lost" behaviour can be asserted.
    nonisolated(unsafe) static var simulateRenderFailure = false
    #endif

    /// The graded frame, or `nil` when Core Image cannot hand one back.
    private func gradedCGImage(_ image: CIImage, wideGamut: Bool = false) -> CGImage? {
        #if DEBUG
        if Self.simulateRenderFailure { return nil }
        #endif
        return ImagingColorPipeline.displayImage(image, using: Self.renderContext, wideGamut: wideGamut)
    }

    func render(
        _ image: UIImage,
        dateStamp: Bool,
        aspectRatio: CaptureAspectRatio = .fourThree,
        sensor: SensorIdentity = .current(),
        colorAnchor: CaptureColorAnchor? = nil,
        consistencyStrength: CGFloat = 0,
        stampDate: Date = .now,
        flash: Double = 0,
        focalCrop: CGFloat = 1,
        dateStampFormat: DateStampFormat = .dayMonthYear,
        effects: RenderEffects = .all,
        conditions: CaptureImagingConditions = .init(),
        wideGamut: Bool = false
    ) -> UIImage? {
        guard let input = CIImage(image: image) else { return nil }

        // The 50 mm setting is a centre crop of the 35 mm frame, not a lens
        // change: the CCD stays one camera with one lens, and the crop keeps
        // the same look pipeline.
        let crop = aspectRatio.cropRect(in: input.extent, focalCrop: focalCrop)
        let croppedInput = input.cropped(to: crop)
        let stabilizedInput = Self.stabilizedInput(croppedInput, colorAnchor: colorAnchor,
                                                   consistencyStrength: consistencyStrength)
        var adjusted = processed(stabilizedInput, sensorSeed: sensor.seed, flashed: flash > 0.5, effects: effects, conditions: conditions)
        if effects.contains(.flashFalloff) {
            adjusted = lensCharacter(adjusted, flashed: flash > 0.5, flashStrength: flash)
        }
        // lensCharacter runs after the look's own clamp; guard once more so its
        // chromatic channels cannot push a highlight back to pure white.
        adjusted = adjusted.applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: blackClamp, y: blackClamp, z: blackClamp, w: 0),
            "inputMaxComponents": CIVector(x: whiteClamp, y: whiteClamp, z: whiteClamp, w: 1)
        ])

        // A failed Core Image render used to throw the frame away ("Couldn't
        // take this photo") even though the shutter had already fired. Fall back
        // to the cropped, ungraded image so a capture is never lost; the look is
        // wrong for that one frame, the photo is not.
        var cgImage = gradedCGImage(adjusted, wideGamut: wideGamut)
        if cgImage == nil {
            #if DEBUG
            print("[PocketCCD] graded render failed, falling back: extent=\(croppedInput.extent) look=\(self.shortName)")
            #endif
            cgImage = ImagingColorPipeline.displayImage(croppedInput, using: Self.renderContext, wideGamut: wideGamut)
        }
        guard let cgImage else { return nil }
        // Camera captures already arrive in upright pixels via `videoRotationAngle`
        // + `decodedCapture`; imported photos bake their EXIF orientation here so
        // the date stamp always lands horizontally upright in the bottom-right corner.
        let filtered = UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
            .withOrientationBakedIn()
        return dateStamp ? DateStampRenderer.addStamp(to: filtered, camera: self, date: stampDate,
                                                       stampFormat: dateStampFormat) : filtered
    }

    static func sceneBlueGain(_ input: CIImage) -> Double {
        averageColor(input).map { blueGain(red: $0.0, blue: $0.2) } ?? 1
    }

    /// Pure decision behind the bounded correction, so the edges can be tested
    /// without a camera: deadband in the middle, ±8 % at the extremes.
    static func blueGain(red: Double, blue: Double) -> Double {
        guard red.isFinite, blue.isFinite else { return 1 }
        let ratio = max(red, 0.02) / max(blue, 0.02)
        // Fade into the existing correction over a narrow transition band.
        // Keep established casts outside that band, including A7's neutral-card
        // warmth, while avoiding a sudden 8% jump at a deadband edge.
        let target: Double
        let distance: Double
        if ratio > 1.60 {
            target = min(pow(ratio / 1.35, 0.45), 1.08)
            distance = (ratio - 1.60) / 0.05
        } else if ratio < 1.05 {
            target = max(pow(ratio / 1.30, 0.45), 0.92)
            distance = (1.05 - ratio) / 0.05
        } else {
            return 1
        }
        let t = min(max(distance, 0), 1)
        let weight = t * t * (3 - 2 * t)
        let gain = 1 + (target - 1) * weight
        return min(max(gain, 0.92), 1.08)
    }

    private static func averageColor(_ input: CIImage) -> (Double, Double, Double)? {
        guard let average = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: input,
                kCIInputExtentKey: CIVector(cgRect: input.extent)
            ]
        )?.outputImage else { return nil }
        var pixel = [Float](repeating: 0, count: 4)
        renderContext.render(
            average,
            toBitmap: &pixel,
            rowBytes: MemoryLayout<Float>.size * 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBAf,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
        )
        return (Double(pixel[0]), Double(pixel[1]), Double(pixel[2]))
    }

    private func processed(
        _ input: CIImage,
        sensorSeed: UInt64,
        flashed: Bool = false,
        balanceGain: Double? = nil,
        grainStrength: CGFloat = 1,
        effects: RenderEffects = .all,
        conditions: CaptureImagingConditions = .init()
    ) -> CIImage {
        let extent = input.extent
        let pitch = max(min(extent.width, extent.height) / 3024, 0.02)
        let glowScale = sceneGlowScale(conditions.ev100)

        // STAGE 0: Non-Pro Daylight Edge De-Halo (strictly `!isProRAW`, `EV100 > 8.5`,
        // full-res still captures only, zero effect on indoor/night/faces/viewfinder).
        // Shaves Apple Deep Fusion's 1–2px white/cyan oversharpening halo along sky-branch
        // and architectural edges BEFORE the filmic LUT & halation stages amplify it.
        let deHaloWeight = (effects.contains(.denoise) && !conditions.isProRAW && max(extent.width, extent.height) >= 1600)
            ? Self.daylightDeHaloStrength(conditions: conditions)
            : 0
        let cleanInput = deHaloWeight > 0.01
            ? Self.applyingDaylightDeHalo(input, strength: deHaloWeight, pitch: pitch, faceRects: conditions.faceRects)
            : input

        // STAGE 1: Sensitometric Anti-Smart-HDR Filmic Curve (for .plut bodies)
        // or legacy exposure/temp (for procedural .seagull / .pocket4).
        // Apple's multi-frame fusion lifts dark-room shadows and compresses lamp
        // highlights to ~230. Applying a gentle perceptual filmic toe/shoulder
        // before the 3D LUT restores true 35mm optical contrast (deep moody darks,
        // warm rattan/skin midtones, glowing 248 lamps) across BOTH dim interiors
        // and bright daylight portraits without clipping whites or crushing blacks.
        var graded = self == .mono ? Self.monochrome(cleanInput) : cleanInput
        if let gain = balanceGain, abs(gain - 1.0) > 0.005 {
            let clampedGain = min(max(gain, 0.85), 1.15)
            graded = graded.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: clampedGain, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
            ])
        }
        if bundledLUT != nil {
            if effects.contains(.toneCurve), self != .pocket4 {
                graded = applyFilmicDensityPreCurve(graded)
            }
        } else {
            if abs(exposureEV) > 0.001 {
                graded = graded.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: exposureEV])
            }
            if effects.contains(.temperature) {
                let temp = temperature(flashed: flashed)
                if abs(temp - 6500) > 1 || abs(tint) > 0.1 {
                    graded = graded.applyingFilter("CITemperatureAndTint", parameters: [
                        "inputNeutral": CIVector(x: 6500, y: 0),
                        "inputTargetNeutral": CIVector(x: temp, y: tint)
                    ])
                }
            }
        }

        // STAGE 2: Single Calibrated 3D Film / Camera LUT (evaluated in sRGB to match
        // the LUT's native calibration space, preserving Display P3 output gamut).
        if effects.contains(.toneCurve) {
            if let spec = bundledLUT, let cube = Self.bundledLUTCube(for: spec, flashed: flashed) {
                graded = graded.applyingFilter("CIColorCubeWithColorSpace", parameters: [
                    "inputCubeDimension": cube.dimension,
                    "inputCubeData": cube.data,
                    "inputColorSpace": CGColorSpace(name: CGColorSpace.sRGB)!
                ])
                // Restrained filmic saturation polish only (no global linear WB
                // multiplier that dulls pure white skylights & lightboxes).
                if self != .mono {
                    let satBoost = filmRichnessBoost
                    if abs(satBoost - 1.0) > 0.005 {
                        graded = graded.applyingFilter("CIColorControls", parameters: [
                            kCIInputSaturationKey: satBoost
                        ])
                    }
                }
            } else {
                // Procedural fallback only for bodies without a bundled .plut (.seagull, .pocket4)
                graded = graded.applyingFilter("CIColorCube", parameters: [
                    "inputCubeDimension": 33,
                    "inputCubeData": Self.cameraCharacterCube(for: self, daylight: false)
                ])
            }
        }
        if effects.contains(.redGuard) && flashed {
            graded = graded.applyingFilter("CIColorCube", parameters: [
                "inputCubeDimension": Self.redGuardDimension,
                "inputCubeData": Self.redGuardCube(
                    strength: redGuardStrength(flashed: flashed),
                    smoothHighlights: flashed && (self == .amber || self == .party)
                )
            ])
        }
        if !conditions.faceRects.isEmpty, faceSkinProtection > 0 {
            graded = applyingFaceSkinProtection(graded, normalizedRects: conditions.faceRects)
        }

        // STAGE 3: 1/4 Black-Mist Optical Lamp & Highlight Bloom — MUST run
        // BEFORE vignette so off-center lamps and sunlit highlights stay at full
        // luminance (~246–248) and radiate a soft, dreamy optical halo instead of
        // getting darkened to dull grey (218) by corner falloff.
        var optical = effects.contains(.halation) ? halationGlow(graded, pitch: pitch) : graded
        if effects.contains(.diffusion), (self == .glow || self == .seagull) {
            optical = diffusionGlow(optical, pitch: pitch, scale: glowScale)
        }

        // STAGE 4: Per-Body Optical Vignette (clean corners on medium-format /
        // documentary bodies, tactile 35mm falloff on classic film & vintage stocks).
        let effectiveVignette = vignette * opticalVignetteScale
        if effectiveVignette > 0.005 {
            optical = optical.applyingFilter("CIVignetteEffect", parameters: [
                "inputCenter": CIVector(x: extent.midX, y: extent.midY),
                "inputRadius": min(extent.width, extent.height) * 0.92,
                "inputIntensity": effectiveVignette,
                "inputFalloff": 0.76
            ])
        }

        // STAGE 5: Optical Clarity — ZERO whole-frame Gaussian blur on
        // non-ProRAW smartphone captures (preserves crisp steel, hair, and
        // architectural detail without turning low-texture corridors into
        // "blur + noise"). ProRAW receives gentle 0.18 optical micro-contrast.
        let needsHighISODenoise = self == .night && (conditions.iso ?? 0) >= 640
        let denoised = (effects.contains(.denoise) && !conditions.isProRAW && needsHighISODenoise) ? optical
            .applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": Self.nightNoiseReduction(iso: conditions.iso) * conditions.denoiseScale,
                "inputSharpness": noiseReductionSharpness * conditions.sharpeningScale
            ]) : optical
        let sharpened: CIImage
        if effects.contains(.denoise), conditions.isProRAW {
            sharpened = denoised.applyingFilter("CIUnsharpMask", parameters: [
                kCIInputRadiusKey: max(1.0, 2.2 * pitch),
                kCIInputIntensityKey: 0.18 * conditions.sharpeningScale
            ]).cropped(to: extent)
        } else {
            sharpened = denoised
        }

        // Physical SP3000/Noritsu-grade dual-scale silver-halide film grain blended
        // symmetrically in perceptual sRGB via SoftLight (0.5 = identity), weighted
        // by a smooth midtone bell curve so midtones carry dry, crisp analog grain
        // while deep shadows stay velvety (no ugly digital chroma snow) and bright
        // skies stay clean.
        let offsetX = CGFloat(sensorSeed & 0x3FF)
        let offsetY = CGFloat((sensorSeed >> 10) & 0x3FF)
        let textureScale = self == .night || self == .mono ? Self.nightGrainScale(iso: conditions.iso) : conditions.grainScale
        let bodyGrain = isZeroGrainBody ? 0 : grain
        let noiseAmount = effects.contains(.grain) ? bodyGrain * grainStrength * textureScale : 0
        let withNoise: CIImage
        if noiseAmount > 0.0005, let rawNoise = CIFilter(name: "CIRandomGenerator")?.outputImage {
            let isFullRes = max(extent.width, extent.height) >= 1200
            let shortSide = min(extent.width, extent.height)
            // Authentic 35mm silver-halide micro-grain (~2.2px at 12 MP) with
            // tactile film-scan presence in shadows & midtones while staying
            // clean in bright skies and sunlit highlights.
            let fineScale = max(shortSide / (isFullRes ? 1350 : 1200), 0.65)
            let fineBlur = max(0.26, 0.32 * fineScale)
            let opaqueNoise = rawNoise.applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])
            let fineNoise = opaqueNoise
                .transformed(by: CGAffineTransform(scaleX: fineScale, y: fineScale))
                .transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY))
                .cropped(to: extent.insetBy(dx: -4, dy: -4))
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: fineBlur])
                .cropped(to: extent)
            // Subtle organic emulsion clump layer on full-res film stills (25% weight)
            let combinedNoise: CIImage
            if isFullRes && (isColorFilmEmulsion || self == .mono) {
                let clumpScale = fineScale * 1.75
                let clumpBlur = max(0.45, 0.34 * clumpScale)
                let clumpNoise = opaqueNoise
                    .transformed(by: CGAffineTransform(scaleX: clumpScale, y: clumpScale))
                    .transformed(by: CGAffineTransform(translationX: offsetX + 137, y: offsetY + 251))
                    .cropped(to: extent.insetBy(dx: -8, dy: -8))
                    .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: clumpBlur])
                    .cropped(to: extent)
                // CRITICAL: Core Image CISourceOverCompositing requires
                // premultiplied alpha (RGB * 0.42 alongside A * 0.42). Leaving
                // RGB at 1.0 shifted combinedNoise mean from 0.50 to 0.79 and
                // injected a milky fog across all film midtones!
                let clumpWeighted = clumpNoise.applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 0.42, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: 0.42, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: 0.42, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.42)
                ])
                combinedNoise = clumpWeighted
                    .applyingFilter("CISourceOverCompositing", parameters: [kCIInputBackgroundImageKey: fineNoise])
                    .cropped(to: extent)
            } else {
                combinedNoise = fineNoise
            }
            let grainSource = isColorFilmEmulsion
                ? Self.emulsionGrainSource(combinedNoise, chromaMix: 0.16)
                : Self.neutralGrainSource(combinedNoise)
            // Per-body organic 35mm silver-halide grain: scales dynamically with
            // `textureScale` / `nightGrainScale(iso:)` while capping each body at its
            // own film-speed tier instead of a flat 0.145 ceiling across 16 bodies.
            let grainFloor: CGFloat = min(grainAmplitudeCap, isColorFilmEmulsion || self == .mono ? 0.055 : 0.022)
            let amplitude = min(max(noiseAmount * 9.5, grainFloor), grainAmplitudeCap)
            let centeredGrain = grainSource.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: amplitude * 1.15, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: amplitude * 0.95, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: amplitude * 0.85, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                // CRITICAL: w MUST be 0 so CIAdditionCompositing preserves alpha=1.0
                // (w=1 produced alpha=2.0 and halved RGB brightness on unpremultiply!).
                "inputBiasVector": CIVector(x: -amplitude * 0.575, y: -amplitude * 0.475, z: -amplitude * 0.425, w: 0)
            ])
            let srgbBase = sharpened.applyingFilter("CILinearToSRGBToneCurve")
            let rawGrained = centeredGrain
                .applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: srgbBase])
                .applyingFilter("CIColorClamp", parameters: [
                    "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
                ])
                .cropped(to: extent)
            // Midtone-centered bell curve: gentle 0.28 in deep shadows (clean
            // velvety darks), peaks at 0.92 in midtones, tapers to 0.14 in bright
            // skies/skylights so daytime blues stay crystal smooth.
            let lumaMask = Self.neutralGrainSource(srgbBase)
                .applyingFilter("CIColorPolynomial", parameters: [
                    "inputRedCoefficients": CIVector(x: 0.28, y: 2.55, z: -2.68, w: 0),
                    "inputGreenCoefficients": CIVector(x: 0.28, y: 2.55, z: -2.68, w: 0),
                    "inputBlueCoefficients": CIVector(x: 0.28, y: 2.55, z: -2.68, w: 0)
                ])
                .applyingFilter("CIColorClamp", parameters: [
                    "inputMinComponents": CIVector(x: 0.18, y: 0.18, z: 0.18, w: 1),
                    "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
                ])
                .cropped(to: extent)
            let srgbGrained = rawGrained
                .applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: srgbBase,
                    kCIInputMaskImageKey: lumaMask
                ])
                .cropped(to: extent)
            withNoise = srgbGrained.applyingFilter("CISRGBToneCurveToLinear")
        } else {
            withNoise = sharpened
        }

        let stripes: CIImage? = nil

        let composited = stripes?
            .applyingFilter("CISourceOverCompositing", parameters: [kCIInputBackgroundImageKey: withNoise])
            .cropped(to: extent) ?? withNoise

        let shoulderConfig = finishingShoulderConfig
        let shouldered = effects.contains(.shoulder) ? composited.applyingFilter("CIColorCubeWithColorSpace", parameters: [
            "inputCubeDimension": 32,
            "inputCubeData": Self.shoulderCube(
                white: whiteClamp,
                chromaRolloff: highlightChromaRolloff,
                skinProtection: skinToneProtection,
                densityStrength: colorDensityStrength,
                shadowToeFloor: shoulderConfig.shadowToeFloor,
                aesthetic: shoulderConfig.aesthetic
            ),
            "inputColorSpace": ImagingColorPipeline.displayP3
        ]) : composited
        let finalImage = self == .mono ? Self.monochrome(shouldered) : shouldered
        return finalImage
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: blackClamp, y: blackClamp, z: blackClamp, w: 0),
                "inputMaxComponents": CIVector(x: whiteClamp, y: whiteClamp, z: whiteClamp, w: 1)
            ])
            .cropped(to: extent)
    }

    /// Continuous highlight energy in the linear working space. A binary
    /// threshold gave a barely-bright pixel the same glow as a white emitter.
    /// The soft ramp avoids flat, coloured patches on skin and around the sun.
    static func highlightSignal(_ image: CIImage, threshold: CGFloat) -> CIImage {
        let threshold = min(max(threshold, 0), 0.99)
        let gain = 1 / (1 - threshold)
        return image
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: gain, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: gain, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: gain, w: 0),
                "inputBiasVector": CIVector(x: -threshold * gain, y: -threshold * gain,
                                           z: -threshold * gain, w: 0)
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])
            .applyingFilter("CIColorPolynomial", parameters: [
                "inputRedCoefficients": CIVector(x: 0, y: 0, z: 3, w: -2),
                "inputGreenCoefficients": CIVector(x: 0, y: 0, z: 3, w: -2),
                "inputBlueCoefficients": CIVector(x: 0, y: 0, z: 3, w: -2)
            ])
            .cropped(to: image.extent)
    }

    /// Two-stage physical 35mm film halation: specular highlights (> 0.74) scatter
    /// through the film base into a tight warm-orange inner core (6 px) plus a wide
    /// crimson outer halo (20 px) composited via Screen blend so bright lamps & neon
    /// glow authentically without clipping skin or blowing out whites.
    /// Sensitometric soft-S pre-curve in perceptual sRGB:
    /// Grounds shadow density (0.22 -> 0.14), keeps midtones clean & rich
    /// (0.50 -> 0.46), and lifts bright highlights smoothly (0.76 -> 0.81)
    /// so skylights, lightboxes, and lamps stay luminous & translucent.
    private func applyFilmicDensityPreCurve(_ image: CIImage) -> CIImage {
        let srgb = image.applyingFilter("CILinearToSRGBToneCurve")
        let curved = srgb.applyingFilter("CIToneCurve", parameters: [
            "inputPoint0": CIVector(x: 0.00, y: 0.00),
            "inputPoint1": CIVector(x: 0.22, y: 0.14),
            "inputPoint2": CIVector(x: 0.50, y: 0.46),
            "inputPoint3": CIVector(x: 0.76, y: 0.78),
            "inputPoint4": CIVector(x: 1.00, y: 0.985)
        ])
        return curved.applyingFilter("CISRGBToneCurveToLinear")
    }

    /// Restrained saturation richness so colors stay velvety and translucent
    /// without overcooking or washing out cool/warm separation.
    private var filmRichnessBoost: Double {
        switch self {
        case .kodakGold, .negative, .nostalgic, .cinema: 1.08
        case .fujiNeg, .street, .filmLook, .leica:       1.06
        case .medium, .portrait, .kodak645, .fujiReala:  1.04
        case .amber, .party, .night, .glow, .instant:    1.05
        default:                                         1.0
        }
    }

    /// Pure medium-format glass (X2D / 645D) renders clean, grain-free tonal transitions.
    private var isZeroGrainBody: Bool {
        self == .medium || self == .kodak645 || self == .pocket4
    }

    /// Scene-isolated Daylight De-Halo weight: strictly 0 in indoor, evening, and
    /// night scenes (`EV100 <= 8.5` or `ISO >= 160`) so dark-room captures remain
    /// 100% pixel-identical, ramping smoothly to 0.85 in bright outdoor daylight.
    static func daylightDeHaloStrength(conditions: CaptureImagingConditions) -> CGFloat {
        guard !conditions.isProRAW else { return 0 }
        if let ev = conditions.ev100 {
            guard ev > 8.5 else { return 0 }
            let t = min(1.0, max(0.0, (ev - 8.5) / 2.5))
            let smooth = t * t * (3.0 - 2.0 * t)
            return CGFloat(0.85 * smooth)
        }
        if let iso = conditions.iso {
            guard iso < 160 else { return 0 }
            let t = min(1.0, max(0.0, (160.0 - iso) / 96.0))
            let smooth = t * t * (3.0 - 2.0 * t)
            return CGFloat(0.85 * smooth)
        }
        return 0
    }

    /// Bounded Darken-Only Daylight Edge De-Halo:
    /// Removes Apple ISP's 1–2px bright white/cyan ringing halo on high-contrast dark-against-sky
    /// edges without softening dark branches, foliage micro-texture, white sign text, or faces.
    private static func applyingDaylightDeHalo(
        _ linearInput: CIImage,
        strength: CGFloat,
        pitch: CGFloat,
        faceRects: [CGRect]
    ) -> CIImage {
        let extent = linearInput.extent
        guard extent.width > 16, extent.height > 16, strength > 0.01 else { return linearInput }
        let s = linearInput.applyingFilter("CILinearToSRGBToneCurve")

        let medFull = s.clampedToExtent().applyingFilter("CIMedianFilter").cropped(to: extent)
        let scaleDown: CGFloat = 0.65
        let sub = medFull.transformed(by: CGAffineTransform(scaleX: scaleDown, y: scaleDown))
        let subMed = sub.clampedToExtent().applyingFilter("CIMedianFilter").cropped(to: sub.extent)
        let ref = subMed
            .transformed(by: CGAffineTransform(scaleX: 1.0 / scaleDown, y: 1.0 / scaleDown))
            .cropped(to: extent)

        // Cap maximum pullback (~24/255 sRGB) so narrow sky pockets between twigs never turn into dark blobs.
        let maxPull: CGFloat = 0.095 * strength
        let floorImg = s.applyingFilter("CIColorMatrix", parameters: [
            "inputBiasVector": CIVector(x: -maxPull, y: -maxPull, z: -maxPull, w: 0)
        ]).cropped(to: extent)
        let darkened = s
            .applyingFilter("CIMinimumCompositing", parameters: [kCIInputBackgroundImageKey: ref])
            .applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: floorImg])
            .cropped(to: extent)

        let eroded = s.clampedToExtent().applyingFilter("CIMorphologyMinimum", parameters: [
            kCIInputRadiusKey: max(1.4, 2.0 * max(pitch, 0.5))
        ]).cropped(to: extent)

        let lumaVec = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
        let refLuma = ref.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": lumaVec, "inputGVector": lumaVec, "inputBVector": lumaVec,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])
        let negMinLuma = eroded.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: -0.2126, y: -0.7152, z: -0.0722, w: 0),
            "inputGVector": CIVector(x: -0.2126, y: -0.7152, z: -0.0722, w: 0),
            "inputBVector": CIVector(x: -0.2126, y: -0.7152, z: -0.0722, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0)
        ])

        let cSlope: CGFloat = 1.0 / 0.14
        let cBias: CGFloat = -0.10 * cSlope
        let contrastGate = refLuma
            .applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: negMinLuma])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: cSlope, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: cSlope, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: cSlope, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: cBias, y: cBias, z: cBias, w: 1)
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])

        let bSlope: CGFloat = 1.0 / 0.16
        let bBias: CGFloat = -0.36 * bSlope
        let brightGate = refLuma
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: bSlope, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: bSlope, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: bSlope, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: bBias, y: bBias, z: bBias, w: 1)
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputMaxComponents": CIVector(x: strength, y: strength, z: strength, w: 1)
            ])

        var edgeMask = contrastGate
            .applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: brightGate])
            .cropped(to: extent)

        // Exclude detected face regions so eyes, eyelashes, and catchlights remain 100% untouched.
        if !faceRects.isEmpty {
            let keepOutside = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
            let zeroInside = CIColor(red: 0, green: 0, blue: 0, alpha: 1)
            let faceKeepMask: CIImage? = faceRects.reduce(nil) { combined, norm in
                let rect = CGRect(
                    x: extent.minX + norm.minX * extent.width,
                    y: extent.minY + norm.minY * extent.height,
                    width: norm.width * extent.width,
                    height: norm.height * extent.height
                ).intersection(extent)
                guard !rect.isEmpty else { return combined }
                let expanded = rect.insetBy(dx: -rect.width * 0.16, dy: -rect.height * 0.20).intersection(extent)
                guard !expanded.isEmpty else { return combined }
                let radius = max(expanded.width, expanded.height) * 0.65
                guard let radial = CIFilter(name: "CIRadialGradient", parameters: [
                    "inputCenter": CIVector(x: expanded.midX, y: expanded.midY),
                    "inputRadius0": radius * 0.50,
                    "inputRadius1": radius,
                    "inputColor0": zeroInside,
                    "inputColor1": keepOutside
                ])?.outputImage?.cropped(to: extent) else { return combined }
                guard let combined else { return radial }
                return radial.applyingFilter("CIMinimumCompositing", parameters: [
                    kCIInputBackgroundImageKey: combined
                ]).cropped(to: extent)
            }
            if let faceKeepMask {
                edgeMask = edgeMask
                    .applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: faceKeepMask])
                    .cropped(to: extent)
            }
        }

        let cleanedSRGB = darkened.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: s,
            kCIInputMaskImageKey: edgeMask
        ]).cropped(to: extent)

        return cleanedSRGB.applyingFilter("CISRGBToneCurveToLinear")
    }

    /// Per-body grain amplitude ceiling under baseline ISO so medium-format &
    /// documentary bodies stay crisp while 200-ISO film, 500T cinema, and silver-halide
    /// monochrome step cleanly across distinct tactile grain tiers.
    private var grainAmplitudeCap: CGFloat {
        switch self {
        case .medium, .kodak645, .pocket4: 0.00
        case .fujiReala: 0.05
        case .leica, .portrait, .glow: 0.06
        case .compact: 0.07
        case .chrome: 0.08
        case .amber: 0.09
        case .party, .negative: 0.10
        case .kodakGold, .fujiNeg: 0.11
        case .street, .nostalgic: 0.12
        case .seagull, .filmLook: 0.13
        case .instant: 0.14
        case .cinema: 0.16
        case .night: 0.17
        case .mono: 0.18
        }
    }

    /// Per-body optical vignette multiplier so medium-format & documentary bodies
    /// stay crisp edge-to-edge while 35mm film & vintage bodies carry authentic lens falloff.
    private var opticalVignetteScale: Double {
        switch self {
        case .medium, .kodak645, .fujiReala, .portrait, .pocket4: 0.18
        case .kodakGold, .negative, .fujiNeg, .leica, .street, .filmLook, .cinema, .nostalgic: 0.42
        default: 0.54
        }
    }

    private func halationGlow(_ image: CIImage, pitch: CGFloat) -> CIImage {
        // Drive highlight halation directly from each body's calibrated
        // `halationIntensity` (capped at 0.62 even at HalationLevel.maximum) so
        // crisp modern bodies (X2D/M11/5D/645D) stay clean while 35mm cinema &
        // film stocks (5219/G200/T3/GFX) radiate authentic optical highlight aura.
        let bloomW = min(0.62, halationIntensity * 1.18 * Self.halationScale)
        guard bloomW > 0.01 else { return image }
        // Threshold 0.54 linear (≈ 0.76 sRGB) ensures station lightboxes,
        // sunlit skylights, and lamps truly glow with soft optical airiness.
        let highlights = Self.highlightSignal(image, threshold: 0.54)
        let tint = halationTintColor
        let isFullRes = max(image.extent.width, image.extent.height) >= 1200
        let tightRadius = max(3.5, (isFullRes ? 15.0 : 9.0) * pitch)
        let wideRadius = max(11.0, (isFullRes ? 52.0 : 28.0) * pitch)
        let rScale: CGFloat = 1.0
        let gScale = min(0.88, max(0.58, tint.g + 0.35))
        let bScale = min(0.72, max(0.42, tint.b + 0.32))
        let tight = highlights.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: tightRadius])
            .cropped(to: image.extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: bloomW * 0.78 * rScale, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: bloomW * 0.74 * gScale, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: bloomW * 0.66 * bScale, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ])
        let wide = highlights.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: wideRadius])
            .cropped(to: image.extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: bloomW * 0.72 * rScale, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: bloomW * 0.66 * gScale, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: bloomW * 0.54 * bScale, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
            ])
        let combinedGlow = tight.applyingFilter("CIAdditionCompositing", parameters: [
            kCIInputBackgroundImageKey: wide
        ]).cropped(to: image.extent)
        return image.applyingFilter("CIScreenBlendMode", parameters: [
            kCIInputBackgroundImageKey: combinedGlow
        ]).cropped(to: image.extent)
    }

    /// Neutral mist, highlights only. Blurring the whole frame and screening
    /// it back lifted the dark side of every high-contrast edge — sky over a
    /// treeline became a white haze along the canopy, which is not what a
    /// physical mist filter does. The blur is now masked to the highlights, so
    /// they bloom while the shadows keep their density.
    private func diffusionGlow(_ image: CIImage, pitch: CGFloat, scale: Double = 1) -> CIImage {
        let strength = diffusionStrength * Self.halationScale * scale * 0.65
        guard strength > 0 else { return image }
        // Gate glow strictly to true highlights (> 0.78) so faces and subjects
        // stay razor-sharp while lamps, windows, and specular glints bloom softly.
        let highlights = Self.highlightSignal(image, threshold: 0.78)
        let blurred = highlights.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(1, 6.5 * pitch)])
            .cropped(to: image.extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: strength, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: strength, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: strength, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
            ])
        return image.applyingFilter("CIScreenBlendMode", parameters: [
            kCIInputBackgroundImageKey: blurred
        ]).cropped(to: image.extent)
    }

    /// Direct-flash falloff, chromatic aberration and corner softness. Applied to
    /// captures only: at preview resolution these read as noise and cost frames.
    private func lensCharacter(_ image: CIImage, flashed: Bool, flashStrength: Double) -> CIImage {
        let extent = image.extent
        // Work on the capture extent so every effect remains cropped to the
        // original frame throughout the lens-character pipeline.
        var output = image

        if flashed {
            // Hardware flash already raises exposure in the captured pixels.
            // Protect highlights here instead of adding a second exposure lift;
            // the old positive adjustment caused white floors and paper to clip.
            output = output
                .applyingFilter("CIHighlightShadowAdjust", parameters: [
                    "inputShadowAmount": 0.08,
                    "inputHighlightAmount": 1 - 0.20 * flashStrength
                ])
                .applyingFilter("CIExposureAdjust", parameters: [
                    kCIInputEVKey: -0.08 * flashStrength
                ])
                .applyingFilter("CIColorControls", parameters: [
                    kCIInputBrightnessKey: 0,
                    kCIInputContrastKey: 1
                ])
                .applyingFilter("CIVignetteEffect", parameters: [
                    "inputCenter": CIVector(x: extent.midX, y: extent.midY),
                    "inputRadius": min(extent.width, extent.height) * 0.62,
                    "inputIntensity": flashVignette * flashStrength,
                    "inputFalloff": 0.45
                ])
                .cropped(to: extent)
        }

        // Vintage radial optical edge softness for classic TLR & early compact lenses:
        // center stays crisp while outer corners breathe gently like vintage glass.
        let edgeSoftness = vintageEdgeSoftness
        if edgeSoftness > 0.01, max(extent.width, extent.height) >= 1200 {
            let shortSide = min(extent.width, extent.height)
            let pitch = max(shortSide / 3024, 0.02)
            let blurred = output.clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(1.0, 2.6 * pitch * edgeSoftness)])
                .cropped(to: extent)
            if let mask = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: extent.midX, y: extent.midY),
                "inputRadius0": shortSide * 0.44,
                "inputRadius1": shortSide * 0.78,
                "inputColor0": CIColor(red: 0, green: 0, blue: 0, alpha: 1),
                "inputColor1": CIColor(red: edgeSoftness, green: edgeSoftness, blue: edgeSoftness, alpha: 1)
            ])?.outputImage?.cropped(to: extent) {
                output = blurred.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: output,
                    kCIInputMaskImageKey: mask
                ]).cropped(to: extent)
            }
        }

        return output
    }

    /// Broad-radius optical clarity ("3D pop") for modern flagship prime optics.
    private var opticalClarityBoost: Double {
        switch self {
        case .leica: 0.20
        case .medium: 0.18
        case .street: 0.18
        case .kodak645: 0.14
        case .chrome: 0.12
        case .mono: 0.18
        default: 0.0
        }
    }

    /// Radial outer-corner optical softness mimicking classic TLR and early compact lenses.
    private var vintageEdgeSoftness: Double {
        switch self {
        case .seagull: 0.85
        case .instant: 0.65
        case .amber, .party: 0.45
        default: 0.0
        }
    }



    /// Hardware flash supplies its own subject/background falloff. Keep only
    /// a small optical vignette so dark clothes retain their original detail
    /// without falling into harsh black tunnel cutoffs.
    private var flashVignette: Double {
        switch self { case .amber: 0.28; case .party: 0.36; case .chrome: 0.28; case .night: 0.30
        case .negative: 0.28
        case .medium: 0.22
        case .leica: 0.34
        case .seagull: 0.38
        case .pocket4: 0.14
        case .kodakGold: 0.26
        case .glow: 0.16
        case .compact, .portrait, .fujiReala, .kodak645: 0.22
        case .street, .fujiNeg, .filmLook, .cinema, .nostalgic: 0.28
        case .instant: 0.32
        case .mono: 0.28
        }
    }

    /// Shadow density is now shaped cleanly inside each camera's perceptual sRGB
    /// 3D LUT without local HDR shadow lifting or highlight pulling.
    /// Selective shadow detail recovery for high-contrast medium-format & cinema
    /// bodies so deep folds (dark petals, black fabric) stay velvety instead of
    /// crushing to flat #000000.
    private var shadowLift: Double {
        switch self {
        case .medium, .fujiReala: 0.08
        case .filmLook: 0.07
        case .nostalgic: 0.06
        case .leica, .kodakGold, .fujiNeg, .party, .cinema: 0.05
        case .street: 0.03
        default: 0.0
        }
    }

    /// Zero artificial post-ISP sharpening on film/portrait bodies to eliminate
    /// harsh Apple Deep Fusion skin-pore crispness; retain subtle bite on C1 and M1.
    private var sharpening: Double {
        switch self { case .amber: 0.0; case .party: 0.0; case .chrome: 0.14; case .night: 0.0
        case .negative: 0.02
        case .medium: 0.14
        case .glow: 0.0
        case .compact: 0.08
        case .street: 0.16
        case .fujiReala: 0.08
        case .kodak645: 0.12
        case .portrait, .fujiNeg, .filmLook, .cinema, .instant, .nostalgic, .kodakGold: 0.03
        case .leica: 0.18
        case .seagull: 0.0
        case .pocket4: 0.04
        case .mono: 0.16
        }
    }

    /// Light edge-preserving bilateral softening tames Apple ISP digital
    /// oversharpening without smearing natural skin pores, hair, or foliage.
    private var noiseReduction: Double {
        switch self { case .amber: 0.018; case .party: 0.014; case .chrome: 0.010; case .night: 0.022
        case .negative: 0.014
        case .medium: 0.012
        case .glow: 0.014
        case .compact, .street, .fujiReala, .filmLook, .kodak645: 0.012
        case .portrait, .fujiNeg, .cinema, .nostalgic, .kodakGold: 0.014
        case .instant: 0.018
        case .leica: 0.010
        case .seagull: 0.018
        case .pocket4: 0.016
        case .mono: 0.012
        }
    }

    /// Clean daylight already passed through the camera ISP. Strong N2
    /// denoising is reserved for genuinely high-ISO captures and unknown input.
    static func nightNoiseReduction(iso: Double?) -> Double {
        guard let iso, iso.isFinite, iso > 0 else { return 0.034 }
        let noise = min(max(log2(max(iso, 50) / 50) / 5, 0), 1)
        return 0.012 + 0.022 * noise
    }

    /// Sensor noise already supplies high-ISO texture. Added film grain must
    /// taper off instead of stacking more noise onto an ISO3200 negative.
    static func nightGrainScale(iso: Double?) -> CGFloat {
        guard let iso, iso.isFinite, iso > 0 else { return 0.35 }
        let noise = min(max(log2(max(iso, 50) / 50) / 5, 0), 1)
        return CGFloat(0.45 - 0.35 * noise)
    }

    static func monochrome(_ image: CIImage) -> CIImage {
        // Moderate yellow/orange filter mix: darkens blue skies dramatically
        // while keeping skin tones rich and dimensional (GRD street style).
        let mix = CIVector(x: 0.34, y: 0.60, z: 0.06, w: 0)
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": mix, "inputGVector": mix, "inputBVector": mix
        ])
    }

    static func neutralGrainSource(_ image: CIImage) -> CIImage {
        let luma = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": luma, "inputGVector": luma, "inputBVector": luma,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])
    }

    /// Blends `(1 - chromaMix)` neutral luminance grain with `chromaMix` RGB
    /// dye-cloud variance for authentic color-negative film scans.
    static func emulsionGrainSource(_ image: CIImage, chromaMix: CGFloat) -> CIImage {
        let m = 1 - chromaMix
        let rVec = CIVector(x: 0.2126 * m + chromaMix, y: 0.7152 * m, z: 0.0722 * m, w: 0)
        let gVec = CIVector(x: 0.2126 * m, y: 0.7152 * m + chromaMix, z: 0.0722 * m, w: 0)
        let bVec = CIVector(x: 0.2126 * m, y: 0.7152 * m, z: 0.0722 * m + chromaMix, w: 0)
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": rVec, "inputGVector": gVec, "inputBVector": bVec,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])
    }

    /// True for color-negative & cinema film emulsions that exhibit subtle
    /// dye-cloud micro-chroma; monochrome and clean digital sensors stay neutral.
    private var isColorFilmEmulsion: Bool {
        switch self {
        case .kodakGold, .fujiNeg, .negative, .cinema, .filmLook, .nostalgic, .amber, .party, .instant:
            true
        default:
            false
        }
    }

    /// Subtle 35mm/TLR optical emulsion micro-softness (pixel-pitch multiplier).
    /// Melts 1-px clinical digital razor sharpness on analog film bodies while
    /// keeping modern flagship digital optics (M11, X2D, GR3, 645D, Pocket 4) at 0.0.
    /// Never apply whole-frame Gaussian blur to 35mm film bodies: real film optics
    /// soften specular highlights (via halation & 1/8 Black-Mist breath) while keeping
    /// midtone edges and 3D micro-contrast crisp and luminous.
    var emulsionSoftness: CGFloat {
        0.0
    }

    private var noiseReductionSharpness: Double {
        switch self { case .amber: 0.28; case .party: 0.28; case .chrome: 0.34; case .night: 0.24
        case .negative: 0.30
        case .medium: 0.34
        case .glow: 0.26
        case .compact, .street, .fujiReala, .kodak645: 0.34
        case .portrait, .fujiNeg, .filmLook, .cinema, .instant, .nostalgic, .kodakGold: 0.28
        case .leica: 0.38
        case .seagull: 0.22
        case .pocket4: 0.26
        case .mono: 0.36
        }
    }

    private var redNoise: CGFloat {
        switch self { case .amber: 0.85; case .party: 0.95; case .chrome: 1; case .night: 0.92
        case .negative: 0.88
        case .medium: 0.92
        case .glow: 0.85
        case .compact, .portrait, .street, .fujiNeg, .fujiReala, .filmLook, .cinema, .instant, .kodak645, .nostalgic, .leica, .seagull, .pocket4, .kodakGold: 0.90
        case .mono: 1
        }
    }

    private var greenNoise: CGFloat {
        switch self { case .amber: 0.72; case .party: 0.85; case .chrome: 0.82; case .night: 1.18
        case .negative: 0.94
        case .medium: 0.88
        case .glow: 0.85
        case .compact, .portrait, .street, .fujiNeg, .fujiReala, .filmLook, .cinema, .instant, .kodak645, .nostalgic, .leica, .seagull, .pocket4, .kodakGold: 0.88
        case .mono: 1
        }
    }

    private var blueNoise: CGFloat {
        switch self { case .amber: 0.78; case .party: 0.90; case .chrome: 1.12; case .night: 1.36
        case .negative: 1.15
        case .medium: 0.96
        case .glow: 0.90
        case .compact, .portrait, .street, .fujiNeg, .fujiReala, .filmLook, .cinema, .instant, .kodak645, .nostalgic, .leica, .seagull, .pocket4, .kodakGold: 0.96
        case .mono: 1
        }
    }

    private var banding: CGFloat {
        switch self { case .amber: 0.012; case .party: 0.014; case .chrome: 0.008; case .night: 0.026
        case .negative: 0.005
        case .medium, .glow, .mono, .compact, .portrait, .street, .fujiNeg, .fujiReala, .filmLook, .cinema, .instant, .kodak645, .nostalgic, .leica, .seagull, .pocket4, .kodakGold: 0
        }
    }

    private var bandTint: (CGFloat, CGFloat, CGFloat) {
        switch self {
        case .amber: (0.9, 0.55, 0.2)
        case .party: (1.0, 0.60, 0.28)
        case .chrome: (0.2, 0.55, 0.9)
        case .night: (0.15, 0.78, 0.42)
        case .negative: (0.18, 0.72, 0.65)
        case .medium, .glow, .mono, .compact, .portrait, .street, .fujiNeg, .fujiReala, .filmLook, .cinema, .instant, .kodak645, .nostalgic, .leica, .seagull, .pocket4, .kodakGold: (0, 0, 0)
        }
    }

    /// Restrained pre-LUT saturation: calibrated `.plut` tables and subtractive
    /// film density supply color richness without double-boosting into neon jump.
    var saturation: Double {
        switch self { case .amber: 1.04; case .party: 1.05; case .chrome: 1.02; case .night: 1.04
        case .negative: 1.04
        case .medium: 1.02
        case .glow: 1.02
        case .compact, .portrait: 1.02
        case .cinema: 1.00
        case .instant: 0.98
        case .kodak645: 1.02
        case .street: 1.02
        case .fujiNeg: 1.03
        case .fujiReala: 1.02
        case .filmLook: 1.02
        case .nostalgic: 1.03
        case .leica: 1.03
        case .seagull: 0.92
        case .pocket4: 1.04
        case .kodakGold: 1.04
        case .mono: 0
        }
    }

    var contrast: Double {
        // Per-channel contrast stays at 1.0 so warm skin hue ratios never explode;
        // contrast is applied via luminance-preserving kernels and perceptual S-curves.
        1.0
    }

    /// Gentle luminance contrast kept airy so bundled `.plut` S-curves are never
    /// double-stacked into heavy crushed shadows or muddy skin.
    private var lumaContrast: Double? {
        switch self {
        case .night: 1.04
        case .negative: 1.07
        case .medium: 1.08
        case .glow: 1.04
        case .compact: 1.06
        case .kodak645: 1.07
        case .street: 1.13
        case .fujiNeg: 1.08
        case .fujiReala: 1.07
        case .filmLook: 1.08
        case .nostalgic: 1.07
        case .leica: 1.12
        case .seagull: 0.98
        case .pocket4: 1.05
        case .kodakGold: 1.08
        case .mono: 1.20
        case .amber, .party, .chrome, .portrait, .cinema, .instant: nil
        }
    }

    var brightness: Double {
        0.0
    }

    /// Clean, restrained white-balance nudges so white clouds, walls, and ceramic
    /// plates stay luminous & pure instead of getting tinted muddy yellow or green.
    private func temperature(flashed: Bool) -> CGFloat {
        switch self {
        case .amber: flashed ? 6250 : 5850
        case .party: flashed ? 6450 : 6350
        case .chrome: 6680
        case .night: 6650
        case .negative: 6320
        case .medium: 6540
        case .glow: 6550
        case .compact: 6480
        case .portrait: 6380
        case .cinema: 6820
        case .street: 6620
        case .fujiNeg: 6560
        case .fujiReala: 6580
        case .filmLook: 6850
        case .nostalgic: 6120
        case .leica: 6420
        case .seagull: 6050
        case .pocket4: 6600
        case .kodakGold: 6080
        case .mono, .instant, .kodak645: 6500
        }
    }

    private var tint: CGFloat {
        // In Core Image CITemperatureAndTint: positive = green, negative = magenta.
        switch self { case .amber: 0; case .party: 0; case .chrome: 1; case .night: 2
        case .negative: 1
        case .medium: -1
        case .glow: -1
        case .street: 1
        case .fujiNeg: 2
        case .fujiReala: 1
        case .filmLook: 2
        case .nostalgic: -1
        case .leica: -1
        case .seagull: 2
        case .pocket4: -2
        case .kodakGold: 0
        case .portrait: -2
        case .cinema: 2
        case .mono, .compact, .instant, .kodak645: 0
        }
    }

    /// Airy, natural optical corner falloff matching Gloam (0.83) and Dazz (0.89)
    /// corner-to-center openness so daylight skies and bright walls stay luminous.
    private var vignette: Double {
        switch self { case .amber: 0.12; case .party: 0.16; case .chrome: 0.10; case .night: 0.14
        case .negative: 0.14
        case .medium: 0.08
        case .glow: 0.08
        case .compact, .portrait, .kodak645: 0.08
        case .fujiReala: 0.10
        case .street: 0.20
        case .fujiNeg: 0.12
        case .nostalgic: 0.14
        case .filmLook: 0.14
        case .cinema: 0.14
        case .instant: 0.16
        case .leica: 0.20
        case .seagull: 0.26
        case .pocket4: 0.04
        case .kodakGold: 0.12
        case .mono: 0.22
        }
    }

    private var bloomIntensity: Double {
        switch self { case .amber: 0.12; case .party: 0.14; case .chrome: 0.09; case .night: 0.14
        case .negative: 0.13
        case .medium: 0.09
        case .glow: 0.14
        case .compact: 0.10
        case .portrait: 0.13
        case .street: 0.10
        case .fujiReala, .kodak645: 0.10
        case .fujiNeg: 0.12
        case .nostalgic: 0.16
        case .filmLook: 0.12
        case .cinema: 0.14
        case .instant: 0.13
        case .leica: 0.06
        case .seagull: 0.16
        case .pocket4: 0.11
        case .kodakGold: 0.14
        case .mono: 0.06
        }
    }

    private var bloomRadius: Double {
        switch self { case .amber: 6; case .party: 5; case .chrome: 3; case .night: 8
        case .negative: 6
        case .medium: 4
        case .glow: 7
        case .compact, .street, .fujiReala, .kodak645, .leica: 4
        case .portrait, .fujiNeg, .filmLook, .cinema, .nostalgic, .pocket4, .kodakGold: 5
        case .instant, .seagull: 6
        case .mono: 3
        }
    }

    /// The colour halation adds. Pure red was pushing skin highlights into a
    /// red face (R/G 1.85 outdoors, 1.99 indoors); daylight bodies now get an
    /// orange glow, while N2 keeps the red it was tuned on.
    private var halationTintColor: (g: CGFloat, b: CGFloat) {
        switch self {
        case .night: (0.12, 0.04)
        case .cinema: (0.18, 0.05)
        default: (0.42, 0.10)
        }
    }

    /// Halation — the red glow a bright highlight throws back off the film
    /// base. A flash-lit face or a window edge is where it shows. It is a
    /// spatial effect, so it stays out of the tone LUT.
    private var halationIntensity: Double {
        switch self { case .amber: 0.14; case .party: 0.32; case .chrome: 0.08; case .night: 0.30
        case .negative: 0.30
        case .medium: 0.06
        case .glow: 0.05
        case .compact, .portrait, .kodak645: 0.06
        case .fujiReala: 0.14
        case .street: 0.16
        case .filmLook: 0.18
        case .fujiNeg: 0.26
        case .cinema: 0.42
        case .instant: 0.16
        case .nostalgic: 0.34
        case .leica: 0.05
        case .seagull: 0.24
        case .pocket4: 0.04
        case .kodakGold: 0.30
        case .mono: 0
        }
    }

    /// A diffusion filter (black/white mist): the soft bloom a physical filter
    /// adds in front of the lens, strongest where the frame is bright. Unlike
    /// halation it is neutral in colour.
    private var diffusionStrength: Double {
        // C1 is the cold sharp body; a mist filter contradicts it. It gets none.
        // Kept restrained (<= 0.16) so bright edges against pure-black night
        // backgrounds never grow grey-white fog halos.
        switch self { case .amber: 0.10; case .party: 0.10; case .chrome: 0; case .night: 0.08
        case .negative: 0.12
        case .medium: 0.06
        case .glow: 0.15
        case .compact, .street, .fujiReala, .kodak645: 0.06
        case .portrait: 0.12
        case .instant: 0.10
        case .fujiNeg, .cinema, .nostalgic, .kodakGold: 0.10
        case .filmLook: 0.10
        case .leica: 0.04
        case .seagull: 0.16
        case .pocket4: 0.10
        case .mono: 0
        }
    }

    /// How far P3 has moved from its indoor portrait recipe toward the daylight
    /// one: 0 indoors and at night, 1 in hard sun, smooth in between (EV
    /// 8.5–11.5). One weight drives both the mist and the midtone curve, so the
    /// two never disagree, and nothing steps when the metering crosses a
    /// threshold mid-scene.
    ///
    /// No metering data (`nil`) keeps the indoor recipe, which is also what
    /// imports, the ColorChecker gate and every test render see.
    private func daylightWeight(_ ev: Double?) -> Double {
        guard self == .glow, let ev else { return 0 }
        let t = min(max((ev - 8.5) / 3.0, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// P3 carries the heaviest mist in the set (0.22), and in hard daylight it
    /// turned a side-lit street into a flat grey wash. The mist eases off with
    /// scene light; every other look keeps its fixed strength.
    private func sceneGlowScale(_ ev: Double?) -> Double {
        1 - 0.45 * daylightWeight(ev)
    }

    /// Fine, clean, breathable SP3000 silver-halide micro-grain at 12 MP.
    private var grain: CGFloat {
        switch self { case .amber: 0.024; case .party: 0.028; case .chrome: 0.018; case .night: 0.044
        case .negative: 0.032
        case .medium: 0.008
        case .glow: 0.010
        case .compact: 0.016
        case .portrait: 0.012
        case .street: 0.030
        case .fujiNeg: 0.032
        case .fujiReala: 0.022
        case .filmLook: 0.026
        case .cinema: 0.032
        case .instant: 0.034
        case .kodak645: 0.012
        case .nostalgic: 0.034
        case .leica: 0.010
        case .seagull: 0.038
        case .pocket4: 0.0
        case .kodakGold: 0.034
        case .mono: 0.048
        }
    }

    var blackClamp: CGFloat {
        0.0
    }

    /// Preserve full highlight brilliance so bright clouds, sunlit stone, and
    /// specular glints keep their luminous 35mm sparkle instead of flat grey clipping.
    var whiteClamp: CGFloat {
        1.0
    }

    /// Airy film exposure offsets: balanced bright midtones without bleaching
    /// golden-hour skies or bright coastal scenes.
    var exposureEV: Double {
        switch self { case .amber: -0.02; case .party: 0.0; case .chrome: 0.02; case .night: 0.0
        case .negative: 0.02
        case .medium: 0.05
        case .glow: 0.06
        case .compact, .portrait, .kodak645: 0.06
        case .filmLook, .instant, .nostalgic: 0.04
        case .kodakGold, .fujiNeg: 0.05
        case .cinema: 0.0
        case .fujiReala: 0.06
        case .street: 0.0
        case .leica: -0.02
        case .seagull: 0.0
        case .pocket4: 0.0
        case .mono: -0.04
        }
    }

    private static var identityToneCurve: [String: Any] {
        Dictionary(uniqueKeysWithValues: (0..<5).map { index in
            let value = CGFloat(index) / 4
            return ("inputPoint\(index)", CIVector(x: value, y: value))
        })
    }

    /// Linear-space endpoint anchor; perceptual S-curve shaping is now performed
    /// cleanly inside `cameraCharacterCube(for:)` in sRGB space so shadows are
    /// never double-crushed or double-lifted.
    var toneCurveParameters: [String: Any] {
        let top: CGFloat = self == .chrome ? 0.945 : 0.985
        let points: [(CGFloat, CGFloat)] = [(0, 0), (0.25, 0.25), (0.5, 0.5), (0.75, 0.75), (1, top)]
        return Dictionary(uniqueKeysWithValues: points.enumerated().map { index, point in
            ("inputPoint\(index)", CIVector(x: point.0, y: point.1))
        })
    }
}

