import Foundation
import UniformTypeIdentifiers

/// Supported input and output image formats.
public enum ImageFormat: String, CaseIterable, Sendable, Codable, Identifiable {
    case jpeg
    case png
    case heic
    case avif
    case webp
    case tiff
    case bmp
    case gif
    case unknown

    public var id: String { rawValue }

    /// Formats natively supported as compression output targets.
    public static let outputFormats: [ImageFormat] = [.jpeg, .png, .heic, .avif]

    /// Formats natively supported as format-conversion targets.
    public static let convertibleOutputFormats: [ImageFormat] = [.jpeg, .png, .heic, .avif, .tiff, .bmp]

    public var displayName: String {
        switch self {
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        case .heic: return "HEIC"
        case .avif: return "AVIF"
        case .webp: return "WebP"
        case .tiff: return "TIFF"
        case .bmp: return "BMP"
        case .gif: return "GIF"
        case .unknown: return L("未知格式")
        }
    }

    public var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .heic: return "heic"
        case .avif: return "avif"
        case .webp: return "webp"
        case .tiff: return "tiff"
        case .bmp: return "bmp"
        case .gif: return "gif"
        case .unknown: return "png"
        }
    }

    public var uti: String {
        switch self {
        case .jpeg: return UTType.jpeg.identifier
        case .png: return UTType.png.identifier
        case .heic: return UTType.heic.identifier
        case .avif: return "public.avif"
        case .webp: return UTType.webP.identifier
        case .tiff: return UTType.tiff.identifier
        case .bmp: return UTType.bmp.identifier
        case .gif: return UTType.gif.identifier
        case .unknown: return UTType.png.identifier
        }
    }

    public var utType: UTType {
        UTType(uti) ?? .png
    }

    public var supportsAlpha: Bool {
        switch self {
        case .png, .heic, .avif, .webp, .tiff, .gif:
            return true
        case .jpeg, .bmp, .unknown:
            return false
        }
    }

    public var supportsLossyQuality: Bool {
        switch self {
        case .jpeg, .heic, .avif:
            return true
        case .png, .webp, .tiff, .bmp, .gif, .unknown:
            return false
        }
    }

    public var canEncodeNatively: Bool {
        switch self {
        case .jpeg, .png, .heic, .avif, .tiff, .bmp:
            return true
        default:
            return false
        }
    }

    public var canCompressNatively: Bool {
        switch self {
        case .jpeg, .png, .heic, .avif:
            return true
        default:
            return false
        }
    }

    public static func from(uti: String?) -> ImageFormat {
        guard let uti = uti?.lowercased() else { return .unknown }
        switch uti {
        case "public.jpeg", "public.jpg":
            return .jpeg
        case "public.png":
            return .png
        case "public.heic", "public.heif":
            return .heic
        case "public.avif":
            return .avif
        case "org.webmproject.webp":
            return .webp
        case "public.tiff":
            return .tiff
        case "com.microsoft.bmp":
            return .bmp
        case "com.compuserve.gif":
            return .gif
        default:
            if uti.contains("heic") || uti.contains("heif") { return .heic }
            if uti.contains("jpeg") || uti.contains("jpg") { return .jpeg }
            if uti.contains("png") { return .png }
            if uti.contains("avif") { return .avif }
            if uti.contains("webp") { return .webp }
            return .unknown
        }
    }

    public static func from(fileExtension ext: String) -> ImageFormat {
        switch ext.lowercased() {
        case "jpg", "jpeg", "jpe": return .jpeg
        case "png": return .png
        case "heic", "heif": return .heic
        case "avif": return .avif
        case "webp": return .webp
        case "tif", "tiff": return .tiff
        case "bmp": return .bmp
        case "gif": return .gif
        default: return .unknown
        }
    }
}

/// Output format selection policy in the UI and engine.
public enum OutputFormatPolicy: Equatable, Hashable, Sendable, Codable {
    /// Keep the original format when natively encodable; otherwise choose the best lossless-compatible format.
    case keepOriginal
    /// Automatically evaluate formats (respecting transparency) to maximize perceptual fidelity under the target size.
    case smartAuto
    /// Force a specific output format.
    case fixed(ImageFormat)

    public var displayName: String {
        switch self {
        case .keepOriginal: return L("保持原格式")
        case .smartAuto: return L("智能最优格式")
        case .fixed(let format): return format.displayName
        }
    }
}
