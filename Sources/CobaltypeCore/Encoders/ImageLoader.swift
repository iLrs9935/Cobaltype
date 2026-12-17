import Accelerate
import CoreGraphics
import Foundation
import ImageIO

public enum ImageLoadError: Error, LocalizedError, Sendable {
    case invalidImageData
    case decodeFailed
    case pixelExtractionFailed

    public var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return L("无法识别图片数据，文件可能已损坏或格式不受支持。")
        case .decodeFailed:
            return L("解码图片失败。")
        case .pixelExtractionFailed:
            return L("无法读取图片像素数据。")
        }
    }
}

/// Decoded image representation ready for lossless inspection, quantization, resizing, and encoding.
public struct LoadedImage: @unchecked Sendable {
    public let originalData: Data
    public let info: SourceImageInfo
    /// Upright (orientation-normalized) CGImage preserving original color space and bit depth when unmodified.
    public let cgImage: CGImage
    /// Upright straight (unpremultiplied) RGBA8 pixel bytes, `width * height * 4`.
    public let rgbaPixels: [UInt8]
    /// Original color space (fallback sRGB).
    public let colorSpace: CGColorSpace
    /// Raw ICC profile bytes extracted from `colorSpace`, if any.
    public let iccProfileData: Data?
    /// Exact unique RGBA colors if the image contains <= 256 unique colors (enables 100% lossless indexed PNG).
    public let exactPalette: [RGBA8]?
    /// Original ImageIO properties dictionary (used when preserving metadata under `MetadataPolicy`).
    public let originalProperties: [CFString: Any]?
    /// Decoded PNG `tEXt`/`iTXt`/`zTXt` chunks if input is PNG.
    public let pngTextChunks: [PNGTextChunk]
    /// Extracted raw XMP packet if embedded in container.
    public let rawXMP: String?
    /// Privacy vs provenance metadata classification summary.
    public let metadataAudit: MetadataAuditSummary

    public init(
        originalData: Data,
        info: SourceImageInfo,
        cgImage: CGImage,
        rgbaPixels: [UInt8],
        colorSpace: CGColorSpace,
        iccProfileData: Data?,
        exactPalette: [RGBA8]?,
        originalProperties: [CFString: Any]?,
        pngTextChunks: [PNGTextChunk] = [],
        rawXMP: String? = nil,
        metadataAudit: MetadataAuditSummary? = nil
    ) {
        self.originalData = originalData
        self.info = info
        self.cgImage = cgImage
        self.rgbaPixels = rgbaPixels
        self.colorSpace = colorSpace
        self.iccProfileData = iccProfileData
        self.exactPalette = exactPalette
        self.originalProperties = originalProperties
        self.pngTextChunks = pngTextChunks
        self.rawXMP = rawXMP
        self.metadataAudit = metadataAudit ?? MetadataProcessor.inspect(
            rawData: originalData,
            properties: originalProperties,
            pngTextChunks: pngTextChunks,
            xmpString: rawXMP
        )
    }
}

/// Unified in-memory image representation passed between pipeline steps in `RecipeEngine` and engines.
/// Avoids repeated lossy intermediate re-encoding and tracks high-bit-depth pass-through vs 8-bit edits.
public struct ImageWorkSurface: @unchecked Sendable {
    public var cgImage: CGImage
    public var rgbaPixels: [UInt8]
    public var width: Int
    public var height: Int
    public var colorSpace: CGColorSpace
    public var iccProfileData: Data?
    public var hasEffectiveAlpha: Bool
    public var isGrayscale: Bool
    public var exactPalette: [RGBA8]?
    public var bitsPerComponent: Int
    public var isWideGamut: Bool
    public var isHDR: Bool
    public var sourceFormat: ImageFormat
    public var originalData: Data?
    public var originalProperties: [CFString: Any]?
    public var pngTextChunks: [PNGTextChunk]
    public var rawXMP: String?
    public var sourceHadC2PA: Bool
    public var pixelsModified: Bool
    public var provenanceWarnings: [String]

    public var isSRGB: Bool {
        (colorSpace.name as String?) == (CGColorSpace.sRGB as String)
    }

