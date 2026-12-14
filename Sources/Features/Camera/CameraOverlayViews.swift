import SwiftUI

struct CaptureGuideOverlay: View {
    let dismiss: () -> Void

    var body: some View {
        VStack {
            Spacer()
            Text("Tap to focus · Pinch to zoom")
                .pocketHUDFont(13, weight: .semibold)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.black.opacity(0.68), in: Capsule())
                .padding(.bottom, 228)
        }
        .allowsHitTesting(false)
        .task {
            do {
                try await Task.sleep(for: .seconds(5))
                dismiss()
            } catch { /* The guide left the screen. */ }
        }
    }
}

struct CountdownOverlay: View {
    let value: Int
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            Text(value, format: .number)
                .pocketHUDFont(92, weight: .light, design: .monospaced)
                .foregroundStyle(CameraTheme.accent)
                .contentTransition(.numericText())
            Button(action: onCancel) {
                Text("CANCEL")
                    .pocketHUDFont(11, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                    .frame(width: 120, height: 38)
                    .background(Color.white.opacity(0.12), in: Capsule())
                    .overlay { Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.75) }
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.48))
        .accessibilityElement(children: .contain)
    }
}

struct CaptureProgressOverlay: View {
    let current: Int
    let total: Int

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.18)).frame(height: 2)
                    Rectangle()
                        .fill(CameraTheme.accent)
                        .frame(width: max(2, proxy.size.width * CGFloat(current) / CGFloat(max(total, 1))), height: 2)
                }
            }
            .frame(width: 150, height: 2)
            Text("CAPTURING \(current)/\(total)")
                .pocketHUDFont(8.5, weight: .bold, design: .monospaced)
                .tracking(1.4)
                .foregroundStyle(CameraTheme.ink)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(
            Color.black.opacity(0.82),
            in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                .stroke(CameraTheme.line, lineWidth: 0.75)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

struct StatusToast: View {
    let message: LocalizedStringResource

    var body: some View {
        Label(message, systemImage: "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(CameraTheme.paperInk)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(CameraTheme.paper, in: Capsule())
            .overlay { Capsule().stroke(CameraTheme.paperInk.opacity(0.14), lineWidth: 0.5) }
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

struct CameraInterruptionBanner: View {
    let message: LocalizedStringResource
    let resume: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "camera.fill")
                .pocketHUDFont(13, weight: .semibold)
                .foregroundStyle(CameraTheme.accent)
            Text(message)
                .pocketHUDFont(12)
                .foregroundStyle(CameraTheme.ink)
            Spacer(minLength: 4)
            Button(action: resume) {
                Text("RESUME")
                    .pocketHUDFont(10.5, weight: .semibold)
                    .foregroundStyle(CameraTheme.accent)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(CameraTheme.accent.opacity(0.15), in: Capsule())
                    .overlay { Capsule().stroke(CameraTheme.accent.opacity(0.65), lineWidth: 0.75) }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            CameraTheme.panel,
            in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                .stroke(CameraTheme.line, lineWidth: 0.75)
        }
    }
}

struct CameraPermissionView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer(minLength: 0)
            Text("CAMERA ACCESS")
                .pocketFont(8, weight: .bold, design: .monospaced)
                .tracking(2)
                .foregroundStyle(CameraTheme.accent)
            Text("Aurel needs the camera")
                .pocketFont(26, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
            Text("Allow camera access in Settings to start shooting with Aurel. Nothing leaves your iPhone.")
                .pocketFont(13)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            PocketButton(title: "OPEN SETTINGS", filled: true) {
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                openURL(url)
            }
            .padding(.top, 8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        // Duo / iPad: keep the recovery copy in a readable column.
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CameraTheme.background)
    }
}

struct CameraUnavailableView: View {
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer(minLength: 0)
            Text("CAMERA")
                .pocketFont(8, weight: .bold, design: .monospaced)
                .tracking(2)
                .foregroundStyle(CameraTheme.accent)
            Text("Camera unavailable")
                .pocketFont(26, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
            Text("Aurel couldn’t start the camera. Close other camera apps and try again.")
                .pocketFont(13)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            PocketButton(title: "TRY AGAIN", filled: true, action: retry)
                .padding(.top, 8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        // Duo / iPad: keep the recovery copy in a readable column.
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CameraTheme.background)
    }
}

