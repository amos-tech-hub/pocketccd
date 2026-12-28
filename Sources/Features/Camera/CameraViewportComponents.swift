import AVFoundation
import SwiftUI
import UIKit

struct CameraViewport: View {
    let session: AVCaptureSession
    let pipeline: LivePreviewPipeline
    let look: CCDLook
    let aspectRatio: CaptureAspectRatio
    let flashMode: AVCaptureDevice.FlashMode
    let colorAnchor: CaptureColorAnchor?
    let consistencyStrength: CGFloat
    let gridEnabled: Bool
    let focusPoint: CGPoint?
    let isAEAFlocked: Bool
    let exposureBias: Float
    let isDraggingExposure: Bool
    let zoomFactor: CGFloat
    let calibrationScene: CalibrationScene?
    let calibrationCount: Int
    let dateStampEnabled: Bool
    let dateStampFormat: DateStampFormat
    let focalCrop: CGFloat
    let vintageLcdPreviewEnabled: Bool
    let isTrial: Bool
    let onFocus: (CGPoint, CGPoint) -> Void
    let onLockAEAF: (CGPoint, CGPoint) -> Void
    let onZoom: (CGFloat) -> Void
    let onExposureDrag: (CGFloat, Bool) -> Void
    var onSwipeLook: (Int) -> Void = { _ in }
    let onCycleAspectRatio: () -> Void
    let availableLenses: [CameraLens]
    let selectedLens: CameraLens
    var telephotoMultiplier: Int = 3
    let isFrontCamera: Bool
    let isRecordingVideo: Bool
    let selfieFillColor: SelfieFillColor
    let onLens: (CameraLens) -> Void
    let onSelectSelfieFill: (SelfieFillColor) -> Void

    /// Height of the middle slot the chrome leaves between the status chip and
    /// the control panel, in the shared `cameraSpace`. `.zero` until the first
    /// layout pass reports it.
    let availableArea: CGRect

