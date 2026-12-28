import SwiftUI
import UIKit

enum AppUITheme: String, CaseIterable, Identifiable {
    case obsidian
    case matteBlack
    case graphite

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .obsidian: "Darkroom"
        case .matteBlack: "Matte Black"
        case .graphite: "Titanium"
        }
    }

    var swatchBackground: Color {
        switch self {
        case .obsidian: Color(red: 0.085, green: 0.064, blue: 0.072)
        case .matteBlack: Color(red: 0.02, green: 0.02, blue: 0.025)
        case .graphite: Color(red: 0.14, green: 0.155, blue: 0.18)
        }
    }

    var swatchAccent: Color {
        switch self {
        case .obsidian: Color(red: 0.96, green: 0.46, blue: 0.28)
        case .matteBlack: Color(red: 0.92, green: 0.24, blue: 0.22)
        case .graphite: Color(red: 0.78, green: 0.84, blue: 0.92)
        }
    }
}

@Observable
final class ThemeStore {
    static let storageKey = "pocketCCD.uiTheme"
    static let shared = ThemeStore()

    var current: AppUITheme {
        didSet {
            UserDefaults.standard.set(current.rawValue, forKey: Self.storageKey)
        }
    }

    private init() {
        let raw = UserDefaults.standard.string(forKey: Self.storageKey)
        self.current = raw.flatMap(AppUITheme.init(rawValue:)) ?? .obsidian
    }
}

enum CameraTheme {
    private static var active: AppUITheme { ThemeStore.shared.current }

    static var ink: Color {
        switch active {
        case .obsidian: Color(red: 0.97, green: 0.955, blue: 0.94)
        case .matteBlack: Color(white: 0.97)
        case .graphite: Color(red: 0.95, green: 0.965, blue: 0.98)
        }
    }

    static var muted: Color {
        switch active {
        case .obsidian: Color(red: 0.68, green: 0.63, blue: 0.62)
        case .matteBlack: Color(white: 0.58)
        case .graphite: Color(red: 0.60, green: 0.64, blue: 0.70)
        }
    }

    static var panel: Color {
        switch active {
        case .obsidian: Color(red: 0.105, green: 0.082, blue: 0.088)
        case .matteBlack: Color(red: 0.065, green: 0.065, blue: 0.072)
        case .graphite: Color(red: 0.135, green: 0.148, blue: 0.172)
        }
    }

    static var background: Color {
        switch active {
        case .obsidian: Color(red: 0.065, green: 0.050, blue: 0.056)
        case .matteBlack: Color(red: 0.015, green: 0.015, blue: 0.018)
        case .graphite: Color(red: 0.085, green: 0.095, blue: 0.115)
        }
    }

    static var cameraWell: Color {
        switch active {
        case .obsidian: Color(red: 0.145, green: 0.118, blue: 0.125)
        case .matteBlack: Color(red: 0.10, green: 0.10, blue: 0.11)
        case .graphite: Color(red: 0.18, green: 0.195, blue: 0.225)
        }
    }

    static var line: Color {
        switch active {
        case .obsidian: Color.white.opacity(0.13)
        case .matteBlack: Color.white.opacity(0.12)
        case .graphite: Color(red: 0.80, green: 0.86, blue: 0.95).opacity(0.16)
        }
    }

    static var accent: Color {
        switch active {
        case .obsidian: Color(red: 0.96, green: 0.46, blue: 0.28)
        case .matteBlack: Color(red: 0.94, green: 0.26, blue: 0.24)
        case .graphite: Color(red: 0.78, green: 0.84, blue: 0.92)
        }
    }

    static var accentGold: Color {
        switch active {
        case .obsidian: Color(red: 0.98, green: 0.68, blue: 0.30)
        case .matteBlack: Color(white: 0.92)
        case .graphite: Color(red: 0.86, green: 0.82, blue: 0.72)
        }
    }

    static var shutter: Color {
        switch active {
        case .obsidian: Color(red: 0.96, green: 0.94, blue: 0.92)
        case .matteBlack: Color(white: 0.96)
        case .graphite: Color(red: 0.92, green: 0.94, blue: 0.97)
        }
    }

    static let record = Color(red: 0.96, green: 0.28, blue: 0.24)
    static let controlRadius: CGFloat = 14
    static let cardRadius: CGFloat = 18
    static let heroRadius: CGFloat = 22

