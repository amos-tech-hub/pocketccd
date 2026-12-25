import CryptoKit
import Foundation
import UIKit

/// Privacy-first, zero-SDK anonymous funnel telemetry.
/// Supports real-time PostHog Cloud HTTP `/capture/` (1M free events/mo, second-level
/// Live Events, funnels & retention, zero third-party SDK, `$geoip_disable: true`)
/// alongside TelemetryDeck during migration.
/// Sends no IDFA, IDFV, IP-derived location, photos, or personal data.
enum TelemetryService {
    /// Paste your PostHog Project API Key (`phc_...`) from PostHog Cloud (US or EU)
    /// to enable real-time second-level analytics with zero third-party SDK.
    static let postHogAPIKey = "phc_kAqMgY6JbDeJetpLWFESeSyEnaz7bfsQ6qVYpDL2CKSU"
    static let postHogHost = "https://ph.doublenine.work"

    static let appID = "E78E1172-70FE-4A04-B977-8158E6F95636"
    private static let endpoint = URL(string: "https://nom.telemetrydeck.com/v2/")!
    private static let installIDKey = "pocketCCD.telemetry.anonInstallID"
    private static let firstSessionDateKey = "pocketCCD.telemetry.firstSessionDate"
    private static let sessionID = UUID().uuidString

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    private static var firstSessionDate: String {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: firstSessionDateKey), !existing.isEmpty {
            return existing
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        defaults.set(today, forKey: firstSessionDateKey)
        return today
    }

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

    private static let hardwareModel: String = {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { acc, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            acc.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier.isEmpty ? "unknown" : identifier
    }()

    static func send(_ type: String, parameters: [String: String] = [:]) {
        guard !isUITest else { return }

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let localeID = Locale.current.identifier
        let countryCode = Locale.current.region?.identifier ?? "unknown"

        let isTestMode: Bool
        #if DEBUG
        isTestMode = true
        #else
        isTestMode = false
        #endif

        // 1. Real-time PostHog Cloud HTTP capture (zero SDK, <1s live events)
        if !postHogAPIKey.isEmpty, let postHogURL = URL(string: "\(postHogHost)/capture/") {
            var props: [String: Any] = [
                "$geoip_disable": true,
                "$session_id": sessionID,
                "$lib": "aurel-ios",
                "$os": "iOS",
                "$device_model": hardwareModel,
                "$app_version": version,
                "app_version": version,
                "build_number": build,
                "first_session_date": firstSessionDate,
                "os_version": osVersion,
                "device_model": hardwareModel,
                "country_code": countryCode,
                "locale": localeID,
                "is_debug": isTestMode,
            ]
            for (key, value) in parameters {
                props[key] = value
            }
            let phBody: [String: Any] = [
                "api_key": postHogAPIKey,
                "event": type,
                "distinct_id": anonymousUserHash,
                "properties": props,
            ]
            if let phData = try? JSONSerialization.data(withJSONObject: phBody) {
                var phRequest = URLRequest(url: postHogURL)
                phRequest.httpMethod = "POST"
                phRequest.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
                phRequest.httpBody = phData
                session.dataTask(with: phRequest) { _, _, _ in }.resume()
            }
        }

        // 2. TelemetryDeck parallel fallback (can be removed after 7-day PostHog verification)
        guard !appID.isEmpty else { return }
        var payload: [String: String] = [
            "appVersion": version,
            "buildNumber": build,
            "TelemetryDeck.AppInfo.version": version,
            "TelemetryDeck.AppInfo.buildNumber": build,
            "TelemetryDeck.AppInfo.versionAndBuildNumber": "\(version) \(build)",
            "TelemetryDeck.Acquisition.firstSessionDate": firstSessionDate,
            "systemVersion": osVersion,
            "locale": localeID,
        ]
        for (key, value) in parameters {
            payload[key] = value
        }

        let body: [[String: Any]] = [[
            "appID": appID,
            "clientUser": anonymousUserHash,
            "sessionID": sessionID,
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