    public init(from loaded: LoadedImage) {
        self.cgImage = loaded.cgImage
        self.rgbaPixels = loaded.rgbaPixels
        self.width = loaded.info.width
        self.height = loaded.info.height
        self.colorSpace = loaded.colorSpace
        self.iccProfileData = loaded.iccProfileData
        self.hasEffectiveAlpha = loaded.info.hasEffectiveAlpha
        self.isGrayscale = loaded.info.isGrayscale
        self.exactPalette = loaded.exactPalette
        self.bitsPerComponent = loaded.info.bitsPerComponent
        self.isWideGamut = loaded.info.isWideGamut
        self.isHDR = loaded.info.isHDR
        self.sourceFormat = loaded.info.format
        self.originalData = loaded.originalData
        self.originalProperties = loaded.originalProperties
        self.pngTextChunks = loaded.pngTextChunks
        self.rawXMP = loaded.rawXMP
        self.sourceHadC2PA = loaded.info.hasC2PA
        self.pixelsModified = false
        self.provenanceWarnings = []
    }

    public init(
        rgbaPixels: [UInt8],
        width: Int,
        height: Int,
        colorSpace: CGColorSpace,
        iccProfileData: Data? = nil,
        sourceFormat: ImageFormat = .png,
        originalProperties: [CFString: Any]? = nil,
        pngTextChunks: [PNGTextChunk] = [],
        rawXMP: String? = nil,
        sourceHadC2PA: Bool = false
    ) throws {
        let analysis = ImageLoader.analyzeRGBA(rgbaPixels)
        guard let cg = ImageLoader.makeCGImage(
            rgbaPixels: rgbaPixels,
            width: width,
            height: height,
            colorSpace: colorSpace,
            hasAlpha: analysis.hasEffectiveAlpha
        ) else {
            throw ImageLoadError.pixelExtractionFailed
        }
        self.cgImage = cg
        self.rgbaPixels = rgbaPixels
        self.width = width
        self.height = height
        self.colorSpace = colorSpace
        self.iccProfileData = iccProfileData ?? (colorSpace.copyICCData() as Data?)
        self.hasEffectiveAlpha = analysis.hasEffectiveAlpha
        self.isGrayscale = analysis.isGrayscale
        self.exactPalette = analysis.exactPalette
        self.bitsPerComponent = 8
        self.isWideGamut = ImageLoader.isWideGamutColorSpace(colorSpace)
        self.isHDR = false
        self.sourceFormat = sourceFormat
        self.originalData = nil
        self.originalProperties = originalProperties
        self.pngTextChunks = pngTextChunks
        self.rawXMP = rawXMP
        self.sourceHadC2PA = sourceHadC2PA
        self.pixelsModified = true
        self.provenanceWarnings = []
    }

    /// Replace pixel buffer after an 8-bit pixel operation while preserving color space & provenance context.
    public mutating func updatePixels(
        _ newPixels: [UInt8],
        width newW: Int,
        height newH: Int,
        newColorSpace: CGColorSpace? = nil,
        reasonWarning: String? = nil
    ) throws {
        let cs = newColorSpace ?? colorSpace
        let analysis = ImageLoader.analyzeRGBA(newPixels)
        guard let cg = ImageLoader.makeCGImage(
            rgbaPixels: newPixels,
            width: newW,
            height: newH,
            colorSpace: cs,
            hasAlpha: analysis.hasEffectiveAlpha
        ) else {
            throw ImageLoadError.pixelExtractionFailed
        }
        if bitsPerComponent > 8 || isHDR {
            provenanceWarnings.append(L("此步骤在 8-bit Straight RGBA 像素管线执行，原始 {0}-bit/HDR 信息已归一化至 8-bit。", bitsPerComponent))
            bitsPerComponent = 8
            isHDR = false
        }
        self.rgbaPixels = newPixels
        self.width = newW
        self.height = newH
        self.colorSpace = cs
        if newColorSpace != nil {
            self.iccProfileData = cs.copyICCData() as Data?
            self.isWideGamut = ImageLoader.isWideGamutColorSpace(cs)
        }
        self.cgImage = cg
        self.hasEffectiveAlpha = analysis.hasEffectiveAlpha
        self.isGrayscale = analysis.isGrayscale
        self.exactPalette = analysis.exactPalette
        self.originalData = nil
        self.pixelsModified = true
        if let reasonWarning {
            provenanceWarnings.append(reasonWarning)
        }
        if sourceHadC2PA && !provenanceWarnings.contains(where: { $0.contains("C2PA") }) {
            provenanceWarnings.append(L("像素内容已修改，原有 C2PA 签名已失效，导出时不会复制失效签名。"))
        }
    }