    var body: some View {
        GeometryReader { proxy in
            let container = proxy.frame(in: .named(CameraScreen.cameraSpace))
            let slot = availableArea.isEmpty
                ? CGRect(origin: container.origin, size: proxy.size)
                : availableArea
            let fitted = ViewfinderGeometry.fittedRect(in: slot, aspect: aspectRatio.portraitValue)
            // Center the rounded optical viewfinder cleanly inside the slot so
            // top and bottom breathing space over AurelAmbientBackground stays
            // balanced across 4:3, 1:1 (4A Twin), and 16:9 with zero black bar.
            let image = CGRect(
                x: slot.midX - fitted.width / 2,
                y: slot.midY - fitted.height / 2,
                width: fitted.width,
                height: fitted.height
            )
            CameraPreview(
                session: session,
                pipeline: pipeline,
                look: look,
                aspectRatio: aspectRatio,
                focalCrop: focalCrop,
                flashMode: flashMode,
                colorAnchor: colorAnchor,
                consistencyStrength: consistencyStrength,
                onFocus: { devicePoint, viewPoint in
                    onFocus(devicePoint, viewPoint)
                },
                onLockAEAF: { devicePoint, viewPoint in
                    onLockAEAF(devicePoint, viewPoint)
                },
                onZoom: onZoom,
                onExposureDrag: onExposureDrag,
                onSwipeLook: onSwipeLook,
                canDragExposure: focusPoint != nil
            )
                .transaction { transaction in
                    transaction.animation = nil
                }
                // The pipeline crops before metering and rendering, just as
                // the saved still does; no second display-only zoom.
                .frame(width: image.width, height: image.height)
                .overlay {
                    // Everything here is drawn against the photo's real rect, so
                    // the brackets can no longer drift away from the frame they
                    // are supposed to be framing.
                    ZStack {
                        if gridEnabled { CompositionGrid() }
                        if vintageLcdPreviewEnabled { VintageLcdScanlineOverlay() }
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(.white.opacity(0.12), lineWidth: 0.6)
                        if isTrial {
                            VStack {
                                HStack {
                                    Spacer(minLength: 0)
                                    Text("TRIAL")
                                        .pocketHUDFont(8, weight: .bold, design: .monospaced)
                                        .tracking(1.2)
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 8)
                                        .frame(height: 20)
                                        .background(Color.black.opacity(0.48), in: Capsule())
                                        .overlay { Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.6) }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(14)
                        }
                        if dateStampEnabled {
                            VStack {
                                Spacer(minLength: 0)
                                HStack {
                                    Spacer(minLength: 0)
                                    Text(verbatim: dateStampFormat.text(for: .now))
                                        .pocketHUDFont(10.5, weight: .bold, design: .monospaced)
                                        .tracking(1.4)
                                        .foregroundStyle(CameraTheme.color(for: look.accent))
                                        .shadow(color: .black.opacity(0.6), radius: 3, x: 0, y: 1)
                                }
                                // Sits above the bottom-right bracket arm so
                                // the stamp and the corner never overlap.
                                .padding(.trailing, 22)
                                .padding(.bottom, 46)
                            }
                        }
                    }
                }
                .overlay(alignment: .bottom) {
                    HStack(spacing: 6) {
                        if !isFrontCamera && availableLenses.count > 1 {
                            HStack(spacing: 2) {
                                ForEach(availableLenses) { lens in
                                    let isSelected = lens == selectedLens
                                    Button {
                                        onLens(lens)
                                        UISelectionFeedbackGenerator().selectionChanged()
                                    } label: {
                                        let label = lens.displayLabel(telephotoMultiplier: telephotoMultiplier)
                                        Text(verbatim: label)
                                            .pocketHUDFont(9.5, weight: isSelected ? .bold : .medium, design: .monospaced)
                                            .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.66))
                                            .frame(minWidth: 34, minHeight: 24)
                                            .padding(.horizontal, 5)
                                            .background(isSelected ? Color.white.opacity(0.24) : Color.clear, in: Capsule())
                                            .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Lens \(lens.displayLabel(telephotoMultiplier: telephotoMultiplier))")
                                }
                            }
                            .padding(3)
                            .background(Color.black.opacity(0.48), in: Capsule())
                            .overlay { Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.75) }
                        }

                        if isFrontCamera && !isRecordingVideo {
                            HStack(spacing: 8) {
                                ForEach(SelfieFillColor.allCases) { color in
                                    Button {
                                        onSelectSelfieFill(color)
                                        UISelectionFeedbackGenerator().selectionChanged()
                                    } label: {
                                        Circle()
                                            .fill(color.swiftUIColor)
                                            .frame(width: 15, height: 15)
                                            .overlay {
                                                Circle().stroke(
                                                    selfieFillColor == color ? CameraTheme.accent : Color.white.opacity(0.35),
                                                    lineWidth: selfieFillColor == color ? 2 : 0.8
                                                )
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background(Color.black.opacity(0.48), in: Capsule())
                            .overlay { Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.75) }
                        }
                    }
                    .padding(.bottom, 12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(alignment: .top) {
                    HStack(spacing: 6) {
                        ViewfinderAspectChip(aspectRatio: aspectRatio, action: onCycleAspectRatio)
                        if isAEAFlocked {
                            Text("AE/AF LOCK")
                                .pocketHUDFont(8.5, weight: .bold, design: .monospaced)
                                .tracking(0.8)
                                .foregroundStyle(.black)
                                .padding(.horizontal, 9)
                                .frame(height: 24)
                                .background(CameraTheme.accent, in: Capsule())
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(.top, 10)
                }
                .overlay(alignment: .bottomLeading) {
                    if let calibrationScene {
                        CalibrationCaptureBadge(scene: calibrationScene, count: calibrationCount)
                    }
                }
                .overlay {
                    if let focusPoint {
                        FocusReticle(
                            isLocked: isAEAFlocked,
                            exposureBias: exposureBias,
                            showExposureIndicator: isDraggingExposure || abs(exposureBias) > 0.05
                        )
                        .position(focusPoint)
                        .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottom) {
                    if zoomFactor > 1.01 {
                        Text(verbatim: "\(Double(zoomFactor).formatted(.number.precision(.fractionLength(1))))×")
                            .pocketHUDFont(9, weight: .bold, design: .monospaced)
                            .tracking(0.8)
                            .foregroundStyle(CameraTheme.ink)
                            .padding(.horizontal, 10)
                            .frame(height: 24)
                            .background(Color.black.opacity(0.48), in: Capsule())
                            .overlay { Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.75) }
                            .padding(.bottom, 44)
                            .allowsHitTesting(false)
                    }
                }
                .position(
                    x: image.midX - container.minX,
                    y: image.midY - container.minY
                )
        }
        .ignoresSafeArea()
    }

}

/// Reports the middle slot the chrome leaves for the viewfinder.
struct ViewfinderAreaKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if !next.isEmpty { value = next }
    }
}

private struct CompositionGrid: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                for index in 1 ... 2 {
                    let x = proxy.size.width * CGFloat(index) / 3
                    let y = proxy.size.height * CGFloat(index) / 3
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: proxy.size.height))
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                }
            }
            .stroke(.white.opacity(0.20), lineWidth: 0.6)
        }
        .allowsHitTesting(false)
    }
}

