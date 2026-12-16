import Foundation

/// Simple 8-bit RGB color used for alpha-flattening backgrounds (e.g. PNG -> JPEG/BMP).
public struct RGB8Color: Equatable, Hashable, Sendable, Codable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8

    public init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    public static let white = RGB8Color(r: 255, g: 255, b: 255)
    public static let black = RGB8Color(r: 0, g: 0, b: 0)
    public static let neutralGray = RGB8Color(r: 245, g: 245, b: 247)

    public var hexString: String {
        String(format: "#%02X%02X%02X", r, g, b)
    }

    /// Parses `#RRGGBB`, `RRGGBB`, `#RGB`, `"white"`, or `"black"`.
    public static func parse(_ raw: String) -> RGB8Color? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed == "white" { return .white }
        if trimmed == "black" { return .black }

        let hex = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        if hex.count == 3 {
            let chars = Array(hex)
            let expanded = "\(chars[0])\(chars[0])\(chars[1])\(chars[1])\(chars[2])\(chars[2])"
            return parse(expanded)
        }
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        return RGB8Color(
            r: UInt8((value >> 16) & 0xFF),
            g: UInt8((value >> 8) & 0xFF),
            b: UInt8(value & 0xFF)
        )
    }
}

// MARK: - Resize Options

/// How target width and height interact when both are specified.
public enum ResizeFitMode: String, CaseIterable, Sendable, Codable, Identifiable {
    /// Scale proportionally to fit inside (width x height) without cropping.
    case fit
    /// Scale proportionally to fill (width x height) and center-crop overflow.
    case fill
    /// Stretch to exact (width x height) ignoring aspect ratio.
    case stretch

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fit: return L("等比适应")
        case .fill: return L("裁切填满")
        case .stretch: return L("强制拉伸")
        }
    }
}

/// Strategy describing target dimensions for resizing.
public enum ResizeMode: Equatable, Hashable, Sendable, Codable {
    /// Target pixel dimensions (`width` and/or `height`; nil dimension preserves aspect ratio).
    case dimensions(width: Int?, height: Int?, fit: ResizeFitMode)
    /// Scale by percentage factor (e.g. `0.5` = 50%, `2.0` = 200%).
    case percentage(Double)
    /// Clamp the longest edge to `pixels`.
    case maxLongEdge(Int)
}

/// Complete configuration for the Resize operation.
public struct ResizeOptions: Equatable, Hashable, Sendable, Codable {
    public var mode: ResizeMode
    /// When true, images already smaller than the requested size are NOT upscaled.
    public var preventUpscaling: Bool
    /// Output format (nil = keep original format when encodable, else PNG/JPEG).
    public var outputFormat: ImageFormat?
    /// Encoding quality (0.1...1.0) for lossy formats (JPEG/HEIC/AVIF).
    public var quality: Double
    /// Strip bulky EXIF/XMP metadata while retaining ICC profile & upright orientation.
    public var stripMetadata: Bool

    public init(
        mode: ResizeMode = .percentage(0.5),
        preventUpscaling: Bool = false,
        outputFormat: ImageFormat? = nil,
        quality: Double = 0.92,
        stripMetadata: Bool = true
    ) {
        self.mode = mode
        self.preventUpscaling = preventUpscaling
        self.outputFormat = outputFormat
        self.quality = max(0.05, min(1.0, quality))
        self.stripMetadata = stripMetadata
    }
}

// MARK: - Format Conversion Options

/// Complete configuration for the Format Conversion operation.
public struct ConvertOptions: Equatable, Hashable, Sendable, Codable {
    public var targetFormat: ImageFormat
    /// Quality (0.05...1.0) used for JPEG / HEIC / AVIF.
    public var quality: Double
    /// Background color used when flattening transparent images into JPEG or BMP.
    public var backgroundColor: RGB8Color
    /// Strip bulky EXIF/XMP metadata while keeping ICC color profile & orientation.
    public var stripMetadata: Bool

