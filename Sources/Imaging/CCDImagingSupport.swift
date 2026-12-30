import CoreImage
import ImageIO
import Metal
import Observation
import UIKit
import UniformTypeIdentifiers

/// Hardware memory tier for older iOS 17+ iPhones (XR / XS / 11 / 12 with 3–4 GB RAM).
/// Keeps preview resolution and 3D LUT cache bounded so switching across 21 bodies
/// stays fluid without triggering jetsam/OOM crashes.
enum DeviceMemoryTier {
    static let isConstrainedMemory: Bool = ProcessInfo.processInfo.physicalMemory <= 4_500_000_000
}

/// One colour contract for preview, processing and exported stills. Keep
/// intermediate calculations in linear half-float; quantize only for display.
enum ImagingColorPipeline {
    static let output = CGColorSpace(name: CGColorSpace.sRGB)!
    static let displayP3 = CGColorSpace(name: CGColorSpace.displayP3)!
    static let working = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    static let sharedContext = makeContext()
    private static var exportContext: CIContext { sharedContext }

    static func makeContext() -> CIContext {
        CIContext(options: [.workingColorSpace: working,
                            .workingFormat: CIFormat.RGBAh.rawValue,
                            .cacheIntermediates: false])
    }

    static func makeContext(commandQueue: MTLCommandQueue) -> CIContext {
        CIContext(mtlCommandQueue: commandQueue,
                  options: [.workingColorSpace: working,
                            .workingFormat: CIFormat.RGBAh.rawValue,
                            .cacheIntermediates: false])
    }

    static func displayImage(_ image: CIImage, using context: CIContext, wideGamut: Bool = false) -> CGImage? {
        let colorSpace = wideGamut ? displayP3 : output
        return context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: colorSpace)
    }

    static func exportImage(_ image: UIImage) -> UIImage? {
        let upright = image.withOrientationBakedIn()
        guard let cg = upright.cgImage else { return nil }
        if (cg.colorSpace?.name == output.name || cg.colorSpace?.name == displayP3.name),
           cg.bitsPerComponent == 8 { return upright }
        guard let converted = displayImage(CIImage(cgImage: cg), using: exportContext, wideGamut: true) else { return nil }
        return UIImage(cgImage: converted, scale: upright.scale, orientation: .up)
    }

    /// Encodes a UIImage to JPEG while strictly preserving its CGImage ICC
    /// profile (Display P3 or sRGB) and optional camera EXIF/TIFF/GPS metadata
    /// via ImageIO so PocketRoll copies remain self-contained and re-renderable.
    static func encodeJPEG(_ image: UIImage, quality: CGFloat = 0.94, metadata: PhotoFrameMetadata? = nil) -> Data? {
        let upright = image.withOrientationBakedIn()
        guard let cg = upright.cgImage else { return upright.jpegData(compressionQuality: quality) }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else {
            return upright.jpegData(compressionQuality: quality)
        }
        var options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]
        if let metadata {
            if let exifData = metadata.exif,
               let exifDict = (try? PropertyListSerialization.propertyList(from: exifData, format: nil)) as? [String: Any] {
                options[kCGImagePropertyExifDictionary] = exifDict
            }
            if let tiffData = metadata.tiff,
               var tiffDict = (try? PropertyListSerialization.propertyList(from: tiffData, format: nil)) as? [String: Any] {
                tiffDict[kCGImagePropertyTIFFOrientation as String] = 1
                options[kCGImagePropertyTIFFDictionary] = tiffDict
            }
            if let gpsData = metadata.gps,
               let gpsDict = (try? PropertyListSerialization.propertyList(from: gpsData, format: nil)) as? [String: Any] {
                options[kCGImagePropertyGPSDictionary] = gpsDict
            }
        }
        CGImageDestinationAddImage(dest, cg, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return upright.jpegData(compressionQuality: quality)
        }
        return out as Data
    }

    /// Encodes a compact Display P3 HEIC (~1.3 MB at 12 MP) for temporary active-roll
    /// clean negatives so Roll re-development never double-filters an already-graded JPEG.
    static func encodeHEIC(_ image: UIImage, quality: CGFloat = 0.85) -> Data? {
        let upright = image.withOrientationBakedIn()
        guard let cg = upright.cgImage else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.heic.identifier as CFString, 1, nil) else {
            return encodeJPEG(upright, quality: 0.90)
        }
        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]
        CGImageDestinationAddImage(dest, cg, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return encodeJPEG(upright, quality: 0.90)
        }
        return out as Data
    }
}