    /// Convert current surface into a synthetic `LoadedImage` for engines expecting `LoadedImage`.
    public func asLoadedImage(byteCountOverride: Int? = nil) -> LoadedImage {
        let info = SourceImageInfo(
            format: sourceFormat,
            byteCount: byteCountOverride ?? originalData?.count ?? (width * height * 4),
            width: width,
            height: height,
            orientation: 1,
            hasAlphaChannel: hasEffectiveAlpha,
            hasEffectiveAlpha: hasEffectiveAlpha,
            isGrayscale: isGrayscale,
            colorProfileName: (colorSpace.name as String?) ?? (iccProfileData != nil ? "Embedded ICC" : nil),
            hasMetadata: originalProperties != nil || !pngTextChunks.isEmpty || rawXMP != nil,
            bitsPerComponent: bitsPerComponent,
            isWideGamut: isWideGamut,
            isHDR: isHDR,
            frameCount: 1,
            hasC2PA: sourceHadC2PA && !pixelsModified,
            hasPrivacyMetadata: false,
            hasProvenanceMetadata: !pngTextChunks.isEmpty || rawXMP != nil || sourceHadC2PA
        )
        return LoadedImage(
            originalData: originalData ?? Data(),
            info: info,
            cgImage: cgImage,
            rgbaPixels: rgbaPixels,
            colorSpace: colorSpace,
            iccProfileData: iccProfileData,
            exactPalette: exactPalette,
            originalProperties: originalProperties,
            pngTextChunks: pngTextChunks,
            rawXMP: rawXMP
        )
    }
}

/// Straight 8-bit RGBA color tuple.
public struct RGBA8: Hashable, Equatable, Sendable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8
    public var a: UInt8

    @inlinable
    public init(r: UInt8, g: UInt8, b: UInt8, a: UInt8 = 255) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    @inlinable
    public var packed: UInt32 {
        (UInt32(r) << 24) | (UInt32(g) << 16) | (UInt32(b) << 8) | UInt32(a)
    }

    @inlinable
    public init(packed: UInt32) {
        self.r = UInt8((packed >> 24) & 0xFF)
        self.g = UInt8((packed >> 16) & 0xFF)
        self.b = UInt8((packed >> 8) & 0xFF)
        self.a = UInt8(packed & 0xFF)
    }
}

public enum ImageLoader {
    /// Load and analyze an image from raw bytes.
    public static func load(data: Data) throws -> LoadedImage {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw ImageLoadError.invalidImageData
        }

        let frameCount = CGImageSourceGetCount(source)
        let sourceUTI = CGImageSourceGetType(source) as String?
        let format = ImageFormat.from(uti: sourceUTI)

        let rawProps = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let orientation = extractOrientation(from: rawProps)
        let hasMetadata = detectMetadata(in: rawProps)

        let decodeOptions: [CFString: Any] = [
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceShouldAllowFloat: true
        ]
        guard let rawImage = CGImageSourceCreateImageAtIndex(source, 0, decodeOptions as CFDictionary) else {
            throw ImageLoadError.decodeFailed
        }

        let targetColorSpace = normalizedColorSpace(for: rawImage)
        let iccData = targetColorSpace.copyICCData() as Data?
        let profileName = (targetColorSpace.name as String?) ?? (iccData != nil ? "Embedded ICC" : nil)
        let bitsPerComponent = rawImage.bitsPerComponent
        let isWideGamut = isWideGamutColorSpace(targetColorSpace)
        let isHDR = detectHDR(image: rawImage, colorSpace: targetColorSpace, properties: rawProps)