    public init(
        targetFormat: ImageFormat = .heic,
        quality: Double = 0.90,
        backgroundColor: RGB8Color = .white,
        stripMetadata: Bool = true
    ) {
        self.targetFormat = targetFormat
        self.quality = max(0.05, min(1.0, quality))
        self.backgroundColor = backgroundColor
        self.stripMetadata = stripMetadata
    }
}

// MARK: - Crop & Transform Options

/// Exact clockwise 90-degree rotation increments (zero interpolation blur!).
public enum RotationAngle: Int, CaseIterable, Sendable, Codable, Identifiable {
    case deg0 = 0
    case deg90 = 90
    case deg180 = 180
    case deg270 = 270

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .deg0: return "0°"
        case .deg90: return L("90° 顺时针")
        case .deg180: return "180°"
        case .deg270: return L("90° 逆时针")
        }
    }

    public func rotatedClockwise() -> RotationAngle {
        RotationAngle(rawValue: (rawValue + 90) % 360) ?? .deg0
    }

    public func rotatedCounterClockwise() -> RotationAngle {
        RotationAngle(rawValue: (rawValue + 270) % 360) ?? .deg0
    }

    public static func fromDegrees(_ degrees: Int) -> RotationAngle? {
        let normalized = ((degrees % 360) + 360) % 360
        return RotationAngle(rawValue: normalized)
    }
}

/// Top-left origin pixel crop rectangle applied AFTER rotation and flipping.
public struct PixelCropRect: Equatable, Hashable, Sendable, Codable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// Parse `"x,y,width,height"` string.
    public static func parse(_ raw: String) -> PixelCropRect? {
        let parts = raw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .compactMap(Int.init)
        guard parts.count == 4, parts[2] > 0, parts[3] > 0 else { return nil }
        return PixelCropRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
    }
}

/// Normalized crop rectangle in `[0, 1]` coordinates (top-left origin), convenient for interactive GUI overlays.
public struct NormalizedCropRect: Equatable, Hashable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public static let full = NormalizedCropRect(x: 0, y: 0, width: 1, height: 1)

    public init(x: Double, y: Double, width: Double, height: Double) {
        let cx = max(0.0, min(1.0, x))
        let cy = max(0.0, min(1.0, y))
        self.x = cx
        self.y = cy
        self.width = max(0.01, min(1.0 - cx, width))
        self.height = max(0.01, min(1.0 - cy, height))
    }

    public var isFullImage: Bool {
        x <= 0.0005 && y <= 0.0005 && width >= 0.999 && height >= 0.999
    }

    public func toPixelRect(imageWidth: Int, imageHeight: Int) -> PixelCropRect {
        let px = max(0, min(imageWidth - 1, Int((x * Double(imageWidth)).rounded())))
        let py = max(0, min(imageHeight - 1, Int((y * Double(imageHeight)).rounded())))
        let pw = max(1, min(imageWidth - px, Int((width * Double(imageWidth)).rounded())))
        let ph = max(1, min(imageHeight - py, Int((height * Double(imageHeight)).rounded())))
        return PixelCropRect(x: px, y: py, width: pw, height: ph)
    }
}

/// Common aspect ratios for centered or interactive cropping.
public enum AspectRatioPreset: String, CaseIterable, Sendable, Codable, Identifiable {
    case free = "free"
    case square = "1:1"
    case r4x3 = "4:3"
    case r3x2 = "3:2"
    case r16x9 = "16:9"
    case r9x16 = "9:16"
    case r3x4 = "3:4"

    public var id: String { rawValue }

    public var displayName: String {
        self == .free ? L("自由比例") : rawValue
    }

    /// Width / Height ratio (`nil` for `.free`).
    public var ratio: Double? {
        switch self {
        case .free: return nil
        case .square: return 1.0
        case .r4x3: return 4.0 / 3.0
        case .r3x2: return 3.0 / 2.0
        case .r16x9: return 16.0 / 9.0
        case .r9x16: return 9.0 / 16.0
        case .r3x4: return 3.0 / 4.0
        }
    }