/// One 12 MP grade at a time.
///
/// The shutter unlocks as soon as the exposure ends, so two quick presses used
/// to run two full Core Image chains at once while the 1280 px preview stream
/// was still going. Serialising only the still-capture grade bounds the peak
/// surface count and keeps the shutter itself responsive; the preview path
/// never waits on this queue. A capture that lands mid-render waits here.
final class FrameRenderQueue: @unchecked Sendable {
    static let shared = FrameRenderQueue()

    private let queue = DispatchQueue(label: "app.pocketccd.frame-render", qos: .userInitiated)

    /// Boxes the result so the continuation never carries a non-Sendable
    /// reference across the hop: the image is produced on the render queue
    /// and handed back exactly once.
    private struct Box<T>: @unchecked Sendable { let value: T }

    func render<T>(_ make: @escaping @Sendable () -> T) async -> T {
        let box: Box<T> = await withCheckedContinuation { (continuation: CheckedContinuation<Box<T>, Never>) in
            queue.async { continuation.resume(returning: Box(value: make())) }
        }
        return box.value
    }
}

/// A scene's own black and white points, measured on a 32 px proxy.
///
/// Only the low-contrast branch reads this: `weight` is exactly zero for a
/// normal scene, and `processed` then skips the extra curve entirely, so a
/// standard exposure renders pixel-identically to the pre-anchor pipeline.
/// The gate is deliberately soft at both edges so a panning cloud cannot
/// step the grade between frames.
struct SceneToneAnchor: Sendable, Equatable {
    /// 0.5th percentile luma of the scene.
    let shadowPoint: Double
    /// 99.5th percentile luma of the scene.
    let highlightPoint: Double
    /// Share of pixels with any channel already at the white point.
    let highlightFraction: Double

    var span: Double { max(0, highlightPoint - shadowPoint) }

    var weight: Double {
        // A frame that has already clipped has nothing left to stretch.
        guard highlightFraction <= 0.06 else { return 0 }
        return Self.smoothstep(0.15, 0.22, span) * (1 - Self.smoothstep(0.68, 0.74, span))
    }

    private static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// Temporal smoothing for the 0.5 s preview cadence: a pan that crosses
    /// the gate should ease in over a couple of ticks, not step the midtones.
    func blended(with other: SceneToneAnchor, factor: Double) -> SceneToneAnchor {
        let t = min(max(factor, 0), 1)
        return SceneToneAnchor(
            shadowPoint: shadowPoint + (other.shadowPoint - shadowPoint) * t,
            highlightPoint: highlightPoint + (other.highlightPoint - highlightPoint) * t,
            highlightFraction: highlightFraction + (other.highlightFraction - highlightFraction) * t
        )
    }
}

/// Actual capture metadata drives texture; missing metadata retains the recipe.
struct CaptureImagingConditions: Sendable {
    let iso: Double?
    /// Scene light in EV at ISO 100 (APEX `BrightnessValue` from EXIF, or the
    /// exposure triangle on the live path). `nil` when the source carries no
    /// metering data — Simulator, imported photos, test renders — and every
    /// look then keeps its fixed recipe.
    let ev100: Double?
    let allowsSceneWhiteBalance: Bool
    /// Measured once per capture by `render` and every 0.5 s by the preview.
    /// `nil` keeps the fixed recipe and skips the anchor curve.
    let toneAnchor: SceneToneAnchor?
    /// Normalised `[0, 1]` face boxes in the cropped frame's Core Image space
    /// (bottom-left origin). Empty skips the spatial face mask completely so
    /// non-portrait frames and colour-card gates add zero filter nodes.
    let faceRects: [CGRect]
    /// True when the source frame was decoded directly from Apple ProRAW DNG
    /// (bypassing Apple's over-sharpening JPEG/HEIF ISP).
    let isProRAW: Bool

