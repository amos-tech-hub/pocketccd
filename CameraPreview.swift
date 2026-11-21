import AVFoundation
import SwiftUI

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let pipeline: LivePreviewPipeline
    let look: CCDLook
    let aspectRatio: CaptureAspectRatio
    var focalCrop: CGFloat = 1
    let flashMode: AVCaptureDevice.FlashMode
    let colorAnchor: CaptureColorAnchor?
    let consistencyStrength: CGFloat
    let onFocus: (CGPoint, CGPoint) -> Void
    let onZoom: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFocus: onFocus, onZoom: onZoom)
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspect
        view.pipelineRef = pipeline
        pipeline.update(look: look)
        pipeline.update(aspectRatio: aspectRatio)
        pipeline.update(focalCrop: focalCrop)
        context.coordinator.focalCrop = focalCrop
        pipeline.update(flashMode: flashMode)
        pipeline.update(colorAnchor: colorAnchor, consistencyStrength: consistencyStrength)
        pipeline.setFrameHandler { [weak view] image in
            view?.display(image)
        }
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.focus(_:)))
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.zoom(_:)))
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(pinch)
        context.coordinator.previewView = view
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        context.coordinator.onFocus = onFocus
        context.coordinator.onZoom = onZoom
        pipeline.update(look: look)
        pipeline.update(aspectRatio: aspectRatio)
        pipeline.update(focalCrop: focalCrop)
        context.coordinator.focalCrop = focalCrop
        pipeline.update(flashMode: flashMode)
        pipeline.update(colorAnchor: colorAnchor, consistencyStrength: consistencyStrength)
        // The handler is installed in `makeUIView` and dropped in
        // `dismantleUIView`; re-installing it here took the pipeline lock and
        // allocated a closure on every SwiftUI update (24 fps preview state
        // included), for a handler that points at the same view anyway.
        if view.previewLayer.session !== session {
            view.previewLayer.session = session
        }
    }

    static func dismantleUIView(_ view: PreviewView, coordinator: Coordinator) {
        // Leaving the camera page must stop the per-frame CGImage work instead
        // of feeding a view that is no longer on screen.
        view.pipelineRef?.setFrameHandler(nil)
        view.clearFrame()
        coordinator.previewView = nil
    }

    @MainActor
    final class Coordinator: NSObject {
        weak var previewView: PreviewView?
        var onFocus: (CGPoint, CGPoint) -> Void
        var onZoom: (CGFloat) -> Void
        var focalCrop: CGFloat = 1

        init(onFocus: @escaping (CGPoint, CGPoint) -> Void, onZoom: @escaping (CGFloat) -> Void) {
            self.onFocus = onFocus
            self.onZoom = onZoom
        }

        @objc func focus(_ recognizer: UITapGestureRecognizer) {
            guard let view = previewView else { return }
            let viewPoint = recognizer.location(in: view)
            let factor = focalCrop.isFinite ? max(focalCrop, 1) : 1
            let sensorPoint = CGPoint(x: view.bounds.midX + (viewPoint.x - view.bounds.midX) / factor,
                                      y: view.bounds.midY + (viewPoint.y - view.bounds.midY) / factor)
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: sensorPoint)
            onFocus(devicePoint, viewPoint)
        }

        @objc func zoom(_ recognizer: UIPinchGestureRecognizer) {
            guard recognizer.state == .changed else { return }
            onZoom(recognizer.scale)
            recognizer.scale = 1
        }
    }
}

final class PreviewView: UIView {
    private let filteredImageView = UIImageView()
    private let cameraLayer = AVCaptureVideoPreviewLayer()
    weak var pipelineRef: LivePreviewPipeline?

    var previewLayer: AVCaptureVideoPreviewLayer {
        cameraLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.043, green: 0.047, blue: 0.039, alpha: 1)
        cameraLayer.videoGravity = .resizeAspect
        layer.addSublayer(cameraLayer)
        filteredImageView.contentMode = .scaleAspectFit
        filteredImageView.clipsToBounds = true
        filteredImageView.isUserInteractionEnabled = false
        addSubview(filteredImageView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cameraLayer.frame = bounds
        CATransaction.commit()
        UIView.performWithoutAnimation {
            filteredImageView.frame = bounds
        }
    }

    func display(_ image: CGImage) {
        let rendered = UIImage(cgImage: image)
        if Thread.isMainThread {
            filteredImageView.image = rendered
            cameraLayer.isHidden = true
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.filteredImageView.image = rendered
                self?.cameraLayer.isHidden = true
            }
        }
    }

    func clearFrame() {
        filteredImageView.image = nil
        // Show the native preview again if the filtered frame disappears.
        cameraLayer.isHidden = false
    }
}