    /// Parse string ratios like `"1:1"`, `"16:9"`, `"4:3"`, `"3:2"`, `"2.35:1"`, or `"free"`.
    public static func parseRatio(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed == "free" { return nil }
        if let preset = AspectRatioPreset(rawValue: trimmed) {
            return preset.ratio
        }
        let sep: Character = trimmed.contains(":") ? ":" : (trimmed.contains("/") ? "/" : ":")
        let parts = trimmed.split(separator: sep).compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        if parts.count == 2, parts[0] > 0, parts[1] > 0 {
            return parts[0] / parts[1]
        }
        if let val = Double(trimmed), val > 0 {
            return val
        }
        return nil
    }
}

/// Complete configuration for Crop & Rotate/Flip.
/// Execution order is always: **Rotate -> Flip Horizontal/Vertical -> Crop**.
public struct TransformOptions: Equatable, Hashable, Sendable, Codable {
    public var rotation: RotationAngle
    public var flipHorizontal: Bool
    public var flipVertical: Bool
    /// Explicit pixel crop rectangle in post-rotate/post-flip coordinates (takes priority over `aspectRatioCrop`).
    public var cropRect: PixelCropRect?
    /// Optional centered aspect-ratio crop (width / height) when `cropRect` is nil.
    public var centeredAspectRatio: Double?
    /// Output format (nil = keep original format when encodable).
    public var outputFormat: ImageFormat?
    /// Quality (0.05...1.0) for lossy output formats.
    public var quality: Double
    /// Strip bulky metadata while keeping ICC color profile.
    public var stripMetadata: Bool

    public init(
        rotation: RotationAngle = .deg0,
        flipHorizontal: Bool = false,
        flipVertical: Bool = false,
        cropRect: PixelCropRect? = nil,
        centeredAspectRatio: Double? = nil,
        outputFormat: ImageFormat? = nil,
        quality: Double = 0.92,
        stripMetadata: Bool = true
    ) {
        self.rotation = rotation
        self.flipHorizontal = flipHorizontal
        self.flipVertical = flipVertical
        self.cropRect = cropRect
        self.centeredAspectRatio = centeredAspectRatio
        self.outputFormat = outputFormat
        self.quality = max(0.05, min(1.0, quality))
        self.stripMetadata = stripMetadata
    }

    public var isIdentity: Bool {
        rotation == .deg0 && !flipHorizontal && !flipVertical && cropRect == nil && centeredAspectRatio == nil
    }
}

// MARK: - Unified Operation Result

/// Result produced by Resize, Convert, or Crop/Transform operations.
public struct ImageOperationResult: Sendable {
    public let operation: String
    public let outputData: Data
    public let outputFormat: ImageFormat
    public let originalBytes: Int
    public let outputBytes: Int
    public let originalWidth: Int
    public let originalHeight: Int
    public let outputWidth: Int
    public let outputHeight: Int
    public let summary: String
    public let elapsedSeconds: Double

    public init(
        operation: String,
        outputData: Data,
        outputFormat: ImageFormat,
        originalBytes: Int,
        outputBytes: Int,
        originalWidth: Int,
        originalHeight: Int,
        outputWidth: Int,
        outputHeight: Int,
        summary: String,
        elapsedSeconds: Double
    ) {
        self.operation = operation
        self.outputData = outputData
        self.outputFormat = outputFormat
        self.originalBytes = originalBytes
        self.outputBytes = outputBytes
        self.originalWidth = originalWidth
        self.originalHeight = originalHeight
        self.outputWidth = outputWidth
        self.outputHeight = outputHeight
        self.summary = summary
        self.elapsedSeconds = elapsedSeconds
    }

    public var sizeDeltaRatio: Double {
        guard originalBytes > 0 else { return 0 }
        return Double(originalBytes - outputBytes) / Double(originalBytes)
    }
}
