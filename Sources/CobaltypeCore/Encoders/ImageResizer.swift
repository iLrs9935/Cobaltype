import Accelerate
import CoreGraphics
import Foundation

/// High-quality Lanczos image resizer powered by Apple Accelerate (vImage).
/// Properly premultiplies alpha prior to resampling and un-premultiplies afterward to prevent dark fringing around transparent edges.
public enum ImageResizer {
    public struct ResizedImage: @unchecked Sendable {
        public let cgImage: CGImage
        public let rgbaPixels: [UInt8]
        public let width: Int
        public let height: Int
    }

    public static func resize(
        rgbaPixels: [UInt8],
        srcWidth: Int,
        srcHeight: Int,
        dstWidth: Int,
        dstHeight: Int,
        colorSpace: CGColorSpace,
        hasAlpha: Bool
    ) -> ResizedImage? {
        let targetW = max(1, dstWidth)
        let targetH = max(1, dstHeight)

        guard srcWidth > 0, srcHeight > 0, srcWidth <= rgbaPixels.count / 4 / srcHeight,
              targetW <= Int.max / 4 / targetH,
              UInt64(targetW * targetH * 4) <= ProcessInfo.processInfo.physicalMemory / 2 else { return nil }

        if targetW == srcWidth && targetH == srcHeight {
            guard let img = ImageLoader.makeCGImage(
                rgbaPixels: rgbaPixels,
                width: srcWidth,
                height: srcHeight,
                colorSpace: colorSpace,
                hasAlpha: hasAlpha
            ) else { return nil }
            return ResizedImage(cgImage: img, rgbaPixels: rgbaPixels, width: srcWidth, height: srcHeight)
        }

        // Work buffer in premultiplied RGBA when alpha is present to avoid dark-halo interpolation artifacts.
        var workingSrc = rgbaPixels
        if hasAlpha {
            workingSrc.withUnsafeMutableBytes { rawBuf in
                guard let base = rawBuf.baseAddress else { return }
                var buf = vImage_Buffer(
                    data: base,
                    height: vImagePixelCount(srcHeight),
                    width: vImagePixelCount(srcWidth),
                    rowBytes: srcWidth * 4
                )
                vImagePremultiplyData_RGBA8888(&buf, &buf, vImage_Flags(kvImageNoFlags))
            }
        }

        var dstPixels = [UInt8](repeating: 0, count: targetW * targetH * 4)
        let scaleErr: vImage_Error = workingSrc.withUnsafeMutableBytes { srcRaw in
            dstPixels.withUnsafeMutableBytes { dstRaw in
                guard let srcBase = srcRaw.baseAddress, let dstBase = dstRaw.baseAddress else {
                    return kvImageMemoryAllocationError
                }
                var srcBuf = vImage_Buffer(
                    data: srcBase,
                    height: vImagePixelCount(srcHeight),
                    width: vImagePixelCount(srcWidth),
                    rowBytes: srcWidth * 4
                )
                var dstBuf = vImage_Buffer(
                    data: dstBase,
                    height: vImagePixelCount(targetH),
                    width: vImagePixelCount(targetW),
                    rowBytes: targetW * 4
                )
                return vImageScale_ARGB8888(&srcBuf, &dstBuf, nil, vImage_Flags(kvImageHighQualityResampling))
            }
        }

        guard scaleErr == kvImageNoError else { return nil }

        if hasAlpha {
            dstPixels.withUnsafeMutableBytes { rawBuf in
                guard let base = rawBuf.baseAddress else { return }
                var buf = vImage_Buffer(
                    data: base,
                    height: vImagePixelCount(targetH),
                    width: vImagePixelCount(targetW),
                    rowBytes: targetW * 4
                )
                vImageUnpremultiplyData_RGBA8888(&buf, &buf, vImage_Flags(kvImageNoFlags))
            }
        }

        guard let cgImage = ImageLoader.makeCGImage(
            rgbaPixels: dstPixels,
            width: targetW,
            height: targetH,
            colorSpace: colorSpace,
            hasAlpha: hasAlpha
        ) else {
            return nil
        }

        return ResizedImage(cgImage: cgImage, rgbaPixels: dstPixels, width: targetW, height: targetH)
    }
}
