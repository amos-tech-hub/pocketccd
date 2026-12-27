import CoreImage
import Foundation

extension CCDLook {
    struct BundledLUTSpec: Sendable {
        let resourceName: String
        let strength: Float
        /// Optional eased strength when hardware flash fires so heavy contrast/mood
        /// LUTs never overcook flash-lit skin.
        let flashStrength: Float?
        /// Per-body target white-point ceiling so matte/vintage stocks keep their
        /// creamy photographic paper roll-off while crisp modern bodies reach 0.996.
        let whiteCeiling: Float

        init(
            resourceName: String,
            strength: Float,
            flashStrength: Float? = nil,
            whiteCeiling: Float = 0.996
        ) {
            self.resourceName = resourceName
            self.strength = strength
            self.flashStrength = flashStrength
            self.whiteCeiling = whiteCeiling
        }

        func effectiveStrength(flashed: Bool) -> Float {
            flashed ? (flashStrength ?? strength) : strength
        }
    }

    enum Category: String, CaseIterable, Identifiable, Sendable {
        case all
        case iconic
        case ccd
        case studio
        case film
        case cinema
        case instant

        var id: Self { self }

        var title: LocalizedStringResource {
            switch self {
            case .all: "ALL"
            case .iconic: "ICONIC BODIES"
            case .ccd: "CCD"
            case .studio: "Portrait & Studio"
            case .film: "FILM"
            case .cinema: "CINEMA"
            case .instant: "INSTANT"
            }
        }
    }

    var category: Category {
        switch self {
        case .medium, .leica, .fujiNeg, .street, .filmLook, .kodakGold, .seagull, .pocket4: .iconic
        case .amber, .party, .chrome, .compact, .glow, .night: .ccd
        case .portrait, .kodak645: .studio
        case .negative, .fujiReala, .nostalgic, .mono: .film
        case .cinema: .cinema
        case .instant: .instant
        }
    }

    var bundledLUT: BundledLUTSpec? {
        // Calibrated 0.72–0.82 LUT strength keeps every camera's signature palette
        // while preserving airy 248–251 highlight translucency, clean skin tones,
        // and natural cool/warm separation instead of 100% over-baked dullness.
        switch self {
        case .medium: BundledLUTSpec(resourceName: "H1_medium", strength: 0.78, flashStrength: 0.70, whiteCeiling: 0.996)
        case .compact: BundledLUTSpec(resourceName: "G1_compact", strength: 0.76, flashStrength: 0.68, whiteCeiling: 0.984)
        case .portrait: BundledLUTSpec(resourceName: "D2_portrait", strength: 0.72, flashStrength: 0.65, whiteCeiling: 0.992)
        case .street: BundledLUTSpec(resourceName: "R1_street", strength: 0.80, flashStrength: 0.72, whiteCeiling: 0.996)
        case .fujiNeg: BundledLUTSpec(resourceName: "F1_fujiNeg", strength: 0.78, flashStrength: 0.70, whiteCeiling: 0.986)
        case .fujiReala: BundledLUTSpec(resourceName: "F2_fujiReala", strength: 0.76, flashStrength: 0.68, whiteCeiling: 0.996)
        case .filmLook: BundledLUTSpec(resourceName: "S1_filmLook", strength: 0.78, flashStrength: 0.70, whiteCeiling: 0.996)
        case .cinema: BundledLUTSpec(resourceName: "K1_cinema", strength: 0.80, flashStrength: 0.72, whiteCeiling: 0.994)
        case .instant: BundledLUTSpec(resourceName: "I1_instant", strength: 0.76, flashStrength: 0.68, whiteCeiling: 0.962)
        case .kodak645: BundledLUTSpec(resourceName: "K2_kodak645", strength: 0.76, flashStrength: 0.68, whiteCeiling: 0.994)
        case .nostalgic: BundledLUTSpec(resourceName: "F3_nostalgic", strength: 0.78, flashStrength: 0.70, whiteCeiling: 0.976)
        case .mono: BundledLUTSpec(resourceName: "M1_mono", strength: 1.0, flashStrength: 0.94, whiteCeiling: 0.994)
        case .negative: BundledLUTSpec(resourceName: "N1_negative", strength: 0.78, flashStrength: 0.70, whiteCeiling: 0.986)
        case .chrome: BundledLUTSpec(resourceName: "C1_chrome", strength: 0.76, flashStrength: 0.68, whiteCeiling: 0.994)
        case .glow: BundledLUTSpec(resourceName: "P3_glow", strength: 0.76, flashStrength: 0.68, whiteCeiling: 0.982)
        case .amber: BundledLUTSpec(resourceName: "A7_amber", strength: 0.76, flashStrength: 0.68, whiteCeiling: 0.986)
        case .party: BundledLUTSpec(resourceName: "A8_party", strength: 0.76, flashStrength: 0.68, whiteCeiling: 0.990)
        case .night: BundledLUTSpec(resourceName: "N2_night", strength: 0.78, flashStrength: 0.70, whiteCeiling: 0.992)
        case .leica: BundledLUTSpec(resourceName: "L1_leica", strength: 0.80, flashStrength: 0.72, whiteCeiling: 0.996)
        case .kodakGold: BundledLUTSpec(resourceName: "K3_kodakGold", strength: 0.78, flashStrength: 0.70, whiteCeiling: 0.988)
        case .pocket4: BundledLUTSpec(resourceName: "V4_pocket4", strength: 0.76, flashStrength: 0.70, whiteCeiling: 0.994)
        case .seagull: nil
        }
    }