    init(iso: Double? = nil, ev100: Double? = nil, allowsSceneWhiteBalance: Bool = true,
         toneAnchor: SceneToneAnchor? = nil, faceRects: [CGRect] = [], isProRAW: Bool = false) {
        self.iso = iso.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        self.ev100 = ev100.flatMap { $0.isFinite && $0 > -10 && $0 < 20 ? $0 : nil }
        self.allowsSceneWhiteBalance = allowsSceneWhiteBalance
        self.toneAnchor = toneAnchor
        self.faceRects = faceRects
        self.isProRAW = isProRAW
    }

    /// Keeps a caller-supplied anchor (tests and the preview pipeline) and only
    /// measures when nobody has yet.
    func withToneAnchor(_ anchor: SceneToneAnchor?) -> CaptureImagingConditions {
        guard toneAnchor == nil, let anchor else { return self }
        return CaptureImagingConditions(iso: iso, ev100: ev100,
                                        allowsSceneWhiteBalance: allowsSceneWhiteBalance,
                                        toneAnchor: anchor, faceRects: faceRects,
                                        isProRAW: isProRAW)
    }

    func withFaceRects(_ rects: [CGRect]) -> CaptureImagingConditions {
        guard faceRects.isEmpty, !rects.isEmpty else { return self }
        return CaptureImagingConditions(iso: iso, ev100: ev100,
                                        allowsSceneWhiteBalance: allowsSceneWhiteBalance,
                                        toneAnchor: toneAnchor, faceRects: rects,
                                        isProRAW: isProRAW)
    }

    private var noiseLevel: Double? {
        iso.map { min(max(log2(max($0, 50) / 50) / 5, 0), 1) }
    }
    var grainScale: CGFloat { noiseLevel.map { CGFloat(0.75 + 0.25 * $0) } ?? 1 }
    var denoiseScale: Double { noiseLevel.map { 0.65 + 0.70 * $0 } ?? 1 }
    var sharpeningScale: Double { noiseLevel.map { 1 - 0.45 * $0 } ?? 1 }
}

/// Owned by one preview stream, never shared across cameras or test renders.
struct PreviewWhiteBalanceState {
    private(set) var value: Double?
    private var lastTime: CFTimeInterval?

    mutating func update(target: Double, at time: CFTimeInterval) -> Double {
        guard target.isFinite, time.isFinite else { return value ?? 1 }
        let target = min(max(target, 0.92), 1.08)
        if let value, let lastTime, time > lastTime {
            let weight = 1 - exp(-(time - lastTime) / 0.2)
            self.value = value + (target - value) * weight
        } else {
            value = target
        }
        lastTime = time
        return value ?? 1
    }
}

struct SceneMetering: Sendable {
    let luminance: Double
    let highlightFraction: Double
    let flashExpected: Bool
    var toneAnchor: SceneToneAnchor? = nil
    /// 20-bin normalized luminance histogram (`0...1`) computed on the 32 px
    /// metering proxy at 2 Hz — zero extra GPU cost.
    var histogram: [Float] = []
}

/// Live viewfinder luminance histogram state shared with the compact HUD
/// overlay so 2 Hz updates only redraw the tiny waveform pill, never the
/// entire camera chrome.
@MainActor
@Observable
final class LiveHistogramState {
    static let shared = LiveHistogramState()

    private(set) var bins: [Float] = []
    private(set) var highlightClipped = false

    private init() {}

