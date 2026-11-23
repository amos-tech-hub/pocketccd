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

        init(onFocus: @escaping (CGPoint, CGPoint) -> Void, onZoom: @escaping (CGFloat) -> Void) {
            self.onFocus = onFocus
            self.onZoom = onZoom
        }

        @objc func focus(_ recognizer: UITapGestureRecognizer) {
            guard let view = previewView else { return }
            let viewPoint = recognizer.location(in: view)
            let sensorPoint: CGPoint
            if let geometry = view.pipelineRef?.previewGeometry {
                guard let point = geometry.layerPoint(for: viewPoint, in: view.bounds) else { return }
                sensorPoint = point
            } else {
                sensorPoint = viewPoint
            }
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

/// Convert a tap in the cropped filtered image into the full native preview
/// layer. The layer then applies its camera rotation and mirroring to the POI.
struct PreviewFrameGeometry {
    let sourceSize: CGSize
    let aspectRatio: CaptureAspectRatio
    let focalCrop: CGFloat

    func layerPoint(for point: CGPoint, in bounds: CGRect) -> CGPoint? {
        guard sourceSize.width > 0, sourceSize.height > 0,
              bounds.width > 0, bounds.height > 0,
              sourceSize.width.isFinite, sourceSize.height.isFinite else { return nil }
        let crop = aspectRatio.cropRect(in: CGRect(origin: .zero, size: sourceSize), focalCrop: focalCrop)
        func fitted(_ size: CGSize) -> CGRect {
            let scale = min(bounds.width / size.width, bounds.height / size.height)
            return CGRect(x: bounds.midX - size.width * scale / 2,
                          y: bounds.midY - size.height * scale / 2,
                          width: size.width * scale, height: size.height * scale)
        }
        let displayed = fitted(crop.size)
        guard point.x >= displayed.minX, point.x <= displayed.maxX,
              point.y >= displayed.minY, point.y <= displayed.maxY else { return nil }
        let u = (crop.minX + (point.x - displayed.minX) / displayed.width * crop.width) / sourceSize.width
        let v = (crop.minY + (point.y - displayed.minY) / displayed.height * crop.height) / sourceSize.height
        let native = fitted(sourceSize)
        return CGPoint(x: native.minX + u * native.width, y: native.minY + v * native.height)
    }
}