    private static let bundledLUTLock = NSLock()
    private static var maxCachedBundledLUTs: Int {
        DeviceMemoryTier.isConstrainedMemory ? 2 : 6
    }
    nonisolated(unsafe) private static var bundledLUTCubes: [String: (dimension: Int, data: Data)] = [:]
    nonisolated(unsafe) private static var bundledLUTCubeOrder: [String] = []

    /// Loads a compact 16-bit binary `.plut` resource from the app bundle,
    /// blends it with identity by `spec.strength` in perceptual sRGB, and
    /// caches the expanded Float32 RGBA cube for `CIColorCubeWithColorSpace`
    /// with a bounded LRU capacity so switching across all 18 bodies does not
    /// pin tens of megabytes in memory.
    static func bundledLUTCube(for spec: BundledLUTSpec, flashed: Bool = false) -> (dimension: Int, data: Data)? {
        let effectiveStrength = spec.effectiveStrength(flashed: flashed)
        let cacheKey = "\(spec.resourceName)_\(Int((effectiveStrength * 1000).rounded()))"
        bundledLUTLock.lock()
        if let cached = bundledLUTCubes[cacheKey] {
            if let existingIndex = bundledLUTCubeOrder.firstIndex(of: cacheKey) {
                bundledLUTCubeOrder.remove(at: existingIndex)
                bundledLUTCubeOrder.append(cacheKey)
            }
            bundledLUTLock.unlock()
            return cached
        }
        bundledLUTLock.unlock()

        let bundles: [Bundle] = [.main, Bundle(for: CameraController.self)]
        var fileURL: URL?
        for bundle in bundles {
            if let url = bundle.url(forResource: spec.resourceName, withExtension: "plut", subdirectory: "LUTs")
                ?? bundle.url(forResource: spec.resourceName, withExtension: "plut") {
                fileURL = url
                break
            }
        }
        guard let url = fileURL, let raw = try? Data(contentsOf: url), raw.count >= 8 else { return nil }
        guard raw[0] == 0x50, raw[1] == 0x4C, raw[2] == 0x55, raw[3] == 0x54 else { return nil } // "PLUT"
        let dim = Int(raw[4])
        let version = raw[5]
        let count = dim * dim * dim
        guard dim >= 2, dim <= 64, version == 1, raw.count == 8 + count * 6 else { return nil }

        let strength = min(max(effectiveStrength, 0), 1)
        let invStrength = 1 - strength
        let maxIdx = Float(dim - 1)
        let inv65535: Float = 1.0 / 65535.0
        var rgba = [Float](repeating: 1.0, count: count * 4)

        var decoded = false
        raw.withUnsafeBytes { rawBuf in
            guard let rawBase = rawBuf.baseAddress else { return }
            let base = rawBase.advanced(by: 8)
            // Preserve each body's calibrated white-point ceiling instead of
            // forcing all 20 bodies to an identical 0.996 white point.
            let whiteOff = (count - 1) * 6
            let wr = Float(UInt16(littleEndian: base.loadUnaligned(fromByteOffset: whiteOff, as: UInt16.self))) * inv65535
            let wg = Float(UInt16(littleEndian: base.loadUnaligned(fromByteOffset: whiteOff + 2, as: UInt16.self))) * inv65535
            let wb = Float(UInt16(littleEndian: base.loadUnaligned(fromByteOffset: whiteOff + 4, as: UInt16.self))) * inv65535
            let whiteCornerLuma = wr * 0.2126 + wg * 0.7152 + wb * 0.0722
            let targetCeiling = spec.whiteCeiling
            let whiteLift = whiteCornerLuma < (targetCeiling - 0.004) ? (targetCeiling - whiteCornerLuma) : 0.0
            rgba.withUnsafeMutableBufferPointer { dst in
                var idx = 0
                for bIdx in 0..<dim {
                    let bId = Float(bIdx) / maxIdx
                    for gIdx in 0..<dim {
                        let gId = Float(gIdx) / maxIdx
                        for rIdx in 0..<dim {
                            let rId = Float(rIdx) / maxIdx
                            let srcOffset = idx * 6
                            let rU16 = UInt16(littleEndian: base.loadUnaligned(fromByteOffset: srcOffset, as: UInt16.self))
                            let gU16 = UInt16(littleEndian: base.loadUnaligned(fromByteOffset: srcOffset + 2, as: UInt16.self))
                            let bU16 = UInt16(littleEndian: base.loadUnaligned(fromByteOffset: srcOffset + 4, as: UInt16.self))
                            var rLut = Float(rU16) * inv65535
                            var gLut = Float(gU16) * inv65535
                            var bLut = Float(bU16) * inv65535
                            if whiteLift > 0.002 {
                                let idLuma = rId * 0.2126 + gId * 0.7152 + bId * 0.0722
                                if idLuma > 0.76 {
                                    let t = min(1.0, (idLuma - 0.76) / 0.24)
                                    let boost = whiteLift * (t * t)
                                    rLut = min(1.0, rLut + boost)
                                    gLut = min(1.0, gLut + boost)
                                    bLut = min(1.0, bLut + boost)
                                }
                            }
                            let outBase = idx * 4
                            dst[outBase]     = rId * invStrength + rLut * strength
                            dst[outBase + 1] = gId * invStrength + gLut * strength
                            dst[outBase + 2] = bId * invStrength + bLut * strength
                            dst[outBase + 3] = 1.0
                            idx += 1
                        }
                    }
                }
            }
            decoded = true
        }
        guard decoded else { return nil }

        let cubeData = rgba.withUnsafeBytes { Data($0) }
        let result = (dimension: dim, data: cubeData)
        bundledLUTLock.lock()
        bundledLUTCubes[cacheKey] = result
        if let existingIndex = bundledLUTCubeOrder.firstIndex(of: cacheKey) {
            bundledLUTCubeOrder.remove(at: existingIndex)
        }
        bundledLUTCubeOrder.append(cacheKey)
        while bundledLUTCubes.count > maxCachedBundledLUTs, !bundledLUTCubeOrder.isEmpty {
            let evicted = bundledLUTCubeOrder.removeFirst()
            bundledLUTCubes.removeValue(forKey: evicted)
        }
        bundledLUTLock.unlock()
        return result
    }

}