    func update(bins: [Float], highlightClipped: Bool) {
        guard !bins.isEmpty else { return }
        self.bins = bins
        self.highlightClipped = highlightClipped
    }
}

/// Conservative feedback: ignore small light sources, never brighten beyond
/// AE's baseline, and release protection on entering a dark scene.
struct HighlightExposureState {
    private(set) var bias: Float = 0

    mutating func update(_ scene: SceneMetering) -> Float {
        guard scene.luminance.isFinite, scene.highlightFraction.isFinite else { return bias }
        if scene.flashExpected || scene.luminance < 0.22 {
            bias = 0
        } else if scene.luminance > 0.42 && scene.highlightFraction > 0.03 {
            bias = max(-0.35, bias - 0.07)
        } else if scene.highlightFraction < 0.005 {
            // A slow release prevents AE and this controller from fighting.
            bias = min(0, bias + 0.015)
        }
        return bias
    }
}

struct CaptureColorAnchor: Codable, Sendable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat

    func blended(with sample: CaptureColorAnchor, sampleWeight: CGFloat) -> CaptureColorAnchor {
        let weight = min(max(sampleWeight, 0), 1)
        return CaptureColorAnchor(
            red: red * (1 - weight) + sample.red * weight,
            green: green * (1 - weight) + sample.green * weight,
            blue: blue * (1 - weight) + sample.blue * weight
        )
    }

    static var sharedRenderContext: CIContext { ImagingColorPipeline.sharedContext }

    static func measure(_ image: UIImage, aspectRatio: CaptureAspectRatio) -> CaptureColorAnchor? {
        // Measure on a small proxy: the anchor only needs average colour, and a
        // full-resolution area average was adding hundreds of milliseconds to
        // every shutter press.
        let maxEdge: CGFloat = 512
        let longest = max(image.size.width, image.size.height)
        let scale = longest > maxEdge ? maxEdge / longest : 1
        let target = CGSize(width: max(1, image.size.width * scale),
                            height: max(1, image.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let proxy = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let input = CIImage(image: proxy) else { return nil }
        let cropped = input.cropped(to: aspectRatio.cropRect(in: input.extent))
        guard let average = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: cropped,
                kCIInputExtentKey: CIVector(cgRect: cropped.extent)
            ]
        )?.outputImage else { return nil }

        var pixel = [Float](repeating: 0, count: 4)
        sharedRenderContext.render(
            average,
            toBitmap: &pixel,
            rowBytes: MemoryLayout<Float>.size * 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBAf,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
        )
        return CaptureColorAnchor(
            red: max(CGFloat(pixel[0]), 0.01),
            green: max(CGFloat(pixel[1]), 0.01),
            blue: max(CGFloat(pixel[2]), 0.01)
        )
    }

    func stabilizing(_ input: CIImage, strength: CGFloat) -> CIImage {
        let current = CaptureColorAnchor.measure(input)
        guard let current else { return input }

        let rawGains = [red / current.red, green / current.green, blue / current.blue]
        let neutralizer = pow(rawGains.reduce(1, *), 1 / 3)
        let gains = rawGains.map { gain in
            let neutralGain = gain / neutralizer
            return min(max(1 + ((neutralGain - 1) * strength), 0.94), 1.06)
        }
        return input.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: gains[0], y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: gains[1], z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: gains[2], w: 0)
        ])
    }

    private static func measure(_ input: CIImage) -> CaptureColorAnchor? {
        guard let average = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: input,
                kCIInputExtentKey: CIVector(cgRect: input.extent)
            ]
        )?.outputImage else { return nil }

        var pixel = [Float](repeating: 0, count: 4)
        sharedRenderContext.render(
            average,
            toBitmap: &pixel,
            rowBytes: MemoryLayout<Float>.size * 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBAf,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
        )
        return CaptureColorAnchor(
            red: max(CGFloat(pixel[0]), 0.01),
            green: max(CGFloat(pixel[1]), 0.01),
            blue: max(CGFloat(pixel[2]), 0.01)
        )
    }
}


