import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Canonical filename builder shared across auto-save, manual save, Live Photo
/// save, and share export so every photo uses `yyyyMMdd_HHmmss_<badgeCode>.<ext>`
/// (e.g. `20261221_133849_G200.jpg`).
enum PhotoExportNaming {
    nonisolated static func filename(
        date: Date,
        look: CCDLook? = nil,
        suffix: String? = nil,
        fileExtension: String = "jpg"
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd_HHmmss"

        var parts = [formatter.string(from: date)]
        if let code = look?.badgeCode, !code.isEmpty {
            parts.append(code)
        }
        if let suffix, !suffix.isEmpty {
            parts.append(suffix)
        }
        return parts.joined(separator: "_") + "." + fileExtension
    }
}

/// Writes a Display P3 JPEG to a cleanly named temporary file so AirDrop,
/// Files, and Messages show `20261221_133849_G200.jpg` instead of iOS's
/// generic `JPEG图像-<UUID>.jpeg`.
enum ShareFileExporter {
    static func writeJPEG(
        _ image: UIImage,
        camera: CCDLook? = nil,
        date: Date = .now,
        suffix: String? = nil
    ) -> URL? {
        let exported = ImagingColorPipeline.exportImage(image) ?? image
        guard let cgImage = exported.cgImage else { return nil }

        let filename = PhotoExportNaming.filename(
            date: date,
            look: camera,
            suffix: suffix,
            fileExtension: "jpg"
        )
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("AurelShare", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(filename)
        try? FileManager.default.removeItem(at: url)

        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else { return nil }
        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.95,
        ]
        CGImageDestinationAddImage(destination, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return url
    }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let onComplete: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let preparedItems: [Any] = items.map { item in
            if let image = item as? UIImage,
               let fileURL = ShareFileExporter.writeJPEG(image) {
                return fileURL
            }
            return item
        }
        let controller = UIActivityViewController(activityItems: preparedItems, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            onComplete(completed)
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}

enum InstagramStoriesSharer {
    /// Why the handoff failed. A plain Bool could not tell "this build has no
    /// Meta app ID" apart from "Instagram is not installed", so a missing app ID
    /// sent people to the App Store for a bug they could not fix.
    enum Failure: Equatable, Sendable {
        case notConfigured
        case instagramUnavailable
        case imageEncodingFailed
    }

    private static var configuredAppID: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "PocketCCDInstagramAppID") as? String else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Instagram has required a Meta app ID for third-party Stories handoff
    /// since 30 January 2023. The ID travels both in the pasteboard item and in
    /// the URL because Instagram releases have validated different ones.
    static func shareURL(appID: String) -> URL? {
        var components = URLComponents()
        components.scheme = "instagram-stories"
        components.host = "share"
        components.queryItems = [URLQueryItem(name: "source_application", value: appID)]
        return components.url
    }

    @MainActor
    static var isAvailable: Bool {
        guard let appID = configuredAppID, let url = shareURL(appID: appID) else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    /// Returns nil once Instagram opened with the image already on the
    /// pasteboard; every other outcome carries the reason for the alert.
    @MainActor
    static func share(_ image: UIImage) async -> Failure? {
        guard let appID = configuredAppID, let url = shareURL(appID: appID) else {
            return .notConfigured
        }
        guard UIApplication.shared.canOpenURL(url) else { return .instagramUnavailable }
        let data = await Task.detached(priority: .userInitiated) { [image] in
            ImagingColorPipeline.exportImage(image)?.jpegData(compressionQuality: 0.95)
        }.value
        guard let data else { return .imageEncodingFailed }

        let item: [String: Any] = [
            "com.instagram.sharedSticker.backgroundImage": data,
            "com.instagram.sharedSticker.source_application": appID
        ]
        UIPasteboard.general.setItems(
            [item],
            options: [.expirationDate: Date().addingTimeInterval(5 * 60)]
        )
        let opened = await withCheckedContinuation { continuation in
            UIApplication.shared.open(url, options: [:]) { success in
                continuation.resume(returning: success)
            }
        }
        if !opened {
            // The handoff failed, so do not leave the finished photo on the
            // general pasteboard for the rest of the expiry window.
            UIPasteboard.general.items = []
        }
        return opened ? nil : .instagramUnavailable
    }
}

extension InstagramStoriesSharer.Failure {
    var title: LocalizedStringResource {
        switch self {
        case .notConfigured: "INSTAGRAM NOT ENABLED"
        case .instagramUnavailable: "INSTAGRAM UNAVAILABLE"
        case .imageEncodingFailed: "PHOTO NOT READY"
        }
    }

    var message: String {
        switch self {
        case .notConfigured:
            String(localized: "This build has no Meta app ID, so Instagram Story sharing is off. Use the system share sheet instead.")
        case .instagramUnavailable:
            String(localized: "Install or update Instagram, or use the system share sheet instead.")
        case .imageEncodingFailed:
            String(localized: "This photo couldn't be prepared for Instagram. Use the system share sheet instead.")
        }
    }
}
