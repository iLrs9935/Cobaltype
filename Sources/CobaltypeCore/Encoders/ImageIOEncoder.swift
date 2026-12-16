import CoreGraphics
import Foundation
import ImageIO

/// Native Apple ImageIO encoder for JPEG, HEIC, AVIF, and PNG.
/// Carefully preserves ICC color profiles and handles alpha compositing cleanly when targeting opaque formats like JPEG.
public enum ImageIOEncoder {
    /// Encode a `CGImage` to the specified format using native macOS ImageIO.
    /// - Parameters:
    ///   - cgImage: Upright `CGImage` with its color space intact.
    ///   - format: Output format (`.jpeg`, `.png`, `.heic`, `.avif`, `.tiff`, `.bmp`).
    ///   - quality: Lossy quality in `0.0...1.0` (used for `.jpeg`, `.heic`, `.avif`).
    ///   - hasEffectiveAlpha: Whether source contains non-opaque pixels (composited over `backgroundColor` for opaque formats).
    ///   - backgroundColor: Background RGB color used when flattening alpha for opaque formats (`.jpeg`, `.bmp`). Defaults to white.
    ///   - preservedProperties: Optional metadata dictionary to retain (orientation is always reset to 1 because `cgImage` is upright).
    public static func encode(
        cgImage: CGImage,
        format: ImageFormat,
        quality: Double,
        hasEffectiveAlpha: Bool,
        backgroundColor: RGB8Color = .white,
        preservedProperties: [CFString: Any]? = nil,
        metadataPolicy: MetadataPolicy? = nil
    ) -> Data? {
        guard format.canEncodeNatively else { return nil }

        let imageToEncode: CGImage
        let needsOpaque = !format.supportsAlpha
        if needsOpaque && hasEffectiveAlpha {
            imageToEncode = flattenAlpha(cgImage, background: backgroundColor) ?? cgImage
        } else if needsOpaque {
            imageToEncode = stripAlphaChannelIfPresent(cgImage) ?? cgImage
        } else {
            imageToEncode = cgImage
        }

        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            format.uti as CFString,
            1,
            nil
        ) else {
            return nil
        }

        var options: [CFString: Any] = [:]

        // Filter metadata according to explicit MetadataPolicy (or legacy preservedProperties when policy is nil)
        let effectiveProps: [CFString: Any]?
        if let policy = metadataPolicy {
            effectiveProps = MetadataProcessor.filterImageIOProperties(preservedProperties, policy: policy)
        } else {
            effectiveProps = MetadataProcessor.filterImageIOProperties(preservedProperties, policy: .keepAll)
        }
        if let props = effectiveProps {
            for (k, v) in props {
                options[k] = v
            }
        }
        options[kCGImagePropertyOrientation] = 1

        if format.supportsLossyQuality {
            let clampedQ = max(0.01, min(1.0, quality))
            options[kCGImageDestinationLossyCompressionQuality] = clampedQ
        }

        CGImageDestinationAddImage(dest, imageToEncode, options as CFDictionary)
        guard CGImageDestinationFinalize(dest), mutableData.length > 0 else {
            return nil
        }

        return mutableData as Data
    }

    private static func flattenAlpha(_ image: CGImage, background: RGB8Color) -> CGImage? {
        let cs = ImageLoader.normalizedColorSpace(for: image)
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        guard let ctx = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: image.width * 4,
            space: cs,
            bitmapInfo: bitmapInfo.rawValue
        ) else {
            return nil
        }
        ctx.setFillColor(
            red: CGFloat(background.r) / 255.0,
            green: CGFloat(background.g) / 255.0,
            blue: CGFloat(background.b) / 255.0,
            alpha: 1.0
        )
        ctx.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return ctx.makeImage()
    }

    private static func stripAlphaChannelIfPresent(_ image: CGImage) -> CGImage? {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return image
        default:
            let cs = ImageLoader.normalizedColorSpace(for: image)
            let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            guard let ctx = CGContext(
                data: nil,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: cs,
                bitmapInfo: bitmapInfo.rawValue
            ) else {
                return nil
            }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return ctx.makeImage()
        }
    }
}
