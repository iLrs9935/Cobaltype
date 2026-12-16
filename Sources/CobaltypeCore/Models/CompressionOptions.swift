import Foundation

/// Unit used for target file size input.
public enum SizeUnit: String, CaseIterable, Sendable, Codable, Identifiable {
    case kb = "KB"
    case mb = "MB"

    public var id: String { rawValue }

    public var bytesMultiplier: Double {
        switch self {
        case .kb: return 1024.0
        case .mb: return 1024.0 * 1024.0
        }
    }
}

/// Primary compression mode.
public enum CompressionMode: String, CaseIterable, Sendable, Codable, Identifiable {
    /// Compress to fit within a user-specified target file size while preserving maximum fidelity.
    case targetSize
    /// Strictly lossless optimization only (zero pixel change).
    case losslessOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .targetSize: return L("目标大小")
        case .losslessOnly: return L("纯无损优化")
        }
    }
}

/// Options controlling how the compression engine runs.
public struct CompressionOptions: Equatable, Hashable, Sendable, Codable {
    public var mode: CompressionMode
    /// Target file size in bytes (used when `mode == .targetSize`).
    public var targetBytes: Int
    /// Output format strategy.
    public var formatPolicy: OutputFormatPolicy
    /// Strip non-essential metadata (EXIF, XMP, thumbnails) while ALWAYS keeping ICC color profiles & orientation.
    public var stripMetadata: Bool
    /// Granular metadata retention policy (when set, overrides legacy `stripMetadata` boolean).
    public var metadataPolicy: MetadataPolicy?
    /// Allow smooth Lanczos resolution downscaling only when keeping full resolution would cause noticeable artifacts.
    public var allowResizing: Bool
    /// Optional explicit max dimension (long edge in pixels) if user wants an upper bound; nil means unlimited.
    public var maxLongEdge: Int?

    public var effectiveMetadataPolicy: MetadataPolicy {
        metadataPolicy ?? MetadataPolicy.fromLegacyStripFlag(stripMetadata)
    }

    public init(
        mode: CompressionMode = .targetSize,
        targetBytes: Int = 500 * 1024,
        formatPolicy: OutputFormatPolicy = .keepOriginal,
        stripMetadata: Bool = true,
        metadataPolicy: MetadataPolicy? = nil,
        allowResizing: Bool = true,
        maxLongEdge: Int? = nil
    ) {
        self.mode = mode
        self.targetBytes = targetBytes
        self.formatPolicy = formatPolicy
        self.stripMetadata = stripMetadata
        self.metadataPolicy = metadataPolicy
        self.allowResizing = allowResizing
        self.maxLongEdge = maxLongEdge
    }
}