        // Normalize orientation so all downstream encoders/resizers work on upright pixels.
        let uprightImage: CGImage
        if orientation == 1 {
            uprightImage = rawImage
        } else {
            uprightImage = try applyOrientation(orientation, to: rawImage, colorSpace: targetColorSpace)
        }

        let width = uprightImage.width
        let height = uprightImage.height
        let rgbaPixels = try extractStraightRGBA8(from: uprightImage, colorSpace: targetColorSpace)

        let analysis = analyzeRGBA(rgbaPixels)
        let pngChunks = (format == .png) ? MetadataProcessor.extractPNGTextChunks(from: data) : []
        let rawXMP = MetadataProcessor.extractRawXMPString(from: data)
        let audit = MetadataProcessor.inspect(
            rawData: data,
            properties: rawProps,
            pngTextChunks: pngChunks,
            xmpString: rawXMP
        )

        let hasAlphaChannel: Bool = {
            switch uprightImage.alphaInfo {
            case .none, .noneSkipFirst, .noneSkipLast:
                return false
            default:
                return true
            }
        }()

        let info = SourceImageInfo(
            format: format,
            byteCount: data.count,
            width: width,
            height: height,
            orientation: orientation,
            hasAlphaChannel: hasAlphaChannel,
            hasEffectiveAlpha: analysis.hasEffectiveAlpha,
            isGrayscale: analysis.isGrayscale,
            colorProfileName: profileName,
            hasMetadata: hasMetadata || !pngChunks.isEmpty || rawXMP != nil || audit.hasProvenanceMetadata,
            bitsPerComponent: bitsPerComponent,
            isWideGamut: isWideGamut,
            isHDR: isHDR,
            frameCount: frameCount,
            hasC2PA: audit.hasC2PAContainerMarker,
            hasPrivacyMetadata: audit.hasPrivacyMetadata,
            hasProvenanceMetadata: audit.hasProvenanceMetadata
        )