enum CCDRescueRenderer {
    static func render(_ image: UIImage, diagnosis: RescueDiagnosis) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        // Work in upright space: the diagnosis rectangles come from Vision and
        // the returned image is orientation-normalized.
        let oriented = CIImage(cgImage: cgImage).oriented(image.cgOrientation)
        let rawExtent = oriented.extent
        let input = oriented.transformed(by: CGAffineTransform(
            translationX: -rawExtent.minX,
            y: -rawExtent.minY
        ))
        var output = input

        if diagnosis.faceShadow || diagnosis.clippedHighlight,
           let mask = faceMask(extent: input.extent, rects: diagnosis.faceRects) {
            let corrected = output.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputShadowAmount": diagnosis.faceShadow ? 0.22 : 0.06,
                "inputHighlightAmount": diagnosis.clippedHighlight ? 0.72 : 0.9
            ])
            output = corrected.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: output,
                kCIInputMaskImageKey: mask
            ])
        }
        if diagnosis.excessiveChromaNoise {
            output = output.applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": 0.025,
                "inputSharpness": 0.12
            ])
        }
        if diagnosis.mildBlur {
            output = output
                .applyingFilter("CISharpenLuminance", parameters: [
                    kCIInputSharpnessKey: 0.22
                ])
        }

        guard let rendered = CaptureColorAnchor.sharedRenderContext.createCGImage(output, from: input.extent) else { return nil }
        return UIImage(cgImage: rendered, scale: image.scale, orientation: .up)
    }

    private static func faceMask(extent: CGRect, rects: [CGRect]) -> CIImage? {
        rects.reduce(nil as CIImage?) { combined, rect in
            let expanded = rect.insetBy(dx: -rect.width * 0.18, dy: -rect.height * 0.22)
                .intersection(extent)
            guard !expanded.isEmpty else { return combined }
            let radius = max(expanded.width, expanded.height) * 0.65
            guard let gradient = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: expanded.midX, y: expanded.midY),
                "inputRadius0": radius * 0.45,
                "inputRadius1": radius,
                "inputColor0": CIColor.white,
                "inputColor1": CIColor.clear
            ])?.outputImage?.cropped(to: extent) else { return combined }
            guard let combined else { return gradient }
            return gradient.applyingFilter("CIMaximumCompositing", parameters: [
                kCIInputBackgroundImageKey: combined
            ]).cropped(to: extent)
        }
    }
}

enum CaptureAspectRatio: String, CaseIterable, Identifiable, Sendable {
    case fourThree = "4:3"
    /// Classic 35mm film native frame (3:2 landscape / 2:3 portrait).
    case threeTwo = "3:2"
    case square = "1:1"
    /// Instagram feed portrait. The familiar name is 4:5 (width:height), so the
    /// landscape value below is its reciprocal.
    case fourFive = "4:5"
    case sixteenNine = "16:9"

    var id: Self { self }

    var value: CGFloat {
        switch self {
        case .fourThree: 4 / 3
        case .threeTwo: 3 / 2
        case .square: 1
        case .fourFive: 5 / 4
        case .sixteenNine: 16 / 9
        }
    }

    /// The selected ratio is named in the familiar landscape form (4:3, 16:9),
    /// while a portrait camera preview needs the reciprocal geometry.
    var portraitValue: CGFloat { 1 / value }

    func cropRect(in extent: CGRect, focalCrop: CGFloat = 1) -> CGRect {
        let crop = aspectCropRect(in: extent)
        let factor = focalCrop.isFinite ? max(focalCrop, 1) : 1
        let width = crop.width / factor, height = crop.height / factor
        return CGRect(x: crop.midX - width / 2, y: crop.midY - height / 2,
                      width: width, height: height)
    }

