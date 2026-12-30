import CoreImage
import Foundation

extension CCDLook {
    struct BundledLUTSpec: Sendable {
        let resourceName: String
        let strength: Float
        /// Optional eased strength when hardware flash fires so heavy contrast/mood
        /// LUTs never overcook flash-lit skin.
        let flashStrength: Float?

        init(
            resourceName: String,
            strength: Float,
            flashStrength: Float? = nil
        ) {
            self.resourceName = resourceName
            self.strength = strength
            self.flashStrength = flashStrength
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
        // Pure 100% 3D LUT playback (no identity dilution, no whiteLift override)
        // so each film stock speaks with its authentic calibrated tonal curve and palette.
        // Flash captures dial back slightly to 0.85 to preserve natural flash skin tones.
        switch self {
        case .medium: BundledLUTSpec(resourceName: "H1_medium", strength: 1.0, flashStrength: 0.85)
        case .compact: BundledLUTSpec(resourceName: "G1_compact", strength: 1.0, flashStrength: 0.85)
        case .portrait: BundledLUTSpec(resourceName: "D2_portrait", strength: 1.0, flashStrength: 0.85)
        case .street: BundledLUTSpec(resourceName: "R1_street", strength: 1.0, flashStrength: 0.85)
        case .fujiNeg: BundledLUTSpec(resourceName: "F1_fujiNeg", strength: 1.0, flashStrength: 0.85)
        case .fujiReala: BundledLUTSpec(resourceName: "F2_fujiReala", strength: 1.0, flashStrength: 0.85)
        case .filmLook: BundledLUTSpec(resourceName: "S1_filmLook", strength: 1.0, flashStrength: 0.85)
        case .cinema: BundledLUTSpec(resourceName: "K1_cinema", strength: 1.0, flashStrength: 0.85)
        case .instant: BundledLUTSpec(resourceName: "I1_instant", strength: 1.0, flashStrength: 0.85)
        case .kodak645: BundledLUTSpec(resourceName: "K2_kodak645", strength: 1.0, flashStrength: 0.85)
        case .nostalgic: BundledLUTSpec(resourceName: "F3_nostalgic", strength: 1.0, flashStrength: 0.85)
        case .mono: BundledLUTSpec(resourceName: "M1_mono", strength: 1.0, flashStrength: 0.94)
        case .negative: BundledLUTSpec(resourceName: "N1_negative", strength: 1.0, flashStrength: 0.85)
        case .chrome: BundledLUTSpec(resourceName: "C1_chrome", strength: 1.0, flashStrength: 0.85)
        case .glow: BundledLUTSpec(resourceName: "P3_glow", strength: 1.0, flashStrength: 0.85)
        case .amber: BundledLUTSpec(resourceName: "A7_amber", strength: 1.0, flashStrength: 0.85)
        case .party: BundledLUTSpec(resourceName: "A8_party", strength: 1.0, flashStrength: 0.85)
        case .night: BundledLUTSpec(resourceName: "N2_night", strength: 1.0, flashStrength: 0.85)
        case .leica: BundledLUTSpec(resourceName: "L1_leica", strength: 1.0, flashStrength: 0.85)
        case .kodakGold: BundledLUTSpec(resourceName: "K3_kodakGold", strength: 1.0, flashStrength: 0.85)
        case .pocket4: BundledLUTSpec(resourceName: "V4_pocket4", strength: 1.0, flashStrength: 0.85)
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
        let cacheKey = "\(spec.resourceName)_\(Int((effectiveStrength * 1000).rounded()))_pure1"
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
                            let rLut = Float(rU16) * inv65535
                            let gLut = Float(gU16) * inv65535
                            let bLut = Float(bU16) * inv65535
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
