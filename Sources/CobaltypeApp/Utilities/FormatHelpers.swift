import AppKit
import Foundation
import CobaltypeCore

enum FormatHelpers {
    /// Formats byte count cleanly as B / KB / MB (using binary 1024 units consistent with target size input).
    static func formatBytes(_ bytes: Int) -> String {
        if bytes < 1024 {
            return "\(bytes) B"
        }
        let kb = Double(bytes) / 1024.0
        if kb < 1024.0 {
            if kb >= 100 {
                return String(format: "%.0f KB", kb)
            }
            return String(format: "%.1f KB", kb)
        }
        let mb = kb / 1024.0
        return String(format: "%.2f MB", mb)
    }

    static func formatSavings(_ ratio: Double) -> String {
        let pct = ratio * 100.0
        if pct <= 0.05 {
            return "0%"
        }
        if pct < 10.0 {
            return String(format: "-%.1f%%", pct)
        }
        return String(format: "-%.0f%%", pct)
    }

    static func formatSSIM(_ report: QualityReport) -> String {
        if report.isPixelLossless {
            return L("100% 像素一致")
        }
        return String(format: "SSIM %.2f%%", report.ssim * 100.0)
    }

    static func formatPSNR(_ report: QualityReport) -> String {
        if report.isPixelLossless || report.psnr.isInfinite {
            return "∞ dB"
        }
        return String(format: "%.1f dB", report.psnr)
    }

    static func formatElapsed(_ seconds: Double) -> String {
        if seconds < 1.0 {
            return "\(Int((seconds * 1000).rounded())) ms"
        }
        return String(format: "%.2f s", seconds)
    }

    /// Creates a crisp square thumbnail `NSImage` for the sidebar list.
    static func makeThumbnail(from cgImage: CGImage, maxPixelSize: Int = 128) -> NSImage {
        let w = cgImage.width
        let h = cgImage.height
        let longest = max(w, h)
        let scale = longest > maxPixelSize ? CGFloat(maxPixelSize) / CGFloat(longest) : 1.0
        let dstW = max(1, Int((CGFloat(w) * scale).rounded()))
        let dstH = max(1, Int((CGFloat(h) * scale).rounded()))

        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        if let ctx = CGContext(
            data: nil,
            width: dstW,
            height: dstH,
            bitsPerComponent: 8,
            bytesPerRow: dstW * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) {
            ctx.interpolationQuality = .high
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: dstW, height: dstH))
            if let thumbCG = ctx.makeImage() {
                return NSImage(cgImage: thumbCG, size: NSSize(width: dstW, height: dstH))
            }
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: w, height: h))
    }

    /// Generates an `NSImage` from compressed `Data` honoring upright pixel size (1:1 points for smooth SwiftUI scaling).
    static func makePreviewNSImage(from data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let loaded = try? ImageLoader.load(data: data) else {
            return NSImage(data: data)
        }
        _ = source
        return NSImage(
            cgImage: loaded.cgImage,
            size: NSSize(width: loaded.info.width, height: loaded.info.height)
        )
    }

    static func makePreviewNSImage(from loaded: LoadedImage) -> NSImage {
        NSImage(
            cgImage: loaded.cgImage,
            size: NSSize(width: loaded.info.width, height: loaded.info.height)
        )
    }
}
