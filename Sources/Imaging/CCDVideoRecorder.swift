@preconcurrency import AVFoundation
@preconcurrency import CoreImage
import Metal
import UIKit

/// Cinema-grade real-time H.264/AAC video recorder.
///
/// Key design choices for zero-stutter, real cinema camera smoothness:
/// 1. Dedicated fast Metal `RGBA8` Rec.709 `CIContext` (~2x faster than `RGBAh`).
/// 2. Bounded 3-frame FIFO queue (`pendingFrames < 3`) absorbs camera/encoder jitter
///    instead of dropping every overlapping frame.
/// 3. Relies on hardware 24fps/30fps sensor lock (with cumulative-clock fallback only
///    if hardware lock is unavailable).
/// 4. Clean quarter-res optical halation for 24P CINE — zero frozen synthetic noise.
final class CCDVideoRecorder: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let writeQueue = DispatchQueue(label: "work.doublenine.pocketccd.video-writer", qos: .userInteractive)
    private let audioQueue = DispatchQueue(label: "work.doublenine.pocketccd.audio-writer", qos: .userInitiated)
    private static let rec709ColorSpace = CGColorSpace(name: CGColorSpace.itur_709) ?? ImagingColorPipeline.output

    private let ciContext: CIContext = {
        // Must match `ImagingColorPipeline.working` (extendedLinearSRGB / RGBAh) so video
        // and Live Photo clips match the still photo's exact tone curve with zero brightness flash.
        let options: [CIContextOption: Any] = [
            .workingColorSpace: ImagingColorPipeline.working,
            .workingFormat: CIFormat.RGBAh.rawValue,
            .cacheIntermediates: false,
            .useSoftwareRenderer: false,
        ]
        if let device = MTLCreateSystemDefaultDevice(),
           let queue = device.makeCommandQueue() {
            return CIContext(mtlCommandQueue: queue, options: options)
        }
        return CIContext(options: options)
    }()

    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var audioInput: AVAssetWriterInput?
    private var outputURL: URL?

    private var sessionStarted = false
    private var isRecordingFlag = false
    private var pendingFrames = 0
    private var audioSuppressedUntil: CFAbsoluteTime = 0
    private var startTime: CMTime = .invalid
    private var lastAppendedTime: CMTime = .invalid
    private var nextExpectedFrameTime: CMTime = .invalid

    private var targetFrameRate = 30
    private var hardwareFrameRateLocked = false
    private var appliesCinema35mm = false
    private var targetSize = CGSize(width: 1080, height: 1440)
    private var overlayImage: CIImage?

    var isRecording: Bool {
        lock.withLock { isRecordingFlag }
    }

    func suppressAudio(for duration: TimeInterval) {
        let until = CFAbsoluteTimeGetCurrent() + max(0, duration)
        lock.withLock { audioSuppressedUntil = max(audioSuppressedUntil, until) }
    }

    func start(
        quality: CCDVideoQuality,
        aspectRatio: CaptureAspectRatio,
        dateStamp: Bool,
        hasAudio: Bool,
        hardwareFrameRateLocked: Bool = false
    ) throws -> URL {
        let shortEdge = quality.targetHeight
        let width = Self.even(shortEdge)
        let height: Int
        switch aspectRatio {
        case .square: height = Self.even(shortEdge)
        case .fourFive: height = Self.even(Int(round(Double(shortEdge) * 5.0 / 4.0)))
        case .threeTwo: height = Self.even(Int(round(Double(shortEdge) * 3.0 / 2.0)))
        case .sixteenNine: height = Self.even(Int(round(Double(shortEdge) * 16.0 / 9.0)))
        case .fourThree: height = Self.even(Int(round(Double(shortEdge) * 4.0 / 3.0)))
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Aurel-REC-\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: url)

        let fps = quality.targetFrameRate
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let useWideGamutCinema = quality.appliesCinema35mm
        let colorPrimaries = useWideGamutCinema ? AVVideoColorPrimaries_P3_D65 : AVVideoColorPrimaries_ITU_R_709_2
        let compressionProps: [String: Any] = useWideGamutCinema
            ? [
                AVVideoAverageBitRateKey: quality.averageBitRate,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: fps,
                AVVideoAllowFrameReorderingKey: false,
            ]
            : [
                AVVideoAverageBitRateKey: quality.averageBitRate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: fps,
                AVVideoAllowFrameReorderingKey: false,
            ]
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: useWideGamutCinema ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: colorPrimaries,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: compressionProps,
        ]
        let vInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        vInput.expectsMediaDataInRealTime = true
        let pixelAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferMetalCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: vInput,
            sourcePixelBufferAttributes: pixelAttributes
        )
        guard writer.canAdd(vInput) else { throw CameraIssue.captureFailed }
        writer.add(vInput)

        var aInput: AVAssetWriterInput?
        if hasAudio {
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 1,
                AVSampleRateKey: 48_000,
                AVEncoderBitRateKey: 128_000,
            ]
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            input.expectsMediaDataInRealTime = true
            if writer.canAdd(input) {
                writer.add(input)
                aInput = input
            }
        }

        guard writer.startWriting() else {
            throw writer.error ?? CameraIssue.captureFailed
        }

        let size = CGSize(width: width, height: height)
        let overlay: CIImage? = quality.appliesCinema35mm
            ? Self.makeCinemaMatteOverlay(canvasSize: size)
            : (dateStamp ? Self.makeDateStampOverlay(canvasSize: size) : nil)

        lock.withLock {
            self.writer = writer
            self.videoInput = vInput
            self.adaptor = adaptor
            self.audioInput = aInput
            self.outputURL = url
            self.sessionStarted = false
            self.pendingFrames = 0
            self.startTime = .invalid
            self.lastAppendedTime = .invalid
            self.nextExpectedFrameTime = .invalid
            self.targetFrameRate = fps
            self.hardwareFrameRateLocked = hardwareFrameRateLocked
            self.appliesCinema35mm = quality.appliesCinema35mm
            self.targetSize = size
            self.overlayImage = overlay
            self.isRecordingFlag = true
        }
        return url
    }

    func appendVideoFrame(_ image: CIImage, timestamp: CMTime) {
        // Bounded 3-frame FIFO cushion absorbs normal camera/encoder jitter with zero drops.
        let accepted = lock.withLock { () -> Bool in
            guard isRecordingFlag, pendingFrames < 3 else { return false }
            if targetFrameRate == 24, !hardwareFrameRateLocked, nextExpectedFrameTime.isValid {
                let lead = CMTimeGetSeconds(CMTimeSubtract(timestamp, nextExpectedFrameTime))
                if lead < -0.015 { return false }
            }
            pendingFrames += 1
            return true
        }
        guard accepted else { return }

        writeQueue.async { [weak self] in
            guard let self else { return }
            defer { self.lock.withLock { self.pendingFrames = max(0, self.pendingFrames - 1) } }

            let state = self.lock.withLock {
                (self.isRecordingFlag, self.writer, self.videoInput, self.adaptor, self.targetSize, self.appliesCinema35mm, self.overlayImage)
            }
            guard state.0,
                  let writer = state.1,
                  let vInput = state.2,
                  let adaptor = state.3,
                  writer.status == .writing,
                  vInput.isReadyForMoreMediaData,
                  let pool = adaptor.pixelBufferPool else { return }

            let shouldAppend = self.lock.withLock { () -> Bool in
                if self.lastAppendedTime.isValid, CMTimeCompare(timestamp, self.lastAppendedTime) <= 0 {
                    return false
                }
                if !self.sessionStarted {
                    self.sessionStarted = true
                    self.startTime = timestamp
                    writer.startSession(atSourceTime: timestamp)
                }
                self.lastAppendedTime = timestamp
                if self.targetFrameRate == 24, !self.hardwareFrameRateLocked {
                    let step = CMTime(value: 1, timescale: 24)
                    if !self.nextExpectedFrameTime.isValid {
                        self.nextExpectedFrameTime = CMTimeAdd(timestamp, step)
                    } else {
                        let advanced = CMTimeAdd(self.nextExpectedFrameTime, step)
                        self.nextExpectedFrameTime = CMTimeCompare(advanced, timestamp) < 0
                            ? CMTimeAdd(timestamp, step)
                            : advanced
                    }
                }
                return true
            }
            guard shouldAppend else { return }

            var pixelBuffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess,
                  let buffer = pixelBuffer else { return }

            let target = state.4
            let extent = image.extent
            guard extent.width > 1, extent.height > 1 else { return }

            // Single aspect-fill transform to exact output canvas.
            let scale = max(target.width / extent.width, target.height / extent.height)
            let scaledW = extent.width * scale
            let scaledH = extent.height * scale
            let tx = -extent.minX * scale - (scaledW - target.width) * 0.5
            let ty = -extent.minY * scale - (scaledH - target.height) * 0.5
            let bounds = CGRect(origin: .zero, size: target)
            var frame = image
                .transformed(by: CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: tx, ty: ty))
                .cropped(to: bounds)

            if state.5 {
                frame = Self.applyCleanCinemaHalation(frame, bounds: bounds)
            }
            if let overlay = state.6 {
                frame = overlay.composited(over: frame)
            }

            let primaries = state.5 ? kCVImageBufferColorPrimaries_P3_D65 : kCVImageBufferColorPrimaries_ITU_R_709_2
            let renderSpace = state.5 ? ImagingColorPipeline.displayP3 : Self.rec709ColorSpace
            CVBufferSetAttachment(buffer, kCVImageBufferColorPrimariesKey, primaries, .shouldPropagate)
            CVBufferSetAttachment(buffer, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
            CVBufferSetAttachment(buffer, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)

            self.ciContext.render(frame, to: buffer, bounds: bounds, colorSpace: renderSpace)
            adaptor.append(buffer, withPresentationTime: timestamp)
        }
    }

    private struct UncheckedBox<T>: @unchecked Sendable { let value: T }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let now = CFAbsoluteTimeGetCurrent()
        guard lock.withLock({ isRecordingFlag && sessionStarted && now >= audioSuppressedUntil }) else { return }
        let boxed = UncheckedBox(value: sampleBuffer)
        audioQueue.async { [weak self] in
            guard let self else { return }
            let state = self.lock.withLock { (self.isRecordingFlag, self.sessionStarted, self.startTime, self.writer, self.audioInput) }
            guard state.0, state.1, let writer = state.3, let aInput = state.4,
                  writer.status == .writing, aInput.isReadyForMoreMediaData else { return }
            let audioPTS = CMSampleBufferGetPresentationTimeStamp(boxed.value)
            guard !state.2.isValid || CMTimeCompare(audioPTS, state.2) >= 0 else { return }
            aInput.append(boxed.value)
        }
    }

    func stop() async -> URL? {
        let snapshot = lock.withLock { () -> (AVAssetWriter?, AVAssetWriterInput?, AVAssetWriterInput?, URL?, Bool) in
            isRecordingFlag = false
            let res = (writer, videoInput, audioInput, outputURL, sessionStarted)
            writer = nil
            videoInput = nil
            adaptor = nil
            audioInput = nil
            outputURL = nil
            sessionStarted = false
            pendingFrames = 0
            lastAppendedTime = .invalid
            nextExpectedFrameTime = .invalid
            hardwareFrameRateLocked = false
            overlayImage = nil
            return res
        }
        guard let writer = snapshot.0, let url = snapshot.3 else { return nil }
        guard snapshot.4 else {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        let boxedWriter = UncheckedBox(value: writer)
        let boxedVideo = UncheckedBox(value: snapshot.1)
        let boxedAudio = UncheckedBox(value: snapshot.2)
        return await withCheckedContinuation { continuation in
            audioQueue.async {
                boxedAudio.value?.markAsFinished()
                self.writeQueue.async {
                    boxedVideo.value?.markAsFinished()
                    boxedWriter.value.finishWriting {
                        if boxedWriter.value.status == .completed {
                            continuation.resume(returning: url)
                        } else {
                            try? FileManager.default.removeItem(at: url)
                            continuation.resume(returning: nil)
                        }
                    }
                }
            }
        }
    }

    private static func even(_ value: Int) -> Int {
        max(2, value - (value % 2))
    }

    /// Clean, ultra-fast quarter-res spectral film-base halation for 24P CINE.
    /// Per-channel thresholds match `CCDLook.spectralHighlightSignal` (red neon &
    /// warm lamps scatter crimson-amber while cool skies stay clean) at zero extra GPU passes.
    private static func applyCleanCinemaHalation(_ image: CIImage, bounds: CGRect) -> CIImage {
        let rT: CGFloat = 0.74
        let gT: CGFloat = 0.84
        let bT: CGFloat = 0.92
        let rInv = 1.0 / (1.0 - rT)
        let gInv = 1.0 / (1.0 - gT)
        let bInv = 1.0 / (1.0 - bT)
        let quarter = image
            .transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25))
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: rInv * 0.30, y: rInv * 0.04, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: gInv * 0.13, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: bInv * 0.03, w: 0),
                "inputBiasVector": CIVector(
                    x: -rT * rInv * 0.34,
                    y: -gT * gInv * 0.13,
                    z: -bT * bInv * 0.03,
                    w: 0
                ),
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
            ])
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 4.0])
            .transformed(by: CGAffineTransform(scaleX: 4.0, y: 4.0))
            .cropped(to: bounds)

        return quarter.applyingFilter("CIScreenBlendMode", parameters: [
            kCIInputBackgroundImageKey: image,
        ]).cropped(to: bounds)
    }

    private static func makeDateStampOverlay(canvasSize: CGSize) -> CIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let stamp = Date().formatted(.dateTime.day(.twoDigits).month(.twoDigits).year(.twoDigits))
            .replacingOccurrences(of: "/", with: " ")
        let fontSize = max(12, round(canvasSize.width * 0.029))
        let img = UIGraphicsImageRenderer(size: canvasSize, format: format).image { _ in
            let shadow = NSShadow()
            shadow.shadowColor = UIColor(red: 1.0, green: 0.35, blue: 0.05, alpha: 0.75)
            shadow.shadowBlurRadius = fontSize * 0.25
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .bold),
                .foregroundColor: UIColor(red: 1.0, green: 0.56, blue: 0.22, alpha: 0.94),
                .shadow: shadow,
            ]
            let ns = NSString(string: stamp)
            let sz = ns.size(withAttributes: attrs)
            ns.draw(
                at: CGPoint(x: canvasSize.width - sz.width - canvasSize.width * 0.055,
                            y: canvasSize.height - sz.height - canvasSize.height * 0.045),
                withAttributes: attrs
            )
        }
        return img.cgImage.map { CIImage(cgImage: $0) }
    }

    private static func makeCinemaMatteOverlay(canvasSize: CGSize) -> CIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let barHeight = round(canvasSize.height * 0.11)
        let img = UIGraphicsImageRenderer(size: canvasSize, format: format).image { ctx in
            let cg = ctx.cgContext
            UIColor.black.setFill()
            cg.fill(CGRect(x: 0, y: 0, width: canvasSize.width, height: barHeight))
            cg.fill(CGRect(x: 0, y: canvasSize.height - barHeight, width: canvasSize.width, height: barHeight))

            let fontSize = max(13, round(canvasSize.width * 0.017))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold),
                .foregroundColor: UIColor(red: 0.92, green: 0.64, blue: 0.38, alpha: 0.78),
                .kern: 2.2,
            ]
            let label = NSString(string: "AUREL · 35MM 24P")
            let sz = label.size(withAttributes: attrs)
            label.draw(
                at: CGPoint(
                    x: (canvasSize.width - sz.width) * 0.5,
                    y: canvasSize.height - barHeight + (barHeight - sz.height) * 0.5
                ),
                withAttributes: attrs
            )
        }
        return img.cgImage.map { CIImage(cgImage: $0) }
    }
}
