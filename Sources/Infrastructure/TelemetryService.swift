import CryptoKit
import Foundation
import UIKit

/// Privacy-first, zero-SDK anonymous funnel telemetry backed by TelemetryDeck.
/// Sends no IDFA, IDFV, IP-derived identity, photos, or personal data.
enum TelemetryService {
    static let appID = "E78E1172-70FE-4A04-B977-8158E6F95636"
    private static let endpoint = URL(string: "https://nom.telemetrydeck.com/v2/")!
    private static let installIDKey = "pocketCCD.telemetry.anonInstallID"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    private static var anonymousUserHash: String {
        let defaults = UserDefaults.standard
        let seed: String
        if let existing = defaults.string(forKey: installIDKey), !existing.isEmpty {
            seed = existing
        } else {
            let fresh = UUID().uuidString
            defaults.set(fresh, forKey: installIDKey)
            seed = fresh
        }
        let digest = SHA256.hash(data: Data(seed.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static var isUITest: Bool {
        ProcessInfo.processInfo.arguments.contains("-PCCDUITestStubCamera")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    static func send(_ type: String, parameters: [String: String] = [:]) {
        guard !appID.isEmpty, !isUITest else { return }

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        var payload: [String: String] = [
            "appVersion": version,
            "buildNumber": build,
            "TelemetryDeck.AppInfo.version": version,
            "TelemetryDeck.AppInfo.buildNumber": build,
            "TelemetryDeck.AppInfo.versionAndBuildNumber": "\(version) \(build)",
            "systemVersion": ProcessInfo.processInfo.operatingSystemVersionString,
            "locale": Locale.current.identifier,
        ]
        for (key, value) in parameters {
            payload[key] = value
        }

        let isTestMode: Bool
        #if DEBUG
        isTestMode = true
        #else
        isTestMode = false
        #endif

        let body: [[String: Any]] = [[
            "appID": appID,
            "clientUser": anonymousUserHash,
            "type": type,
            "isTestMode": isTestMode,
            "payload": payload,
        ]]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = jsonData

        session.dataTask(with: request) { _, _, _ in }.resume()
    }
}
