@preconcurrency import AVFoundation
@preconcurrency import CoreImage
import UIKit

/// Real-time CCD video recorder that encodes already-graded live preview frames
/// (including active CCDLook, CustomRecipe, and retro date stamp) alongside
/// synced microphone audio into an H.264/AAC MP4 file.
final class CCDVideoRecorder: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let writeQueue = DispatchQueue(label: "work.doublenine.pocketccd.video-writer", qos: .userInitiated)
    private let ciContext = CCDLook.sharedRenderContext

    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var audioInput: AVAssetWriterInput?
    private var outputURL: URL?
    private var sessionStarted = false
    private var isRecordingFlag = false
    private var isRenderingFrame = false
    private var startTime: CMTime = .invalid
    private var targetSize: CGSize = CGSize(width: 1080, height: 1440)
    private var dateStampEnabled = true
    private var dateStampImage: CIImage?
    private var dateStampSize: CGSize = .zero

    var isRecording: Bool {
        lock.withLock { isRecordingFlag }
    }

    func start(
        quality: CCDVideoQuality,
        aspectRatio: CaptureAspectRatio,
        dateStamp: Bool,
        hasAudio: Bool
    ) throws -> URL {
        let width: Int
        let height: Int
        let baseH = quality.targetHeight
        switch aspectRatio {
        case .square:
            width = Self.even(baseH)
            height = Self.even(baseH)
        case .fourFive:
            width = Self.even(Int(round(Double(baseH) * 4.0 / 5.0)))
            height = Self.even(baseH)
        case .sixteenNine:
            width = Self.even(Int(round(Double(baseH) * 9.0 / 16.0)))
            height = Self.even(baseH)
        case .fourThree:
            width = Self.even(Int(round(Double(baseH) * 3.0 / 4.0)))
            height = Self.even(baseH)
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PocketCCD-REC-\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: url)

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: quality.averageBitRate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ],
        ]
        let vInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        vInput.expectsMediaDataInRealTime = true
        let pixelAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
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
                AVSampleRateKey: 44_100,
                AVEncoderBitRateKey: 96_000,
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
        let stamp = dateStamp ? Self.makeDateStampOverlay(canvasSize: size) : nil

        lock.withLock {
            self.writer = writer
            self.videoInput = vInput
            self.adaptor = adaptor
            self.audioInput = aInput
            self.outputURL = url
            self.sessionStarted = false
            self.startTime = .invalid
            self.targetSize = size
            self.dateStampEnabled = dateStamp
            self.dateStampImage = stamp
            self.dateStampSize = size
            self.isRenderingFrame = false
            self.isRecordingFlag = true
        }
        return url
    }

    func appendVideoFrame(_ image: CIImage, timestamp: CMTime) {
        // Backpressure guard: drop incoming frames if the previous GPU render
        // is still in flight so `writeQueue` never piles up camera pixel buffers.
        let claimed = lock.withLock { () -> Bool in
            guard isRecordingFlag, !isRenderingFrame else { return false }
            isRenderingFrame = true
            return true
        }
        guard claimed else { return }

        writeQueue.async { [weak self] in
            guard let self else { return }
            defer { self.lock.withLock { self.isRenderingFrame = false } }
            let state = self.lock.withLock {
                (self.isRecordingFlag, self.writer, self.videoInput, self.adaptor, self.targetSize, self.dateStampImage)
            }
            guard state.0, let writer = state.1, let vInput = state.2, let adaptor = state.3,
                  writer.status == .writing, vInput.isReadyForMoreMediaData else { return }

            let started = self.lock.withLock { () -> Bool in
                if !self.sessionStarted {
                    self.sessionStarted = true
                    self.startTime = timestamp
                    writer.startSession(atSourceTime: timestamp)
                }
                return true
            }
            guard started, let pool = adaptor.pixelBufferPool else { return }

            var pixelBuffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess,
                  let buffer = pixelBuffer else { return }

            let target = state.4
            let extent = image.extent
            guard extent.width > 1, extent.height > 1 else { return }
            let scale = max(target.width / extent.width, target.height / extent.height)
            let scaled = image
                .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
                .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let cropX = max(0, (scaled.extent.width - target.width) * 0.5)
            let cropY = max(0, (scaled.extent.height - target.height) * 0.5)
            var frame = scaled
                .cropped(to: CGRect(x: cropX, y: cropY, width: target.width, height: target.height))
                .transformed(by: CGAffineTransform(translationX: -cropX, y: -cropY))

            if let stamp = state.5 {
                frame = stamp.composited(over: frame)
            }

            self.ciContext.render(
                frame,
                to: buffer,
                bounds: CGRect(origin: .zero, size: target),
                colorSpace: ImagingColorPipeline.output
            )
            adaptor.append(buffer, withPresentationTime: timestamp)
        }
    }

    private struct UncheckedBox<T>: @unchecked Sendable { let value: T }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let shouldWrite = lock.withLock { isRecordingFlag && sessionStarted }
        guard shouldWrite else { return }
        let boxed = UncheckedBox(value: sampleBuffer)
        writeQueue.async { [weak self] in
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
            isRenderingFrame = false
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
            writeQueue.async {
                boxedVideo.value?.markAsFinished()
                boxedAudio.value?.markAsFinished()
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

    private static func even(_ value: Int) -> Int {
        max(2, value - (value % 2))
    }

    private static func makeDateStampOverlay(canvasSize: CGSize) -> CIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let stamp = Date().formatted(.dateTime.day(.twoDigits).month(.twoDigits).year(.twoDigits))
            .replacingOccurrences(of: "/", with: " ")
        let fontSize = max(18, round(canvasSize.width * 0.044))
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
            let padX = canvasSize.width * 0.055
            let padY = canvasSize.height * 0.045
            ns.draw(
                at: CGPoint(x: canvasSize.width - sz.width - padX, y: canvasSize.height - sz.height - padY),
                withAttributes: attrs
            )
        }
        guard let cg = img.cgImage else { return nil }
        return CIImage(cgImage: cg)
    }
}