private struct VintageLcdScanlineOverlay: View {
    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                let spacing: CGFloat = 3.0
                var y: CGFloat = 0
                while y < size.height {
                    let path = Path { p in
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(path, with: .color(.black.opacity(0.12)), lineWidth: 0.5)
                    y += spacing
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ViewfinderCorners: View {
    var body: some View {
        GeometryReader { proxy in
            let inset: CGFloat = 16
            let length: CGFloat = 24
            Path { path in
                let minX = inset
                let minY = inset
                let maxX = proxy.size.width - inset
                let maxY = proxy.size.height - inset
                path.move(to: CGPoint(x: minX, y: minY + length))
                path.addLine(to: CGPoint(x: minX, y: minY))
                path.addLine(to: CGPoint(x: minX + length, y: minY))
                path.move(to: CGPoint(x: maxX - length, y: minY))
                path.addLine(to: CGPoint(x: maxX, y: minY))
                path.addLine(to: CGPoint(x: maxX, y: minY + length))
                path.move(to: CGPoint(x: minX, y: maxY - length))
                path.addLine(to: CGPoint(x: minX, y: maxY))
                path.addLine(to: CGPoint(x: minX + length, y: maxY))
                path.move(to: CGPoint(x: maxX - length, y: maxY))
                path.addLine(to: CGPoint(x: maxX, y: maxY))
                path.addLine(to: CGPoint(x: maxX, y: maxY - length))
            }
            .stroke(.white.opacity(0.50), style: StrokeStyle(lineWidth: 1, lineCap: .square))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct ViewfinderAspectChip: View {
    let aspectRatio: CaptureAspectRatio
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: aspectRatio.rawValue)
                .pocketHUDFont(9.5, weight: .bold, design: .monospaced)
                .tracking(0.8)
                .foregroundStyle(CameraTheme.ink)
                .padding(.horizontal, 11)
                .frame(height: 24)
                .background(Color.black.opacity(0.48), in: Capsule())
                .overlay { Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.75) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Aspect ratio, \(aspectRatio.rawValue)")
        .accessibilityHint("Double tap to switch aspect ratio")
    }
}

private struct FocusReticle: View {
    let isLocked: Bool
    let exposureBias: Float
    let showExposureIndicator: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2)
                .stroke(CameraTheme.accent, lineWidth: isLocked ? 2 : 1.5)
                .frame(width: 64, height: 64)
            if isLocked {
                RoundedRectangle(cornerRadius: 1)
                    .stroke(CameraTheme.accent.opacity(0.75), lineWidth: 0.8)
                    .frame(width: 56, height: 56)
            }
            Circle()
                .fill(CameraTheme.accent)
                .frame(width: 3, height: 3)

            if showExposureIndicator {
                let normalized = CGFloat(min(max((exposureBias + 2) / 4, 0), 1))
                VStack(spacing: 4) {
                    ZStack(alignment: .bottom) {
                        Rectangle()
                            .fill(.white.opacity(0.25))
                            .frame(width: 1.5, height: 56)
                        Image(systemName: "sun.max.fill")
                            .pocketHUDFont(10, weight: .bold)
                            .foregroundStyle(CameraTheme.accent)
                            .offset(y: -(normalized * 44) + 22)
                    }
                    .frame(height: 56)
                    Text(verbatim: (exposureBias >= 0 ? "+" : "") + exposureBias.formatted(.number.precision(.fractionLength(1))))
                        .pocketHUDFont(7.5, weight: .bold, design: .monospaced)
                        .foregroundStyle(CameraTheme.accent)
                }
                .offset(x: 48)
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 2)
        .transition(.opacity)
    }
}