    private func aspectCropRect(in extent: CGRect) -> CGRect {
        let targetRatio = extent.height > extent.width ? portraitValue : value
        let current = extent.width / extent.height
        if current > targetRatio {
            let width = extent.height * targetRatio
            return CGRect(x: extent.midX - width / 2, y: extent.minY, width: width, height: extent.height)
        } else {
            let height = extent.width / targetRatio
            return CGRect(x: extent.minX, y: extent.midY - height / 2, width: extent.width, height: height)
        }
    }
}

enum ColorToken: Equatable {
    case amber, red, blue, pink, silver, teal, copper, rose
}

/// Fixed retro stamp used by both the live preview and the burned-in photo:
/// day, month, two-digit year — `05 11 ’26`.
/// The date-print formats a compact camera offers. The stamp is a camera
/// artifact, so the calendar is pinned to Gregorian: `Calendar.current` would
/// print a Buddhist or Islamic year for users who selected one system-wide.
/// How much glow the lens is allowed to throw. One knob for both halation and
/// diffusion: they are the same physical story (light spilling through and
/// around the lens), so a user who wants a cleaner frame should not have to
/// turn off two separate things.
enum HalationLevel: Int, CaseIterable, Identifiable {
    case off = 0, light, standard, strong, maximum
    var id: Int { rawValue }
    var scale: Double {
        switch self {
        case .off: 0
        case .light: 0.5
        case .standard: 1
        case .strong: 1.6
        case .maximum: 2.2
        }
    }
    var title: LocalizedStringResource {
        switch self {
        case .off: "Off"
        case .light: "Light"
        case .standard: "Standard"
        case .strong: "Strong"
        case .maximum: "Maximum"
        }
    }
}

/// Adds the camera's date print to an already-rendered image, for sharing a
/// frame that was saved without one.
func stampedForSharing(_ image: UIImage, camera: CCDLook, date: Date,
                       format: DateStampFormat = .dayMonthYear) -> UIImage {
    DateStampRenderer.addStamp(to: image, camera: camera, date: date, stampFormat: format)
}

enum DateStampFormat: String, CaseIterable, Identifiable {
    case dayMonthYear, yearFirst, monthDayYear, dayTime
    var id: String { rawValue }
    var title: LocalizedStringResource {
        switch self {
        case .dayMonthYear: "20 11 ’26"
        case .yearFirst: "’26 11 20"
        case .monthDayYear: "11 20 ’26"
        case .dayTime: "20 11 21:34"
        }
    }
    func text(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let day = parts.day ?? 0
        let month = parts.month ?? 0
        let year = (parts.year ?? 0) % 100
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        switch self {
        case .dayMonthYear: return String(format: "%02d %02d ’%02d", day, month, year)
        case .yearFirst: return String(format: "’%02d %02d %02d", year, month, day)
        case .monthDayYear: return String(format: "%02d %02d ’%02d", month, day, year)
        case .dayTime: return String(format: "%02d %02d %02d:%02d", day, month, hour, minute)
        }
    }
}

enum PocketDateStamp {
    static func text(for date: Date) -> String {
        DateStampFormat.dayMonthYear.text(for: date)
    }
}

enum DateStampRenderer {
    static func addStamp(to image: UIImage, camera: CCDLook, date: Date,
                         stampFormat: DateStampFormat = .dayMonthYear) -> UIImage {
        // Render into an 8-bit Display P3 CGContext matching the capture's pixel
        // dimensions (scale 1) instead of `UIGraphicsImageRenderer(.automatic)`,
        // which allocated 16-bit extended-sRGB (~96 MB) and later caused
        // `exportImage` to downgrade Display P3 stills back to sRGB.
        let scale = max(image.scale, 1)
        let width = max(Int(round(image.size.width * scale)), 1)
        let height = max(Int(round(image.size.height * scale)), 1)
        let colorSpace = image.cgImage?.colorSpace ?? ImagingColorPipeline.displayP3
        let targetCS = (colorSpace.model == .rgb) ? colorSpace : ImagingColorPipeline.displayP3
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: targetCS,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }

