import Foundation

/// High-level fidelity classification derived from exact pixel comparison and SSIM.
public enum FidelityTier: String, Sendable, Codable {
    case pixelLossless
    case visuallyLossless
    case highFidelity
    case balanced
    case aggressive

    public var label: String {
        switch self {
        case .pixelLossless: return L("100% 像素无损")
        case .visuallyLossless: return L("视觉无损")
        case .highFidelity: return L("极高保真")
        case .balanced: return L("均衡保真")
        case .aggressive: return L("极限压缩")
        }
    }
}

/// Strategy stage that produced the final compressed image.
public enum CompressionStrategy: Equatable, Sendable, Codable {
    case originalKept
    case losslessMetadataStrip
    case losslessReencode(detail: String)
    case qualitySearch(quality: Double)
    case paletteQuantization(colors: Int, dithered: Bool)
    case adaptiveResize(scale: Double, quality: Double?, paletteColors: Int?)

    public var summary: String {
        switch self {
        case .originalKept:
            return L("保留原文件（已是最优无损）")
        case .losslessMetadataStrip:
            return L("无损移除冗余元信息（零重编码）")
        case .losslessReencode(let detail):
            return L("纯无损重构（{0}）", detail)
        case .qualitySearch(let quality):
            return String(format: L("原尺寸高保真压缩（品质 %.0f%%）"), quality * 100)
        case .paletteQuantization(let colors, let dithered):
            return dithered
                ? L("原尺寸智能调色板（{0} 色 · 柔化抖动）", colors)
                : L("原尺寸智能调色板（{0} 色）", colors)
        case .adaptiveResize(let scale, let quality, let colors):
            let pct = Int((scale * 100).rounded())
            if let q = quality {
                return String(format: L("智能缩放 %d%% + 高品质（%.0f%%）"), pct, q * 100)
            } else if let c = colors {
                return L("智能缩放 {0}% + {1} 色调色板", pct, c)
            } else {
                return L("智能缩放 {0}%（无损编码）", pct)
            }
        }
    }
}

/// Perceptual quality metrics comparing compressed output to original pixels.
public struct QualityReport: Equatable, Sendable, Codable {
    public let isPixelLossless: Bool
    /// Structural Similarity Index in [0, 1]. 1.0 means identical.
    public let ssim: Double
    /// Peak Signal-to-Noise Ratio in dB (.infinity for exact match).
    public let psnr: Double

    public init(isPixelLossless: Bool, ssim: Double, psnr: Double) {
        self.isPixelLossless = isPixelLossless
        self.ssim = ssim
        self.psnr = psnr
    }

    public static let exact = QualityReport(isPixelLossless: true, ssim: 1.0, psnr: .infinity)
}

/// Complete result of a compression run.
public struct CompressionResult: Sendable {
    public let outputData: Data
    public let outputFormat: ImageFormat
    public let originalBytes: Int
    public let compressedBytes: Int
    public let targetBytes: Int?
    public let originalWidth: Int
    public let originalHeight: Int
    public let outputWidth: Int
    public let outputHeight: Int
    public let strategy: CompressionStrategy
    public let qualityReport: QualityReport
    public let reachedTarget: Bool
    public let elapsedSeconds: Double
    public let note: String?

    public init(
        outputData: Data,
        outputFormat: ImageFormat,
        originalBytes: Int,
        compressedBytes: Int,
        targetBytes: Int?,
        originalWidth: Int,
        originalHeight: Int,
        outputWidth: Int,
        outputHeight: Int,
        strategy: CompressionStrategy,
        qualityReport: QualityReport,
        reachedTarget: Bool,
        elapsedSeconds: Double,
        note: String? = nil
    ) {
        self.outputData = outputData
        self.outputFormat = outputFormat
        self.originalBytes = originalBytes
        self.compressedBytes = compressedBytes
        self.targetBytes = targetBytes
        self.originalWidth = originalWidth
        self.originalHeight = originalHeight
        self.outputWidth = outputWidth
        self.outputHeight = outputHeight
        self.strategy = strategy
        self.qualityReport = qualityReport
        self.reachedTarget = reachedTarget
        self.elapsedSeconds = elapsedSeconds
        self.note = note
    }

    /// Fraction of bytes saved (e.g. 0.65 means 65% smaller). Can be 0 if original was kept.
    public var savingsRatio: Double {
        guard originalBytes > 0 else { return 0 }
        return Double(originalBytes - compressedBytes) / Double(originalBytes)
    }

    public var isResized: Bool {
        outputWidth != originalWidth || outputHeight != originalHeight
    }

    public var fidelityTier: FidelityTier {
        if qualityReport.isPixelLossless {
            return .pixelLossless
        }
        if !isResized && qualityReport.ssim >= 0.985 {
            return .visuallyLossless
        }
        if qualityReport.ssim >= 0.95 {
            return .highFidelity
        }
        if qualityReport.ssim >= 0.90 {
            return .balanced
        }
        return .aggressive
    }
}

/// Metadata extracted from a source image before compression.
public struct SourceImageInfo: Equatable, Sendable {
    public let format: ImageFormat
    public let byteCount: Int
    public let width: Int
    public let height: Int
    public let orientation: UInt32
    public let hasAlphaChannel: Bool
    public let hasEffectiveAlpha: Bool
    public let isGrayscale: Bool
    public let colorProfileName: String?
    public let hasMetadata: Bool
    public let bitsPerComponent: Int
    public let isWideGamut: Bool
    public let isHDR: Bool
    public let frameCount: Int
    public let hasC2PA: Bool
    public let hasPrivacyMetadata: Bool
    public let hasProvenanceMetadata: Bool

    public init(
        format: ImageFormat,
        byteCount: Int,
        width: Int,
        height: Int,
        orientation: UInt32,
        hasAlphaChannel: Bool,
        hasEffectiveAlpha: Bool,
        isGrayscale: Bool,
        colorProfileName: String?,
        hasMetadata: Bool,
        bitsPerComponent: Int = 8,
        isWideGamut: Bool = false,
        isHDR: Bool = false,
        frameCount: Int = 1,
        hasC2PA: Bool = false,
        hasPrivacyMetadata: Bool = false,
        hasProvenanceMetadata: Bool = false
    ) {
        self.format = format
        self.byteCount = byteCount
        self.width = width
        self.height = height
        self.orientation = orientation
        self.hasAlphaChannel = hasAlphaChannel
        self.hasEffectiveAlpha = hasEffectiveAlpha
        self.isGrayscale = isGrayscale
        self.colorProfileName = colorProfileName
        self.hasMetadata = hasMetadata
        self.bitsPerComponent = bitsPerComponent
        self.isWideGamut = isWideGamut
        self.isHDR = isHDR
        self.frameCount = frameCount
        self.hasC2PA = hasC2PA
        self.hasPrivacyMetadata = hasPrivacyMetadata
        self.hasProvenanceMetadata = hasProvenanceMetadata
    }
}