    static var emberGradient: LinearGradient {
        switch active {
        case .obsidian:
            LinearGradient(
                colors: [
                    Color(red: 0.98, green: 0.64, blue: 0.26),
                    Color(red: 0.93, green: 0.34, blue: 0.26),
                    Color(red: 0.74, green: 0.16, blue: 0.30),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .matteBlack:
            LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.32, blue: 0.28),
                    Color(red: 0.84, green: 0.16, blue: 0.18),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .graphite:
            LinearGradient(
                colors: [
                    Color(red: 0.84, green: 0.88, blue: 0.94),
                    Color(red: 0.56, green: 0.64, blue: 0.76),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    static var glassBorder: LinearGradient {
        switch active {
        case .obsidian:
            LinearGradient(
                colors: [
                    Color.white.opacity(0.28),
                    Color.white.opacity(0.08),
                    Color(red: 0.96, green: 0.46, blue: 0.28).opacity(0.14),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .matteBlack:
            LinearGradient(
                colors: [
                    Color.white.opacity(0.24),
                    Color.white.opacity(0.07),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .graphite:
            LinearGradient(
                colors: [
                    Color(red: 0.88, green: 0.92, blue: 0.98).opacity(0.30),
                    Color.white.opacity(0.08),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    static var metallicPanel: LinearGradient {
        switch active {
        case .obsidian:
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.088, blue: 0.096).opacity(0.86),
                    Color(red: 0.072, green: 0.054, blue: 0.060).opacity(0.94),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .matteBlack:
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.08, blue: 0.09).opacity(0.90),
                    Color(red: 0.02, green: 0.02, blue: 0.025).opacity(0.96),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .graphite:
            LinearGradient(
                colors: [
                    Color(red: 0.16, green: 0.175, blue: 0.205).opacity(0.90),
                    Color(red: 0.095, green: 0.105, blue: 0.128).opacity(0.95),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    static var shutterRingGradient: LinearGradient {
        switch active {
        case .obsidian:
            LinearGradient(
                colors: [
                    Color(red: 0.99, green: 0.74, blue: 0.42),
                    Color(red: 0.94, green: 0.42, blue: 0.30),
                    Color(red: 0.84, green: 0.76, blue: 0.74),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .matteBlack:
            LinearGradient(
                colors: [
                    Color.white.opacity(0.95),
                    Color(white: 0.68),
                    Color.white.opacity(0.85),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .graphite:
            LinearGradient(
                colors: [
                    Color(red: 0.90, green: 0.93, blue: 0.98),
                    Color(red: 0.62, green: 0.68, blue: 0.76),
                    Color(red: 0.82, green: 0.86, blue: 0.92),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
    static let control: CGFloat = 40
    static let hit: CGFloat = 44
    static let paper = Color(red: 0.925, green: 0.914, blue: 0.875)
    static let paperInk = Color(red: 0.075, green: 0.08, blue: 0.07)
    static let paperMuted = Color(red: 0.39, green: 0.40, blue: 0.36)

    static func color(for token: ColorToken) -> Color {
        switch token {
        case .amber:
            accent
        case .red:
            Color(red: 0.92, green: 0.30, blue: 0.24)
        case .blue:
            Color(red: 0.40, green: 0.72, blue: 0.96)
        case .pink:
            Color(red: 0.96, green: 0.42, blue: 0.62)
        case .silver:
            Color(white: 0.84)
        case .teal:
            Color(red: 0.18, green: 0.72, blue: 0.70)
        case .copper:
            Color(red: 0.82, green: 0.52, blue: 0.30)
        case .rose:
            Color(red: 0.94, green: 0.55, blue: 0.63)
        }
    }
}


/// Content screens honour Dynamic Type; the camera chrome stays on its fixed
/// instrument grid so the shutter and lens controls never reflow.
struct PocketScaledFont: ViewModifier {
    let size: CGFloat
    var weight: Font.Weight = .regular
    var design: Font.Design = .default
    var maxScale: CGFloat = 1.5
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content.font(.system(size: size * min(scale, maxScale), weight: weight, design: design))
    }

    private var scale: CGFloat {
        switch dynamicTypeSize {
        case .xSmall: 0.9
        case .small: 0.95
        case .medium: 0.98
        case .large: 1.0
        case .xLarge: 1.06
        case .xxLarge: 1.12
        case .xxxLarge: 1.2
        case .accessibility1: 1.28
        case .accessibility2: 1.36
        case .accessibility3: 1.44
        case .accessibility4, .accessibility5: 1.5
        @unknown default: 1.12
        }
    }
}

extension View {
    func pocketFont(
        _ size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default
    ) -> some View {
        modifier(PocketScaledFont(size: size, weight: weight, design: design))
    }

    /// The camera HUD scales, but only up to 15%: the shutter, lens pill and
    /// top tool row use a fixed instrument grid and must not reflow.
    func pocketHUDFont(
        _ size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default
    ) -> some View {
        modifier(PocketScaledFont(size: size, weight: weight, design: design, maxScale: 1.15))
    }
}

enum PocketMetrics {
    static let edge: CGFloat = 14
    static let row: CGFloat = 50
}

struct PocketSectionLabel: View {
    let text: LocalizedStringResource
    init(_ text: LocalizedStringResource) { self.text = text }
    var body: some View {
        Text(text)
            .pocketFont(8, weight: .bold, design: .monospaced)
            .tracking(2)
            .foregroundStyle(CameraTheme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PocketPanel<Content: View>: View {
    @ViewBuilder let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(spacing: 0) { content }
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
            .background(CameraTheme.cameraWell.opacity(0.45), in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                    .stroke(CameraTheme.glassBorder, lineWidth: 0.85)
            }
    }
}

/// Atmospheric Aurel 35mm Light-Leak backdrop matching the app icon's signature
/// crimson-burgundy → warm coral → golden-amber diagonal beam. Eliminates flat
/// dead-black screens while keeping photography colors crisp and true.
struct AurelAmbientBackground: View {
    var intensity: Double = 1.0

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.115, green: 0.068, blue: 0.082),
                    Color(red: 0.072, green: 0.052, blue: 0.060),
                    Color(red: 0.055, green: 0.044, blue: 0.050),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            // Soft upper-left 35mm golden-coral light leak bloom
            RadialGradient(
                colors: [
                    Color(red: 0.98, green: 0.56, blue: 0.24).opacity(0.24 * intensity),
                    Color(red: 0.86, green: 0.24, blue: 0.26).opacity(0.16 * intensity),
                    Color(red: 0.48, green: 0.08, blue: 0.22).opacity(0.08 * intensity),
                    Color.clear,
                ],
                center: UnitPoint(x: 0.08, y: 0.04),
                startRadius: 10,
                endRadius: 420
            )
            // Subtle lower-right rose-crimson counterweight glow
            RadialGradient(
                colors: [
                    Color(red: 0.72, green: 0.18, blue: 0.34).opacity(0.14 * intensity),
                    Color.clear,
                ],
                center: UnitPoint(x: 0.92, y: 0.90),
                startRadius: 20,
                endRadius: 340
            )
        }
        .ignoresSafeArea()
    }
}

struct PocketButton: View {
    let title: String
    var symbol: String?
    var filled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let symbol {
                    Image(systemName: symbol).pocketFont(13, weight: .semibold)
                }
                Text(LocalizedStringKey(title))
                    .pocketFont(14, weight: .semibold)
            }
            .foregroundStyle(filled ? Color.white : CameraTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                if filled {
                    RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                        .fill(CameraTheme.emberGradient)
                } else {
                    RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                    .stroke(filled ? AnyShapeStyle(Color.white.opacity(0.22)) : AnyShapeStyle(CameraTheme.glassBorder), lineWidth: 0.9)
            }
            .shadow(color: filled ? CameraTheme.accent.opacity(0.28) : .clear, radius: 12, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct PocketFootnote: View {
    let text: LocalizedStringResource
    init(_ text: LocalizedStringResource) { self.text = text }
    var body: some View {
        Text(text)
            .pocketFont(11)
            .foregroundStyle(CameraTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PocketPageTitle: View {
    let title: LocalizedStringResource
    var subtitle: LocalizedStringResource?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .pocketFont(22, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
            if let subtitle {
                Text(subtitle)
                    .pocketFont(12)
                    .foregroundStyle(CameraTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PocketGroup<Content: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder let content: Content
    init(_ title: LocalizedStringResource, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PocketSectionLabel(title)
            PocketPanel { content }
        }
    }
}

struct PocketLabeledRow: View {
    let title: LocalizedStringResource
    var detail: LocalizedStringResource?
    var value: String?
    var symbol: String?
    var showsChevron = false

    var body: some View {
        HStack(spacing: 10) {
            if let symbol {
                Image(systemName: symbol)
                    .pocketFont(12, weight: .semibold)
                    .foregroundStyle(CameraTheme.accent)
                    .frame(width: 18)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .pocketFont(12.5)
                    .foregroundStyle(CameraTheme.ink)
                if let detail {
                    Text(detail)
                        .pocketFont(10.5)
                        .foregroundStyle(CameraTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let value {
                Text(LocalizedStringKey(value))
                    .pocketFont(9, weight: .bold, design: .monospaced)
                    .tracking(1)
                    .foregroundStyle(CameraTheme.muted)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .pocketFont(9, weight: .bold)
                    .foregroundStyle(CameraTheme.muted)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(minHeight: 50, alignment: .leading)
    }
}


struct PocketBackBar: View {
    var label: LocalizedStringResource = "BACK"
    var onClose: (() -> Void)?
    let action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: action) {
                HStack(spacing: 6) {
                    Image(systemName: onClose == nil ? "chevron.left" : "xmark")
                        .pocketFont(13.5, weight: .bold)
                    Text(label)
                        .pocketFont(11, weight: .bold, design: .monospaced)
                        .tracking(1.1)
                }
                .foregroundStyle(CameraTheme.ink)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay { Capsule().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
                .frame(minHeight: CameraTheme.hit)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .pocketFont(15, weight: .semibold)
                        .foregroundStyle(CameraTheme.ink.opacity(0.88))
                        .frame(width: 38, height: 38)
                        .background(Color.white.opacity(0.08), in: Circle())
                        .overlay { Circle().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
                        .frame(width: CameraTheme.hit, height: CameraTheme.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .background(CameraTheme.background.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
    }
}


struct PocketDismissBar: View {
    var label: LocalizedStringResource = "BACK"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: label == "CLOSE" || label == "DONE" ? "xmark" : "chevron.left")
                        .pocketFont(13.5, weight: .bold)
                    Text(label)
                        .pocketFont(11, weight: .bold, design: .monospaced)
                        .tracking(1.1)
                }
                .foregroundStyle(CameraTheme.ink)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay { Capsule().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
                .frame(minHeight: CameraTheme.hit)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .background(CameraTheme.background.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
    }
}


struct PocketToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? CameraTheme.accent : Color.white.opacity(0.16))
                    .frame(width: 44, height: 26)
                Circle()
                    .fill(isOn ? Color.black : Color.white.opacity(0.88))
                    .frame(width: 20, height: 20)
                    .padding(3)
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.16), value: isOn)
        .accessibilityValue(isOn ? String(localized: "On") : String(localized: "Off"))
    }
}

struct PocketActionRow: View {
    let title: LocalizedStringResource
    var symbol: String?
    var destructive = false
    var showsChevron = false
    /// Replaces the chevron while the row's work is running, so a slow export
    /// never looks like a dead tap.
    var isBusy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let symbol {
                    Image(systemName: symbol)
                        .pocketFont(12, weight: .semibold)
                        .foregroundStyle(destructive ? Color.red : CameraTheme.accent)
                        .frame(width: 18)
                }
                Text(title)
                    .pocketFont(12.5)
                    .foregroundStyle(destructive ? Color.red : CameraTheme.ink)
                Spacer(minLength: 8)
                if isBusy {
                    ProgressView().controlSize(.mini).tint(CameraTheme.muted)
                } else if showsChevron {
                    Image(systemName: "chevron.right")
                        .pocketFont(9, weight: .bold)
                        .foregroundStyle(CameraTheme.muted)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct PocketSheetDivider: View {
    var body: some View {
        Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1).padding(.leading, 16)
    }
}

/// Four export presets, each named after where it gets posted. The ratio is the
/// second line, so nobody has to know what "9:16" means to make the right pick.
struct ExportPresetRows: View {
    var isExporting = false
    let action: (ExportPreset) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(ExportPreset.allCases) { preset in
                Button {
                    action(preset)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: preset.sheetSymbol)
                            .pocketFont(12, weight: .semibold)
                            .foregroundStyle(CameraTheme.accent)
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(preset.title)
                                .pocketFont(12.5)
                                .foregroundStyle(CameraTheme.ink)
                            Text(preset.hint)
                                .pocketFont(8.5, weight: .semibold, design: .monospaced)
                                .tracking(0.9)
                                .foregroundStyle(CameraTheme.muted)
                        }
                        Spacer(minLength: 8)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 58)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isExporting)
                if preset != ExportPreset.allCases.last {
                    PocketSheetDivider()
                }
            }
        }
    }
}

struct PocketSheet<Content: View>: View {
    let title: LocalizedStringResource
    @Binding var isPresented: Bool
    @ViewBuilder let content: Content
    @State private var dragOffset: CGFloat = 0

    init(_ title: LocalizedStringResource, isPresented: Binding<Bool>, @ViewBuilder content: () -> Content) {
        self.title = title
        self._isPresented = isPresented
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if isPresented {
                Color.black.opacity(0.62)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                    .transition(.opacity)
                VStack(alignment: .leading, spacing: 0) {
                    Capsule()
                        .fill(CameraTheme.line)
                        .frame(width: 36, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                    HStack(spacing: 8) {
                        Text(title)
                            .pocketFont(8.5, weight: .bold, design: .monospaced)
                            .tracking(2)
                            .foregroundStyle(CameraTheme.muted)
                        Spacer(minLength: 0)
                        Button { close() } label: {
                            Image(systemName: "xmark")
                                .pocketFont(12, weight: .semibold)
                                .foregroundStyle(CameraTheme.muted)
                                .frame(width: CameraTheme.hit, height: CameraTheme.hit)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    content
                }
                .padding(.bottom, 24)
                .background(
                    CameraTheme.panel,
                    in: UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous)
                )
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous))
                .overlay {
                    UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
                }
                .offset(y: dragOffset)
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            dragOffset = max(0, value.translation.height)
                        }
                        .onEnded { value in
                            if value.translation.height > 80 { close() }
                            withAnimation(.easeOut(duration: 0.18)) { dragOffset = 0 }
                        }
                )
                .transition(.move(edge: .bottom))
                .zIndex(2)
            }
        }
        .animation(.easeOut(duration: 0.2), value: isPresented)
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.18)) { isPresented = false }
    }
}


struct PocketAlert: View {
    let title: LocalizedStringResource
    let message: String
    @Binding var isPresented: Bool
    var confirmTitle: LocalizedStringResource = "OK"

    var body: some View {
        ZStack {
            if isPresented {
                Color.black.opacity(0.6)
                    .ignoresSafeArea()
                    .onTapGesture { isPresented = false }
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .pocketFont(8.5, weight: .bold, design: .monospaced)
                        .tracking(2)
                        .foregroundStyle(CameraTheme.muted)
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                    Text(verbatim: message)
                        .pocketFont(12.5)
                        .foregroundStyle(CameraTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    PocketSheetDivider()
                    PocketActionRow(title: confirmTitle) { isPresented = false }
                }
                .background(CameraTheme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 0.8)
                }
                .padding(.horizontal, 28)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: isPresented)
    }
}


struct NavigationSwipeBackEnabler: UIViewControllerRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        DispatchQueue.main.async { install(on: controller, coordinator: context.coordinator) }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        install(on: uiViewController, coordinator: context.coordinator)
    }

    private func install(on controller: UIViewController, coordinator: Coordinator) {
        guard let nav = controller.navigationController else { return }
        coordinator.navigationController = nav
        nav.interactivePopGestureRecognizer?.isEnabled = true
        nav.interactivePopGestureRecognizer?.delegate = coordinator
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var navigationController: UINavigationController?

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}

extension View {
    func pocketSwipeBack() -> some View {
        background(NavigationSwipeBackEnabler().frame(width: 0, height: 0))
    }

    /// Enables a native iOS left-edge swipe-right gesture to dismiss full-screen covers
    /// (such as Pocket Roll, Photo Result, Paywall, and Export Previews) without interfering
    /// with inner horizontal or vertical scroll/swipe gestures.
    func pocketEdgeSwipeDismiss(enabled: Bool = true, onDismiss: @escaping () -> Void) -> some View {
        overlay(alignment: .leading) {
            if enabled {
                EdgeSwipeDismissStrip(onDismiss: onDismiss)
                    .frame(width: 24)
                    .ignoresSafeArea()
            }
        }
    }
}

private struct EdgeSwipeDismissStrip: UIViewRepresentable {
    let onDismiss: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onDismiss: onDismiss) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let edgePan = UIScreenEdgePanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleEdgePan(_:))
        )
        edgePan.edges = .left
        view.addGestureRecognizer(edgePan)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onDismiss = onDismiss
    }

    @MainActor
    final class Coordinator: NSObject {
        var onDismiss: () -> Void
        private var didTrigger = false

        init(onDismiss: @escaping () -> Void) {
            self.onDismiss = onDismiss
        }

        @objc func handleEdgePan(_ pan: UIScreenEdgePanGestureRecognizer) {
            switch pan.state {
            case .began:
                didTrigger = false
            case .changed:
                guard !didTrigger else { return }
                let tx = pan.translation(in: pan.view).x
                let vx = pan.velocity(in: pan.view).x
                if tx > 68 || vx > 480 {
                    didTrigger = true
                    onDismiss()
                }
            case .ended:
                if !didTrigger {
                    let tx = pan.translation(in: pan.view).x
                    let vx = pan.velocity(in: pan.view).x
                    if tx > 55 || vx > 380 {
                        didTrigger = true
                        onDismiss()
                    }
                }
            default:
                didTrigger = false
            }
        }
    }
}

/// Hosts a SwiftUI view inside a secure text field: the system screenshot and
/// screen recording of that area come out black. This is the only way to do it
/// on iOS (the same technique streaming apps use); the private subview lookup is
/// guarded, and if Apple changes the hierarchy the view still renders, just
/// without protection.
struct SecurePreview<Content: View>: UIViewRepresentable {
    @ViewBuilder var content: () -> Content

    func makeUIView(context: Context) -> SecureHost {
        let host = SecureHost()
        host.install(AnyView(content()))
        return host
    }

    func updateUIView(_ uiView: SecureHost, context: Context) {}
}

final class SecureHost: UIView {
    private let field = UITextField()
    private var controller: UIHostingController<AnyView>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        field.isSecureTextEntry = true
        field.isUserInteractionEnabled = false
        field.backgroundColor = .clear
        field.translatesAutoresizingMaskIntoConstraints = false
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor),
            field.trailingAnchor.constraint(equalTo: trailingAnchor),
            field.topAnchor.constraint(equalTo: topAnchor),
            field.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func install(_ view: AnyView) {
        let host = UIHostingController(rootView: view)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        let parent = field.subviews.first ?? field
        parent.isUserInteractionEnabled = true
        parent.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: parent.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: parent.bottomAnchor)
        ])
        controller = host
    }
}

/// The optional share frame: a warm paper margin and one line that says which
/// body took the picture and when. Only used on the share sheet — the saved
/// photo and the negative stay frame-free.
enum ShareBorderRenderer {
    static func render(_ image: UIImage, camera: CCDLook, date: Date) -> UIImage {
        let margin = image.size.width * 0.055
        let footer = image.size.height * 0.085
        let size = CGSize(width: image.size.width + margin * 2,
                          height: image.size.height + margin + footer)
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(image.scale, 1)
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIColor(white: 0.965, alpha: 1).setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(x: margin, y: margin,
                                  width: image.size.width, height: image.size.height))
            let label = "AUREL  ·  \(camera.badgeCode)  ·  \(PocketDateStamp.text(for: date))"
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: max(10, image.size.width * 0.017),
                                                   weight: .semibold),
                .foregroundColor: UIColor(white: 0.28, alpha: 1),
                .kern: 0.6
            ]
            let textSize = label.size(withAttributes: attributes)
            label.draw(at: CGPoint(x: margin,
                                   y: image.size.height + margin + (footer - textSize.height) / 2),
                       withAttributes: attributes)
        }
    }
}

/// Subtle, non-jarring entrance animation applied to secondary pages and sheets
/// so transitions between views feel responsive and cohesive.
private struct PocketPageEntranceModifier: ViewModifier {
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 8)
            .onAppear {
                withAnimation(.easeOut(duration: 0.22)) {
                    appeared = true
                }
            }
    }
}

extension View {
    func pocketPageEntrance() -> some View {
        modifier(PocketPageEntranceModifier())
    }
}