        return LoadedImage(
            originalData: data,
            info: info,
            cgImage: uprightImage,
            rgbaPixels: rgbaPixels,
            colorSpace: targetColorSpace,
            iccProfileData: iccData,
            exactPalette: analysis.exactPalette,
            originalProperties: rawProps,
            pngTextChunks: pngChunks,
            rawXMP: rawXMP,
            metadataAudit: audit
        )
    }

    /// Lightweight metadata-only load for thumbnails/lists without full pixel analysis.
    public static func inspectQuick(data: Data) throws -> (format: ImageFormat, width: Int, height: Int) {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw ImageLoadError.invalidImageData
        }
        let format = ImageFormat.from(uti: CGImageSourceGetType(source) as String?)
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let orientation = extractOrientation(from: props)
        var w = (props?[kCGImagePropertyPixelWidth] as? Int) ?? 0
        var h = (props?[kCGImagePropertyPixelHeight] as? Int) ?? 0
        if (5...8).contains(orientation) {
            swap(&w, &h)
        }
        if w == 0 || h == 0, let img = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            w = img.width
            h = img.height
            if (5...8).contains(orientation) { swap(&w, &h) }
        }
        return (format, w, h)
    }

    // MARK: - Helpers

    private static func extractOrientation(from properties: [CFString: Any]?) -> UInt32 {
        guard let properties else { return 1 }
        if let top = properties[kCGImagePropertyOrientation] as? UInt32, (1...8).contains(top) {
            return top
        }
        if let topInt = properties[kCGImagePropertyOrientation] as? Int, (1...8).contains(topInt) {
            return UInt32(topInt)
        }
        if let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
           let orient = tiff[kCGImagePropertyTIFFOrientation] as? Int, (1...8).contains(orient) {
            return UInt32(orient)
        }
        return 1
    }

    private static func detectMetadata(in properties: [CFString: Any]?) -> Bool {
        guard let properties else { return false }
        let metaKeys: [CFString] = [
            kCGImagePropertyExifDictionary,
            kCGImagePropertyGPSDictionary,
            kCGImagePropertyIPTCDictionary,
            kCGImagePropertyTIFFDictionary,
            kCGImagePropertyMakerAppleDictionary
        ]
        for key in metaKeys {
            if let dict = properties[key] as? [AnyHashable: Any], !dict.isEmpty {
                return true
            }
        }
        return false
    }

    public static func normalizedColorSpace(for image: CGImage) -> CGColorSpace {
        if let cs = image.colorSpace, cs.model == .rgb {
            return cs
        }
        // Convert CMYK, Grayscale, Lab, or Indexed color spaces into sRGB for consistent RGB/RGBA pipelines.
        return CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    }

    public static func isWideGamutColorSpace(_ cs: CGColorSpace) -> Bool {
        if cs.isWideGamutRGB { return true }
        guard let name = cs.name as String? else { return false }
        let low = name.lowercased()
        return low.contains("p3") || low.contains("2020") || low.contains("adobergb")
            || low.contains("romm") || low.contains("prophoto") || low.contains("extended")
    }

    public static func detectHDR(
        image: CGImage,
        colorSpace: CGColorSpace,
        properties: [CFString: Any]?
    ) -> Bool {
        if CGColorSpaceUsesITUR_2100TF(colorSpace) { return true }
        let isFloat = image.bitmapInfo.contains(.floatComponents)
        if isFloat && image.bitsPerComponent >= 16 { return true }
        if let name = colorSpace.name as String?,
           (name.contains("HLG") || name.contains("PQ") || name.contains("ExtendedLinear")) {
            return true
        }
        if let props = properties, let headroom = props["Headroom" as CFString] as? Double, headroom > 1.01 {
            return true
        }
        return false
    }

    private static func applyOrientation(
        _ orientation: UInt32,
        to image: CGImage,
        colorSpace: CGColorSpace
    ) throws -> CGImage {
        let origW = image.width
        let origH = image.height
        let swapDims = (5...8).contains(orientation)
        let outW = swapDims ? origH : origW
        let outH = swapDims ? origW : origH

        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let ctx = CGContext(
            data: nil,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo.rawValue
        ) else {
            throw ImageLoadError.pixelExtractionFailed
        }

        var transform = CGAffineTransform.identity
        let w = CGFloat(outW)
        let h = CGFloat(outH)

        switch orientation {
        case 2: // Flip horizontal
            transform = CGAffineTransform(translationX: w, y: 0).scaledBy(x: -1, y: 1)
        case 3: // Rotate 180
            transform = CGAffineTransform(translationX: w, y: h).rotated(by: .pi)
        case 4: // Flip vertical
            transform = CGAffineTransform(translationX: 0, y: h).scaledBy(x: 1, y: -1)
        case 5: // Transpose
            transform = CGAffineTransform(translationX: 0, y: h).rotated(by: -.pi / 2).scaledBy(x: -1, y: 1)
        case 6: // Rotate 90 CW (in CoreGraphics bottom-left coords: rotate -90 around origin then translate y)
            transform = CGAffineTransform(translationX: 0, y: h).rotated(by: -.pi / 2)
        case 7: // Transverse
            transform = CGAffineTransform(translationX: w, y: 0).rotated(by: .pi / 2).scaledBy(x: -1, y: 1)
        case 8: // Rotate 90 CCW
            transform = CGAffineTransform(translationX: w, y: 0).rotated(by: .pi / 2)
        default:
            break
        }

        ctx.concatenate(transform)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: origW, height: origH))

        guard let rotated = ctx.makeImage() else {
            throw ImageLoadError.pixelExtractionFailed
        }
        return rotated
    }

    /// Extract exact straight (unpremultiplied) RGBA8888 pixels via Accelerate vImage (falls back to CGContext + unpremultiply).
    public static func extractStraightRGBA8(from image: CGImage, colorSpace: CGColorSpace) throws -> [UInt8] {
        let width = image.width
        let height = image.height
        let byteCount = width * height * 4
        var output = [UInt8](repeating: 0, count: byteCount)

        // Preferred path: vImageBuffer_InitWithCGImage directly into straight RGBA8888 without premultiplication loss.
        var format = vImage_CGImageFormat(
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            colorSpace: Unmanaged.passUnretained(colorSpace),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue | CGBitmapInfo.byteOrderDefault.rawValue),
            version: 0,
            decode: nil,
            renderingIntent: .defaultIntent
        )

        var buffer = vImage_Buffer()
        let vErr = vImageBuffer_InitWithCGImage(
            &buffer,
            &format,
            nil,
            image,
            vImage_Flags(kvImageNoFlags)
        )

        if vErr == kvImageNoError, let rawPtr = buffer.data {
            defer { free(rawPtr) }
            let srcRowBytes = buffer.rowBytes
            let dstRowBytes = width * 4
            output.withUnsafeMutableBytes { dstRaw in
                guard let dstBase = dstRaw.baseAddress else { return }
                if srcRowBytes == dstRowBytes {
                    memcpy(dstBase, rawPtr, byteCount)
                } else {
                    for y in 0..<height {
                        memcpy(dstBase.advanced(by: y * dstRowBytes), rawPtr.advanced(by: y * srcRowBytes), dstRowBytes)
                    }
                }
            }
            return output
        }

        // Fallback path: draw into premultiplied RGBA CGContext and unpremultiply via vImage.
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        let ok: Bool = output.withUnsafeMutableBytes { rawBuf in
            guard let base = rawBuf.baseAddress,
                  let ctx = CGContext(
                    data: base,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo.rawValue
                  ) else {
                return false
            }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else {
            throw ImageLoadError.pixelExtractionFailed
        }

        // Unpremultiply in-place if image has alpha
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            break
        default:
            output.withUnsafeMutableBytes { rawBuf in
                guard let base = rawBuf.baseAddress else { return }
                var src = vImage_Buffer(data: base, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width * 4)
                var dst = src
                vImageUnpremultiplyData_RGBA8888(&src, &dst, vImage_Flags(kvImageNoFlags))
            }
        }

        return output
    }

    /// Create a CGImage from straight RGBA8 pixels.
    public static func makeCGImage(
        rgbaPixels: [UInt8],
        width: Int,
        height: Int,
        colorSpace: CGColorSpace,
        hasAlpha: Bool
    ) -> CGImage? {
        let data = Data(rgbaPixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let alphaInfo: CGImageAlphaInfo = hasAlpha ? .last : .noneSkipLast
        let bitmapInfo = CGBitmapInfo(rawValue: alphaInfo.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    public struct PixelAnalysis: Sendable {
        public let hasEffectiveAlpha: Bool
        public let isGrayscale: Bool
        public let exactPalette: [RGBA8]?
    }

    public static func analyzeRGBA(_ rgba: [UInt8]) -> PixelAnalysis {
        var hasEffectiveAlpha = false
        var isGrayscale = true
        var uniqueColors = Set<UInt32>()
        uniqueColors.reserveCapacity(260)
        var exceededPaletteLimit = false

        let count = rgba.count
        rgba.withUnsafeBufferPointer { ptr in
            var i = 0
            while i + 3 < count {
                let r = ptr[i]
                let g = ptr[i + 1]
                let b = ptr[i + 2]
                let a = ptr[i + 3]

                if a < 255 {
                    hasEffectiveAlpha = true
                }
                if isGrayscale && (r != g || g != b) {
                    isGrayscale = false
                }
                if !exceededPaletteLimit {
                    // Canonicalize fully transparent pixels to (0,0,0,0) for optimal palette packing.
                    let packed: UInt32 = (a == 0) ? 0 : ((UInt32(r) << 24) | (UInt32(g) << 16) | (UInt32(b) << 8) | UInt32(a))
                    uniqueColors.insert(packed)
                    if uniqueColors.count > 256 {
                        exceededPaletteLimit = true
                        uniqueColors.removeAll(keepingCapacity: false)
                    }
                }
                i += 4
            }
        }

        let palette: [RGBA8]?
        if !exceededPaletteLimit && !uniqueColors.isEmpty {
            // Sort transparent colors first so PNG tRNS chunk can omit trailing 0xFF entries.
            palette = uniqueColors
                .map { RGBA8(packed: $0) }
                .sorted { lhs, rhs in
                    if lhs.a != rhs.a { return lhs.a < rhs.a }
                    return lhs.packed < rhs.packed
                }
        } else {
            palette = nil
        }

        return PixelAnalysis(
            hasEffectiveAlpha: hasEffectiveAlpha,
            isGrayscale: isGrayscale,
            exactPalette: palette
        )
    }
}
