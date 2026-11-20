@preconcurrency import AVFoundation
import CoreImage
import UIKit

/// All mutable capture state is confined to `queue`. The unchecked conformance
/// bridges AVFoundation/GCD APIs that do not yet express that executor contract.
final class DualMemoryController: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    static var isSimultaneousSupported: Bool { AVCaptureMultiCamSession.isMultiCamSupported }

    private let queue = DispatchQueue(label: "app.pocketccd.dualmemory")
    private var session: AVCaptureMultiCamSession?
    private var rearOutput: AVCapturePhotoOutput?
    private var frontOutput: AVCapturePhotoOutput?
    private var rearPhoto: CapturedPhoto?
    private var frontPhoto: CapturedPhoto?
    private var continuation: CheckedContinuation<(rear: CapturedPhoto, front: CapturedPhoto), Error>?
    private var isCapturing = false

    private nonisolated static let captureContext = CIContext(options: [.cacheIntermediates: false])

    func capture() async throws -> (rear: CapturedPhoto, front: CapturedPhoto) {
        guard Self.isSimultaneousSupported else { throw CameraIssue.configurationFailed }
        let accepted = await withCheckedContinuation { continuation in
            queue.async { [self] in
                guard !isCapturing else {
                    continuation.resume(returning: false)
                    return
                }
                isCapturing = true
                continuation.resume(returning: true)
            }
        }
        guard accepted else { throw CameraIssue.captureFailed }
        do {
            try await configureAndStart()
        } catch {
            queue.async { [self] in isCapturing = false }
            throw error
        }
        return try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                self.continuation = continuation
                // One output can silently skip its delegate when MultiCam is
                // resource-starved; fail instead of hanging the main camera.
                queue.asyncAfter(deadline: .now() + 6) { [weak self] in
                    guard let self, self.continuation != nil else { return }
                    self.finish(with: .failure(CameraIssue.captureFailed))
                }
                self.rearPhoto = nil
                self.frontPhoto = nil
                guard let rearOutput, let frontOutput else {
                    finish(with: .failure(CameraIssue.configurationFailed))
                    return
                }
                rearOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
                frontOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }

    private func configureAndStart() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [self] in
                if let existing = self.session,
                   self.rearOutput != nil,
                   self.frontOutput != nil {
                    if !existing.isRunning { existing.startRunning() }
                    if existing.isRunning {
                        continuation.resume()
                        return
                    }
                    // Media services may have invalidated the cached fixture.
                    self.session = nil
                    self.rearOutput = nil
                    self.frontOutput = nil
                }

                let session = AVCaptureMultiCamSession()
                session.beginConfiguration()
                defer { session.commitConfiguration() }
                session.sessionPreset = .photo
                guard
                    let rearDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                    let frontDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
                    let rearInput = try? AVCaptureDeviceInput(device: rearDevice),
                    let frontInput = try? AVCaptureDeviceInput(device: frontDevice)
                else {
                    continuation.resume(throwing: CameraIssue.configurationFailed)
                    return
                }

                let rearOutput = AVCapturePhotoOutput()
                let frontOutput = AVCapturePhotoOutput()
                guard session.canAddInput(rearInput), session.canAddInput(frontInput),
                      session.canAddOutput(rearOutput), session.canAddOutput(frontOutput) else {
                    continuation.resume(throwing: CameraIssue.configurationFailed)
                    return
                }
                session.addInputWithNoConnections(rearInput)
                session.addInputWithNoConnections(frontInput)
                session.addOutputWithNoConnections(rearOutput)
                session.addOutputWithNoConnections(frontOutput)

                guard let rearPort = rearInput.ports.first(where: { $0.mediaType == .video }),
                      let frontPort = frontInput.ports.first(where: { $0.mediaType == .video }) else {
                    continuation.resume(throwing: CameraIssue.configurationFailed)
                    return
                }
                let rearConnection = AVCaptureConnection(inputPorts: [rearPort], output: rearOutput)
                let frontConnection = AVCaptureConnection(inputPorts: [frontPort], output: frontOutput)
                guard session.canAddConnection(rearConnection), session.canAddConnection(frontConnection) else {
                    continuation.resume(throwing: CameraIssue.configurationFailed)
                    return
                }
                session.addConnection(rearConnection)
                session.addConnection(frontConnection)
                self.session = session
                self.rearOutput = rearOutput
                self.frontOutput = frontOutput
                session.startRunning()
                guard session.isRunning else {
                    continuation.resume(throwing: CameraIssue.configurationFailed)
                    return
                }
                continuation.resume()
            }
        }
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        queue.async { [self] in
            if let error { finish(with: .failure(error)); return }
            let encoded = photo.fileDataRepresentation()
            let decoded: UIImage? = photo.pixelBuffer.flatMap { buffer in
                let orientation = (photo.metadata[kCGImagePropertyOrientation as String] as? NSNumber)
                    .flatMap { CGImagePropertyOrientation(rawValue: $0.uint32Value) } ?? .right
                let source = CIImage(cvPixelBuffer: buffer).oriented(orientation)
                guard let cgImage = Self.captureContext.createCGImage(source, from: source.extent) else { return nil }
                return UIImage(cgImage: cgImage)
            }
            guard let image = decoded ?? encoded.flatMap({ UIImage(data: $0) }) else {
                finish(with: .failure(CameraIssue.captureFailed)); return
            }
            let captured = CapturedPhoto(image: image, originalData: encoded)
            if output === rearOutput { rearPhoto = captured }
            if output === frontOutput { frontPhoto = captured }
            if let rearPhoto, let frontPhoto { finish(with: .success((rearPhoto, frontPhoto))) }
        }
    }

    private func finish(with result: Result<(rear: CapturedPhoto, front: CapturedPhoto), Error>) {
        session?.stopRunning()
        isCapturing = false
        continuation?.resume(with: result)
        continuation = nil
    }
}