        // Flip to UIKit top-left coordinates for `UIImage.draw` & `NSString.draw`.
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: scale, y: -scale)

        UIGraphicsPushContext(ctx)
        image.draw(in: CGRect(origin: .zero, size: image.size))

        let text = stampFormat.text(for: date)
        let fontSize = max(14, image.size.width * 0.022)
        let stampShadow = NSShadow()
        stampShadow.shadowColor = UIColor.black.withAlphaComponent(0.78)
        stampShadow.shadowOffset = CGSize(width: 0, height: max(1.5, fontSize * 0.05))
        stampShadow.shadowBlurRadius = max(2.5, fontSize * 0.16)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .semibold),
            .foregroundColor: stampColor(camera),
            .shadow: stampShadow
        ]
        let size = text.size(withAttributes: attributes)
        let margin = image.size.width * 0.045
        text.draw(at: CGPoint(x: image.size.width - size.width - margin,
                              y: image.size.height - size.height - margin),
                  withAttributes: attributes)
        UIGraphicsPopContext()

        guard let outCG = ctx.makeImage() else { return image }
        return UIImage(cgImage: outCG, scale: scale, orientation: .up)
    }

    private static func stampColor(_ camera: CCDLook) -> UIColor {
        switch camera {
        case .amber: UIColor(red: 1, green: 0.58, blue: 0.12, alpha: 0.94)
        case .party: UIColor(red: 1, green: 0.30, blue: 0.26, alpha: 0.94)
        case .chrome: UIColor(red: 0.68, green: 0.85, blue: 1, alpha: 0.94)
        case .night: UIColor(red: 0.65, green: 1, blue: 0.74, alpha: 0.94)
        case .negative: UIColor(red: 1.0, green: 0.64, blue: 0.20, alpha: 0.96)
        case .medium: UIColor(red: 1.0, green: 0.56, blue: 0.18, alpha: 0.94)
        case .glow: UIColor(red: 1.0, green: 0.82, blue: 0.88, alpha: 0.94)
        case .compact: UIColor(red: 0.62, green: 0.88, blue: 1.0, alpha: 0.94)
        case .portrait: UIColor(red: 1.0, green: 0.78, blue: 0.84, alpha: 0.94)
        case .street: UIColor(red: 0.82, green: 0.88, blue: 0.88, alpha: 0.94)
        case .fujiNeg: UIColor(red: 1.0, green: 0.68, blue: 0.24, alpha: 0.94)
        case .fujiReala: UIColor(red: 0.96, green: 0.72, blue: 0.42, alpha: 0.94)
        case .filmLook: UIColor(red: 0.52, green: 0.82, blue: 0.98, alpha: 0.94)
        case .cinema: UIColor(red: 0.36, green: 0.92, blue: 0.80, alpha: 0.94)
        case .instant: UIColor(red: 0.94, green: 0.82, blue: 0.98, alpha: 0.94)
        case .kodak645: UIColor(red: 1.0, green: 0.78, blue: 0.34, alpha: 0.94)
        case .nostalgic: UIColor(red: 0.98, green: 0.64, blue: 0.32, alpha: 0.94)
        case .leica: UIColor(red: 0.92, green: 0.24, blue: 0.22, alpha: 0.94)
        case .seagull: UIColor(red: 0.96, green: 0.78, blue: 0.44, alpha: 0.94)
        case .pocket4: UIColor(red: 1.0, green: 0.78, blue: 0.36, alpha: 0.96)
        case .kodakGold: UIColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 0.94)
        case .mono: UIColor(white: 0.94, alpha: 0.94)
        }
    }

    private static var shadow: NSShadow {
        let value = NSShadow()
        value.shadowColor = UIColor.black.withAlphaComponent(0.65)
        value.shadowOffset = CGSize(width: 1, height: 2)
        value.shadowBlurRadius = 2
        return value
    }
}
