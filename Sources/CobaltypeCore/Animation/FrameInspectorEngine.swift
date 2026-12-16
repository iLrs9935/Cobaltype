import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum FrameInspectorError: Error, LocalizedError, Sendable {
    case invalidImageSource
    case frameIndexOutOfBounds(Int, count: Int)
    case decodeFrameFailed(Int)
    case contactSheetFailed
    case encodeAnimationFailed(String)
    case emptyFrameSelection

    public var errorDescription: String? {
        switch self {
        case .invalidImageSource:
            return L("无法解析动态图片文件，请确认其为有效的 GIF、APNG 或 Animated WebP。")
        case .frameIndexOutOfBounds(let idx, let count):
            return L("帧编号 {0} 超出范围（共 {1} 帧，有效范围 0...{2}）。", idx, count, max(0, count - 1))
        case .decodeFrameFailed(let idx):
            return L("解码第 {0} 帧失败。", idx)
        case .contactSheetFailed:
            return L("生成逐帧总览图（Contact Sheet）失败。")
        case .encodeAnimationFailed(let msg):
            return L("动态图片重新编码失败：{0}", msg)
        case .emptyFrameSelection:
            return L("没有选中任何可导出或保留的帧。")
        }
    }
}

/// Frame disposal mode parsed from GIF GCE or APNG `fcTL`.
public enum FrameDisposalMethod: String, Sendable, Codable {
    case unspecified = "unspecified"
    case keep = "keep"
    case restoreBackground = "restore_background"
    case restorePrevious = "restore_previous"
}

/// Frame blend mode (relevant for APNG `blend_op`).
public enum FrameBlendMode: String, Sendable, Codable {
    case over = "over"
    case source = "source"
}

/// Metadata for a single frame in an animated image timeline (original animation timeline, independent of playback speed).
public struct AnimationFrameInfo: Equatable, Sendable, Codable, Identifiable {
    public let index: Int
    public let timestampSeconds: Double
    public let durationSeconds: Double
    public let rect: PixelCropRect
    public let isPartialFrame: Bool
    public let disposalMethod: FrameDisposalMethod
    public let blendMode: FrameBlendMode

    public var id: Int { index }

    enum CodingKeys: String, CodingKey {
        case index
        case timestampSeconds = "timestamp_seconds"
        case durationSeconds = "duration_seconds"
        case rect
        case isPartialFrame = "is_partial_frame"
        case disposalMethod = "disposal_method"
        case blendMode = "blend_mode"
    }
}

/// Structured inspection report for an animated (or multi-frame) image.
public struct AnimationInspectReport: Equatable, Sendable, Codable {
    public let format: String
    public let isAnimated: Bool
    public let byteCount: Int
    public let formattedSize: String
    public let canvasWidth: Int
    public let canvasHeight: Int
    public let frameCount: Int
    public let totalDurationSeconds: Double
    public let averageFPS: Double
    public let loopCount: Int // 0 = infinite loop
    public let hasVariableFrameRate: Bool
    public let hasPartialFrames: Bool
    public let frames: [AnimationFrameInfo]
    public let metadataAudit: MetadataAuditSummary

    enum CodingKeys: String, CodingKey {
        case format
        case isAnimated = "is_animated"
        case byteCount = "byte_count"
        case formattedSize = "formatted_size"
        case canvasWidth = "canvas_width"
        case canvasHeight = "canvas_height"
        case frameCount = "frame_count"
        case totalDurationSeconds = "total_duration_seconds"
        case averageFPS = "average_fps"
        case loopCount = "loop_count"
        case hasVariableFrameRate = "has_variable_frame_rate"
        case hasPartialFrames = "has_partial_frames"
        case frames
        case metadataAudit = "metadata_audit"
    }
}

/// Frame selection filter for batch extraction.
public enum FrameSelectionMode: Equatable, Sendable {
    case all
    case indices([Int])
    case timeRange(startSeconds: Double, endSeconds: Double)
    case interval(everySeconds: Double)
}

/// Options for generating an AI-Agent-optimized Contact Sheet overview grid.
public struct ContactSheetOptions: Equatable, Sendable, Codable {
    public var columns: Int
    public var maxFrames: Int
    public var maxSheetWidth: Int
    public var cellPadding: Int
    public var showFrameNumbers: Bool
    public var showTimestamps: Bool
    public var outputFormat: ImageFormat
    public var quality: Double

    public init(
        columns: Int = 4,
        maxFrames: Int = 24,
        maxSheetWidth: Int = 1600,
        cellPadding: Int = 12,
        showFrameNumbers: Bool = true,
        showTimestamps: Bool = true,
        outputFormat: ImageFormat = .png,
        quality: Double = 0.90
    ) {
        self.columns = max(1, min(10, columns))
        self.maxFrames = max(1, min(120, maxFrames))
        self.maxSheetWidth = max(320, min(4096, maxSheetWidth))
        self.cellPadding = max(4, min(48, cellPadding))
        self.showFrameNumbers = showFrameNumbers
        self.showTimestamps = showTimestamps
        self.outputFormat = outputFormat.canEncodeNatively ? outputFormat : .png
        self.quality = max(0.2, min(1.0, quality))
    }
}

/// Generated Contact Sheet result including the exact frame index mapping so AI Agents can request full-res frames.
public struct ContactSheetResult: Sendable {
    public let outputData: Data
    public let outputFormat: ImageFormat
    public let width: Int
    public let height: Int
    public let columns: Int
    public let rows: Int
    public let includedFrameIndices: [Int]
    public let totalSourceFrames: Int
}

/// Extracted full-resolution composited frame output.
public struct ExtractedFrameResult: @unchecked Sendable {
    public let index: Int
    public let timestampSeconds: Double
    public let durationSeconds: Double
    public let width: Int
    public let height: Int
    public let cgImage: CGImage
    public let outputData: Data
    public let outputFormat: ImageFormat
}

/// Options for Phase 4 animated image editing (delete/reorder/retime/re-encode).
public struct AnimationEditOptions: Equatable, Sendable, Codable {
    /// Explicit ordered sequence of source frame indices to keep (`nil` = keep all in original order minus `deleteIndices`).
    public var frameOrder: [Int]?
    /// Source frame indices to remove (ignored when `frameOrder` is explicitly provided).
    public var deleteIndices: [Int]
    /// Per-frame duration overrides (`[sourceIndex: newDurationSeconds]`).
    public var durationOverrides: [Int: Double]
    /// Global playback speed multiplier applied to exported frame durations (e.g. `2.0` = twice as fast -> half duration).
    public var speedMultiplier: Double
    /// Loop count (`0` = infinite).
    public var loopCount: Int?
    /// Output animated format (`.gif` or `.png` for APNG).
    public var outputFormat: ImageFormat

    public init(
        frameOrder: [Int]? = nil,
        deleteIndices: [Int] = [],
        durationOverrides: [Int: Double] = [:],
        speedMultiplier: Double = 1.0,
        loopCount: Int? = nil,
        outputFormat: ImageFormat = .gif
    ) {
        self.frameOrder = frameOrder
        self.deleteIndices = deleteIndices
        self.durationOverrides = durationOverrides
        self.speedMultiplier = max(0.1, min(16.0, speedMultiplier))
        self.loopCount = loopCount
        self.outputFormat = (outputFormat == .gif || outputFormat == .png) ? outputFormat : .gif
    }
}

/// On-demand animated image decoder & compositor with bounded LRU/keyframe memory cache.
/// Properly handles partial sub-frames, alpha blending, GIF/APNG disposal methods, and variable delays.
public final class AnimatedImageSession: @unchecked Sendable {
    public let data: Data
    public let report: AnimationInspectReport

    private let source: CGImageSource
    private let colorSpace: CGColorSpace
    private let maxCacheBytes: Int
    private let keyframeStride: Int

    private let lock = NSLock()
    private var frameCache: [Int: [UInt8]] = [:]
    private var lruOrder: [Int] = []
    private var currentCacheBytes: Int = 0

    public init(data: Data, maxCacheMemoryMB: Int = 64) throws {
        guard !data.isEmpty,
              let src = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(src) > 0 else {
            throw FrameInspectorError.invalidImageSource
        }
        self.data = data
        self.source = src
        self.colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        self.maxCacheBytes = max(8, maxCacheMemoryMB) * 1024 * 1024
        self.report = try FrameInspectorEngine.parseReport(data: data, source: src)
        self.keyframeStride = max(8, min(30, report.frameCount / 8 + 1))
    }

    /// Render the exact full-canvas composited RGBA8 pixels visible at `frameIndex`.
    public func renderCompositedRGBA(at frameIndex: Int) throws -> [UInt8] {
        let count = report.frameCount
        guard frameIndex >= 0 && frameIndex < count else {
            throw FrameInspectorError.frameIndexOutOfBounds(frameIndex, count: count)
        }

        lock.lock()
        if let hit = frameCache[frameIndex] {
            touchLRU(frameIndex)
            lock.unlock()
            return hit
        }

        // Find nearest cached frame <= frameIndex to avoid replaying from frame 0
        var startIdx = 0
        var canvas = [UInt8](repeating: 0, count: report.canvasWidth * report.canvasHeight * 4)
        let priorCached = frameCache.keys.filter { $0 < frameIndex }.max()
        if let prior = priorCached,
           let priorBuf = frameCache[prior],
           report.frames[prior].disposalMethod != .restorePrevious {
            canvas = priorBuf
            // Apply prior frame's post-display disposal before advancing to `prior + 1`
            if report.frames[prior].disposalMethod == .restoreBackground {
                clearRect(&canvas, width: report.canvasWidth, rect: report.frames[prior].rect)
            }
            startIdx = prior + 1
        }
        lock.unlock()

        let canvasW = report.canvasWidth
        let canvasH = report.canvasHeight
        var previousCanvasSnapshot: [UInt8]? = nil

        for idx in startIdx...frameIndex {
            if Task.isCancelled { throw CompressionError.cancelled }
            let info = report.frames[idx]

            // Save snapshot before drawing if disposal == .restorePrevious
            if info.disposalMethod == .restorePrevious {
                previousCanvasSnapshot = canvas
            }

            let rawImg = try decodeRawFrameImage(at: idx)
            let rawPixels = try ImageLoader.extractStraightRGBA8(from: rawImg, colorSpace: colorSpace)

            // Check whether ImageIO returned an already-composited full canvas or a raw sub-frame
            let isSubFrameImage = (rawImg.width != canvasW || rawImg.height != canvasH)
                || (info.isPartialFrame && rawImg.width == info.rect.width && rawImg.height == info.rect.height)

            if isSubFrameImage {
                compositeSubFrame(
                    subPixels: rawPixels,
                    subWidth: rawImg.width,
                    subHeight: rawImg.height,
                    offsetX: info.rect.x,
                    offsetY: info.rect.y,
                    blendMode: info.blendMode,
                    onto: &canvas,
                    canvasWidth: canvasW,
                    canvasHeight: canvasH
                )
            } else {
                // Full-size frame from ImageIO (e.g. WebP/GIF full frame or already composited frame)
                if info.blendMode == .source || idx == 0 || !report.hasPartialFrames {
                    canvas = rawPixels
                } else {
                    compositeSubFrame(
                        subPixels: rawPixels,
                        subWidth: rawImg.width,
                        subHeight: rawImg.height,
                        offsetX: 0,
                        offsetY: 0,
                        blendMode: info.blendMode,
                        onto: &canvas,
                        canvasWidth: canvasW,
                        canvasHeight: canvasH
                    )
                }
            }

            // Capture the exact visible composited frame at `idx`
            if idx == frameIndex || idx % keyframeStride == 0 {
                storeInCache(frameIndex: idx, pixels: canvas)
            }

            if idx == frameIndex {
                return canvas
            }

            // Apply post-display disposal before rendering next frame
            switch info.disposalMethod {
            case .restoreBackground:
                clearRect(&canvas, width: canvasW, rect: info.rect)
            case .restorePrevious:
                if let snap = previousCanvasSnapshot {
                    canvas = snap
                }
            case .keep, .unspecified:
                break
            }
        }

        return canvas
    }

    /// Render the exact full-canvas composited `CGImage` visible at `frameIndex`.
    public func renderCompositedCGImage(at frameIndex: Int) throws -> CGImage {
        let pixels = try renderCompositedRGBA(at: frameIndex)
        guard let cg = ImageLoader.makeCGImage(
            rgbaPixels: pixels,
            width: report.canvasWidth,
            height: report.canvasHeight,
            colorSpace: colorSpace,
            hasAlpha: true
        ) else {
            throw FrameInspectorError.decodeFrameFailed(frameIndex)
        }
        return cg
    }

    /// Clear cached decoded frames to immediately reclaim memory.
    public func purgeCache() {
        lock.lock()
        frameCache.removeAll()
        lruOrder.removeAll()
        currentCacheBytes = 0
        lock.unlock()
    }

    // MARK: - Private Cache & Compositor

    private func decodeRawFrameImage(at index: Int) throws -> CGImage {
        let opts: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldCacheImmediately: false
        ]
        guard let img = CGImageSourceCreateImageAtIndex(source, index, opts as CFDictionary) else {
            throw FrameInspectorError.decodeFrameFailed(index)
        }
        return img
    }

    private func compositeSubFrame(
        subPixels: [UInt8],
        subWidth: Int,
        subHeight: Int,
        offsetX: Int,
        offsetY: Int,
        blendMode: FrameBlendMode,
        onto canvas: inout [UInt8],
        canvasWidth: Int,
        canvasHeight: Int
    ) {
        subPixels.withUnsafeBufferPointer { src in
            canvas.withUnsafeMutableBufferPointer { dst in
                for sy in 0..<subHeight {
                    let dy = offsetY + sy
                    guard dy >= 0 && dy < canvasHeight else { continue }
                    for sx in 0..<subWidth {
                        let dx = offsetX + sx
                        guard dx >= 0 && dx < canvasWidth else { continue }

                        let sIdx = (sy * subWidth + sx) * 4
                        let dIdx = (dy * canvasWidth + dx) * 4

                        let sr = Double(src[sIdx])
                        let sg = Double(src[sIdx + 1])
                        let sb = Double(src[sIdx + 2])
                        let sa = Double(src[sIdx + 3]) / 255.0

                        if blendMode == .source {
                            dst[dIdx]     = src[sIdx]
                            dst[dIdx + 1] = src[sIdx + 1]
                            dst[dIdx + 2] = src[sIdx + 2]
                            dst[dIdx + 3] = src[sIdx + 3]
                        } else {
                            // Standard Porter-Duff SourceOver on straight RGBA8
                            if sa <= 0.0 { continue }
                            if sa >= 1.0 {
                                dst[dIdx]     = src[sIdx]
                                dst[dIdx + 1] = src[sIdx + 1]
                                dst[dIdx + 2] = src[sIdx + 2]
                                dst[dIdx + 3] = 255
                                continue
                            }
                            let da = Double(dst[dIdx + 3]) / 255.0
                            let outA = sa + da * (1.0 - sa)
                            guard outA > 1e-6 else {
                                dst[dIdx] = 0; dst[dIdx + 1] = 0; dst[dIdx + 2] = 0; dst[dIdx + 3] = 0
                                continue
                            }
                            let dr = Double(dst[dIdx])
                            let dg = Double(dst[dIdx + 1])
                            let db = Double(dst[dIdx + 2])
                            let outR = (sr * sa + dr * da * (1.0 - sa)) / outA
                            let outG = (sg * sa + dg * da * (1.0 - sa)) / outA
                            let outB = (sb * sa + db * da * (1.0 - sa)) / outA
                            dst[dIdx]     = UInt8(max(0, min(255, Int(outR.rounded()))))
                            dst[dIdx + 1] = UInt8(max(0, min(255, Int(outG.rounded()))))
                            dst[dIdx + 2] = UInt8(max(0, min(255, Int(outB.rounded()))))
                            dst[dIdx + 3] = UInt8(max(0, min(255, Int((outA * 255.0).rounded()))))
                        }
                    }
                }
            }
        }
    }

    private func clearRect(_ canvas: inout [UInt8], width: Int, rect: PixelCropRect) {
        let maxX = min(width, rect.x + rect.width)
        let maxY = min(canvas.count / max(1, width * 4), rect.y + rect.height)
        guard rect.x < maxX && rect.y < maxY else { return }
        canvas.withUnsafeMutableBufferPointer { dst in
            for y in rect.y..<maxY {
                let start = (y * width + rect.x) * 4
                let count = (maxX - rect.x) * 4
                memset(dst.baseAddress!.advanced(by: start), 0, count)
            }
        }
    }

    private func storeInCache(frameIndex: Int, pixels: [UInt8]) {
        lock.lock()
        defer { lock.unlock() }
        let frameSize = pixels.count
        guard frameSize <= maxCacheBytes else { return }

        if frameCache[frameIndex] == nil {
            currentCacheBytes += frameSize
        }
        frameCache[frameIndex] = pixels
        touchLRU(frameIndex)

        while currentCacheBytes > maxCacheBytes && lruOrder.count > 1 {
            let victim = lruOrder.removeFirst()
            if victim == frameIndex { continue }
            if let removed = frameCache.removeValue(forKey: victim) {
                currentCacheBytes -= removed.count
            }
        }
    }

    private func touchLRU(_ idx: Int) {
        if let pos = lruOrder.firstIndex(of: idx) {
            lruOrder.remove(at: pos)
        }
        lruOrder.append(idx)
    }
}

/// Stateless entry points for animated image inspection, full-res frame extraction,
/// AI-Agent Contact Sheet generation, and animated re-encoding (delete/reorder/retime).
public struct FrameInspectorEngine: Sendable {
    public init() {}

    /// Inspect animated GIF, APNG, Animated WebP, or multi-frame ImageIO file.
    public func inspect(data: Data) throws -> AnimationInspectReport {
        guard !data.isEmpty,
              let src = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(src) > 0 else {
            throw FrameInspectorError.invalidImageSource
        }
        return try Self.parseReport(data: data, source: src)
    }

    /// Open a stateful cached decoding session for interactive GUI scrubbing or multi-frame extraction.
    public func openSession(data: Data, maxCacheMemoryMB: Int = 64) throws -> AnimatedImageSession {
        try AnimatedImageSession(data: data, maxCacheMemoryMB: maxCacheMemoryMB)
    }

    /// Extract a single full-resolution composited frame (never screen-captured).
    public func extractFrame(
        data: Data,
        index: Int,
        format: ImageFormat = .png,
        quality: Double = 0.94
    ) throws -> ExtractedFrameResult {
        let session = try openSession(data: data)
        return try extractFrame(from: session, index: index, format: format, quality: quality)
    }

    public func extractFrame(
        from session: AnimatedImageSession,
        index: Int,
        format: ImageFormat = .png,
        quality: Double = 0.94
    ) throws -> ExtractedFrameResult {
        let count = session.report.frameCount
        guard index >= 0 && index < count else {
            throw FrameInspectorError.frameIndexOutOfBounds(index, count: count)
        }
        let info = session.report.frames[index]
        let rgba = try session.renderCompositedRGBA(at: index)
        let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let analysis = ImageLoader.analyzeRGBA(rgba)
        guard let cg = ImageLoader.makeCGImage(
            rgbaPixels: rgba,
            width: session.report.canvasWidth,
            height: session.report.canvasHeight,
            colorSpace: srgb,
            hasAlpha: analysis.hasEffectiveAlpha
        ) else {
            throw FrameInspectorError.decodeFrameFailed(index)
        }

        let targetFmt = format.canEncodeNatively ? format : .png
        let encoded: Data
        if targetFmt == .png {
            guard let png = PNGEncoder.encodeLossless(
                rgbaPixels: rgba,
                width: session.report.canvasWidth,
                height: session.report.canvasHeight,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                isGrayscale: analysis.isGrayscale,
                exactPalette: analysis.exactPalette,
                iccProfileData: nil,
                isSRGB: true
            ) else {
                throw CompressionError.encodingFailed
            }
            encoded = png
        } else {
            guard let d = ImageIOEncoder.encode(
                cgImage: cg,
                format: targetFmt,
                quality: quality,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                backgroundColor: .white
            ) else {
                throw CompressionError.encodingFailed
            }
            encoded = d
        }

        return ExtractedFrameResult(
            index: index,
            timestampSeconds: info.timestampSeconds,
            durationSeconds: info.durationSeconds,
            width: session.report.canvasWidth,
            height: session.report.canvasHeight,
            cgImage: cg,
            outputData: encoded,
            outputFormat: targetFmt
        )
    }

    /// Resolve indices matching a `FrameSelectionMode`.
    public func resolveIndices(for report: AnimationInspectReport, selection: FrameSelectionMode) throws -> [Int] {
        let count = report.frameCount
        switch selection {
        case .all:
            return Array(0..<count)

        case .indices(let list):
            var unique: [Int] = []
            var seen = Set<Int>()
            for idx in list {
                guard idx >= 0 && idx < count else {
                    throw FrameInspectorError.frameIndexOutOfBounds(idx, count: count)
                }
                if seen.insert(idx).inserted { unique.append(idx) }
            }
            return unique

        case .timeRange(let startSec, let endSec):
            let s = max(0, startSec)
            let e = max(s, endSec)
            return report.frames.compactMap { frame in
                let fEnd = frame.timestampSeconds + frame.durationSeconds
                return (fEnd >= s && frame.timestampSeconds <= e) ? frame.index : nil
            }

        case .interval(let everySeconds):
            let step = max(0.02, everySeconds)
            var out: [Int] = []
            var nextT = 0.0
            for frame in report.frames {
                if frame.timestampSeconds + 1e-6 >= nextT {
                    out.append(frame.index)
                    while nextT <= frame.timestampSeconds + 1e-6 {
                        nextT += step
                    }
                }
            }
            if out.isEmpty && count > 0 { out.append(0) }
            return out
        }
    }

    /// Generate an AI-Agent-optimized Contact Sheet with crisp frame indices & timestamps.
    public func generateContactSheet(
        data: Data,
        options: ContactSheetOptions = ContactSheetOptions(),
        explicitIndices: [Int]? = nil
    ) throws -> ContactSheetResult {
        let session = try openSession(data: data)
        let total = session.report.frameCount
        guard total > 0 else { throw FrameInspectorError.emptyFrameSelection }

        let indices: [Int]
        if let explicit = explicitIndices, !explicit.isEmpty {
            indices = try resolveIndices(for: session.report, selection: .indices(explicit))
        } else if total <= options.maxFrames {
            indices = Array(0..<total)
        } else {
            // Evenly sample including first and last frame
            let n = options.maxFrames
            var picked: [Int] = []
            for k in 0..<n {
                let idx = (n == 1) ? 0 : Int((Double(k) * Double(total - 1) / Double(n - 1)).rounded())
                if picked.last != idx { picked.append(idx) }
            }
            indices = picked
        }

        let cols = min(options.columns, max(1, indices.count))
        let rows = Int(ceil(Double(indices.count) / Double(cols)))
        let pad = options.cellPadding
        let headerH = 44
        let labelH = (options.showFrameNumbers || options.showTimestamps) ? 24 : 0

        let availW = options.maxSheetWidth - pad * (cols + 1)
        let cellW = max(64, availW / cols)
        let aspect = Double(session.report.canvasHeight) / Double(max(1, session.report.canvasWidth))
        let thumbH = max(48, min(cellW * 2, Int((Double(cellW) * aspect).rounded())))
        let cellH = thumbH + labelH

        let sheetW = pad * (cols + 1) + cellW * cols
        let sheetH = headerH + pad * (rows + 1) + cellH * rows

        let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        guard let ctx = CGContext(
            data: nil,
            width: sheetW,
            height: sheetH,
            bitsPerComponent: 8,
            bytesPerRow: sheetW * 4,
            space: srgb,
            bitmapInfo: bitmapInfo.rawValue
        ) else {
            throw FrameInspectorError.contactSheetFailed
        }

        // Editorial Blue & White contact sheet background
        ctx.setFillColor(red: 0.957, green: 0.969, blue: 0.984, alpha: 1) // #F4F7FB
        ctx.fill(CGRect(x: 0, y: 0, width: sheetW, height: sheetH))

        // Top editorial header bar
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: sheetH - headerH, width: sheetW, height: headerH))
        ctx.setFillColor(red: 0.118, green: 0.337, blue: 0.773, alpha: 1)
        ctx.fill(CGRect(x: 0, y: sheetH - 3, width: sheetW, height: 3))
        ctx.setFillColor(red: 0.067, green: 0.133, blue: 0.243, alpha: 0.09)
        ctx.fill(CGRect(x: 0, y: sheetH - headerH, width: sheetW, height: 1))

        let titleStr = String(
            format: "COBALTYPE CONTACT SHEET  ·  %@  ·  %d×%d  ·  %d/%d FRAMES  ·  %.2fs",
            session.report.format.uppercased(),
            session.report.canvasWidth,
            session.report.canvasHeight,
            indices.count,
            total,
            session.report.totalDurationSeconds
        )
        drawMonoText(titleStr, in: ctx, x: Double(pad), baselineY: Double(sheetH - headerH) + 16, size: 12, color: CGColor(srgbRed: 0.067, green: 0.133, blue: 0.243, alpha: 1))

        for (slot, frameIdx) in indices.enumerated() {
            if Task.isCancelled { throw CompressionError.cancelled }
            let col = slot % cols
            let row = slot / cols
            let x = pad + col * (cellW + pad)
            // Top-down row placement into CoreGraphics bottom-left coordinate space
            let topY = sheetH - headerH - pad - row * (cellH + pad)
            let cellBottomY = topY - cellH

            // White tile frame
            let tileRect = CGRect(x: x, y: cellBottomY, width: cellW, height: cellH)
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            ctx.fill(tileRect)

            // Draw composited frame thumbnail
            let frameCG = try session.renderCompositedCGImage(at: frameIdx)
            let imgRect = CGRect(x: x, y: cellBottomY + labelH, width: cellW, height: thumbH)
            // Subtle neutral fill behind transparent animations
            ctx.setFillColor(red: 0.93, green: 0.95, blue: 0.97, alpha: 1)
            ctx.fill(imgRect)
            ctx.interpolationQuality = .high
            ctx.draw(frameCG, in: imgRect)

            // Draw crisp frame number + timestamp strip
            if labelH > 0 {
                let fInfo = session.report.frames[frameIdx]
                var labelParts: [String] = []
                if options.showFrameNumbers { labelParts.append(String(format: "#%02d", frameIdx)) }
                if options.showTimestamps { labelParts.append(String(format: "%.2fs", fInfo.timestampSeconds)) }
                let label = labelParts.joined(separator: "  ·  ")
                drawMonoText(
                    label,
                    in: ctx,
                    x: Double(x + 8),
                    baselineY: Double(cellBottomY + 7),
                    size: 11,
                    color: CGColor(srgbRed: 0.090, green: 0.282, blue: 0.678, alpha: 1)
                )
            }

            // 1px hairline border around cell
            ctx.setStrokeColor(red: 0.067, green: 0.133, blue: 0.243, alpha: 0.12)
            ctx.setLineWidth(1)
            ctx.stroke(tileRect)
        }

        guard let outCG = ctx.makeImage() else {
            throw FrameInspectorError.contactSheetFailed
        }

        let outData: Data
        if options.outputFormat == .png {
            let rgba = try ImageLoader.extractStraightRGBA8(from: outCG, colorSpace: srgb)
            guard let png = PNGEncoder.encodeLossless(
                rgbaPixels: rgba, width: sheetW, height: sheetH,
                hasEffectiveAlpha: false, isGrayscale: false, exactPalette: nil,
                iccProfileData: nil, isSRGB: true
            ) else {
                throw FrameInspectorError.contactSheetFailed
            }
            outData = png
        } else {
            guard let d = ImageIOEncoder.encode(cgImage: outCG, format: options.outputFormat, quality: options.quality, hasEffectiveAlpha: false) else {
                throw FrameInspectorError.contactSheetFailed
            }
            outData = d
        }

        return ContactSheetResult(
            outputData: outData,
            outputFormat: options.outputFormat,
            width: sheetW,
            height: sheetH,
            columns: cols,
            rows: rows,
            includedFrameIndices: indices,
            totalSourceFrames: total
        )
    }

    // MARK: - Phase 4: Animated Image Editing (Delete / Reorder / Retime / Re-encode)

    public func editAnimation(
        data: Data,
        options: AnimationEditOptions
    ) throws -> (data: Data, format: ImageFormat, frameCount: Int, totalDurationSeconds: Double) {
        let session = try openSession(data: data)
        let count = session.report.frameCount

        let targetSequence: [Int]
        if let explicitOrder = options.frameOrder {
            for idx in explicitOrder {
                guard idx >= 0 && idx < count else {
                    throw FrameInspectorError.frameIndexOutOfBounds(idx, count: count)
                }
            }
            targetSequence = explicitOrder
        } else {
            let removeSet = Set(options.deleteIndices)
            targetSequence = (0..<count).filter { !removeSet.contains($0) }
        }

        guard !targetSequence.isEmpty else {
            throw FrameInspectorError.emptyFrameSelection
        }

        let targetFmt = (options.outputFormat == .png) ? ImageFormat.png : .gif
        let loopCount = options.loopCount ?? session.report.loopCount
        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            outData,
            targetFmt.uti as CFString,
            targetSequence.count,
            nil
        ) else {
            throw FrameInspectorError.encodeAnimationFailed(L("无法创建 {0} 动态编码器。", targetFmt.displayName))
        }

        if targetFmt == .gif {
            let fileProps: [CFString: Any] = [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: loopCount]
            ]
            CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
        } else {
            let fileProps: [CFString: Any] = [
                kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: loopCount]
            ]
            CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
        }

        var totalDuration = 0.0
        for srcIdx in targetSequence {
            if Task.isCancelled { throw CompressionError.cancelled }
            let cg = try session.renderCompositedCGImage(at: srcIdx)
            let baseDur = options.durationOverrides[srcIdx] ?? session.report.frames[srcIdx].durationSeconds
            let finalDur = max(0.02, baseDur / options.speedMultiplier)
            totalDuration += finalDur

            let frameProps: [CFString: Any]
            if targetFmt == .gif {
                frameProps = [
                    kCGImagePropertyGIFDictionary: [
                        kCGImagePropertyGIFUnclampedDelayTime: finalDur,
                        kCGImagePropertyGIFDelayTime: finalDur
                    ]
                ]
            } else {
                frameProps = [
                    kCGImagePropertyPNGDictionary: [
                        kCGImagePropertyAPNGUnclampedDelayTime: finalDur,
                        kCGImagePropertyAPNGDelayTime: finalDur
                    ]
                ]
            }
            CGImageDestinationAddImage(dest, cg, frameProps as CFDictionary)
        }

        guard CGImageDestinationFinalize(dest), outData.length > 0 else {
            throw FrameInspectorError.encodeAnimationFailed(L("写入动态图像数据失败。"))
        }

        return (outData as Data, targetFmt, targetSequence.count, (totalDuration * 1000).rounded() / 1000)
    }

    // MARK: - Container Metadata & Binary Disposal/Sub-Frame Parsers (GIF / APNG / WebP)

    internal static func parseReport(data: Data, source: CGImageSource) throws -> AnimationInspectReport {
        let count = CGImageSourceGetCount(source)
        let format = ImageFormat.from(uti: CGImageSourceGetType(source) as String?)
        let containerProps = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
        let firstProps = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]

        // Format-specific binary structural parse for exact disposal, offsets, canvas size & loop count
        let gifBinary = (format == .gif) ? parseGIFStructure(data: data) : nil
        let apngBinary = (format == .png) ? parseAPNGStructure(data: data) : nil

        var canvasW = gifBinary?.canvasWidth ?? apngBinary?.canvasWidth ?? (firstProps?[kCGImagePropertyPixelWidth] as? Int) ?? 0
        var canvasH = gifBinary?.canvasHeight ?? apngBinary?.canvasHeight ?? (firstProps?[kCGImagePropertyPixelHeight] as? Int) ?? 0
        if canvasW == 0 || canvasH == 0, let img0 = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            canvasW = img0.width
            canvasH = img0.height
        }

        let loopCount: Int = {
            if let apng = apngBinary { return apng.loopCount }
            if let gifDict = containerProps?[kCGImagePropertyGIFDictionary] as? [CFString: Any],
               let l = gifDict[kCGImagePropertyGIFLoopCount] as? Int {
                return l
            }
            if let pngDict = containerProps?[kCGImagePropertyPNGDictionary] as? [CFString: Any],
               let l = pngDict[kCGImagePropertyAPNGLoopCount] as? Int {
                return l
            }
            if let webpDict = containerProps?[kCGImagePropertyWebPDictionary] as? [CFString: Any],
               let l = webpDict[kCGImagePropertyWebPLoopCount] as? Int {
                return l
            }
            return 0
        }()

        var frames: [AnimationFrameInfo] = []
        frames.reserveCapacity(count)
        var cursorTime = 0.0
        var hasPartial = false
        var distinctDurations = Set<Int>()

        for i in 0..<count {
            let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
            let duration: Double
            let rect: PixelCropRect
            let disposal: FrameDisposalMethod
            let blend: FrameBlendMode

            if let gif = gifBinary, i < gif.frames.count {
                let gf = gif.frames[i]
                duration = gf.delaySeconds
                rect = gf.rect
                disposal = gf.disposal
                blend = .over
            } else if let apng = apngBinary, i < apng.frames.count {
                let af = apng.frames[i]
                duration = af.delaySeconds
                rect = af.rect
                disposal = af.disposal
                blend = af.blend
            } else {
                duration = extractImageIODelay(from: props)
                let fw = (props?[kCGImagePropertyPixelWidth] as? Int) ?? canvasW
                let fh = (props?[kCGImagePropertyPixelHeight] as? Int) ?? canvasH
                rect = PixelCropRect(x: 0, y: 0, width: max(1, fw), height: max(1, fh))
                disposal = .keep
                blend = .over
            }

            let isPartial = rect.x != 0 || rect.y != 0 || rect.width != canvasW || rect.height != canvasH
            if isPartial { hasPartial = true }
            distinctDurations.insert(Int((duration * 1000.0).rounded()))

            frames.append(AnimationFrameInfo(
                index: i,
                timestampSeconds: (cursorTime * 10_000.0).rounded() / 10_000.0,
                durationSeconds: (duration * 10_000.0).rounded() / 10_000.0,
                rect: rect,
                isPartialFrame: isPartial,
                disposalMethod: disposal,
                blendMode: blend
            ))
            cursorTime += duration
        }

        let totalDur = (cursorTime * 10_000.0).rounded() / 10_000.0
        let avgFPS = totalDur > 1e-6 ? ((Double(count) / totalDur) * 100.0).rounded() / 100.0 : 0.0
        let metaAudit = MetadataProcessor.inspect(rawData: data, properties: firstProps)

        return AnimationInspectReport(
            format: (format == .png && count > 1) ? "apng" : format.rawValue,
            isAnimated: count > 1,
            byteCount: data.count,
            formattedSize: ByteSizeParser.format(data.count),
            canvasWidth: canvasW,
            canvasHeight: canvasH,
            frameCount: count,
            totalDurationSeconds: totalDur,
            averageFPS: avgFPS,
            loopCount: loopCount,
            hasVariableFrameRate: distinctDurations.count > 1,
            hasPartialFrames: hasPartial,
            frames: frames,
            metadataAudit: metaAudit
        )
    }

    private static func extractImageIODelay(from props: [CFString: Any]?) -> Double {
        guard let props else { return 0.1 }
        let dicts: [(CFString, CFString, CFString)] = [
            (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
            (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime),
            (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime),
            (kCGImagePropertyHEICSDictionary, kCGImagePropertyHEICSUnclampedDelayTime, kCGImagePropertyHEICSDelayTime)
        ]
        for (dictKey, unclampedKey, clampedKey) in dicts {
            if let d = props[dictKey] as? [CFString: Any] {
                if let u = d[unclampedKey] as? Double, u > 0 { return u }
                if let c = d[clampedKey] as? Double, c > 0 { return c }
            }
        }
        return 0.1
    }

    // MARK: - Binary GIF87a/89a Parser

    private struct ParsedGIF {
        struct Frame {
            let rect: PixelCropRect
            let delaySeconds: Double
            let disposal: FrameDisposalMethod
        }
        let canvasWidth: Int
        let canvasHeight: Int
        let frames: [Frame]
    }

    private static func parseGIFStructure(data: Data) -> ParsedGIF? {
        let bytes = [UInt8](data)
        let n = bytes.count
        guard n >= 13,
              bytes[0] == 0x47, bytes[1] == 0x49, bytes[2] == 0x46 else { // "GIF"
            return nil
        }
        let canvasW = Int(bytes[6]) | (Int(bytes[7]) << 8)
        let canvasH = Int(bytes[8]) | (Int(bytes[9]) << 8)
        let packed = bytes[10]
        var pos = 13

        // Skip Global Color Table if present
        if (packed & 0x80) != 0 {
            let gctSize = 3 * (1 << (Int(packed & 0x07) + 1))
            pos += gctSize
        }

        var pendingDelay = 0.1
        var pendingDisposal: FrameDisposalMethod = .unspecified
        var frames: [ParsedGIF.Frame] = []

        func skipSubBlocks(_ p: inout Int) {
            while p < n {
                let len = Int(bytes[p])
                p += 1
                if len == 0 { break }
                p += len
            }
        }

        while pos < n {
            let introducer = bytes[pos]
            pos += 1
            if introducer == 0x3B { break } // Trailer
            if introducer == 0x21 { // Extension
                guard pos < n else { break }
                let label = bytes[pos]
                pos += 1
                if label == 0xF9 && pos + 5 <= n && bytes[pos] == 4 { // Graphic Control Extension
                    let gcePacked = bytes[pos + 1]
                    let disposalRaw = (gcePacked >> 2) & 0x07
                    switch disposalRaw {
                    case 1: pendingDisposal = .keep
                    case 2: pendingDisposal = .restoreBackground
                    case 3: pendingDisposal = .restorePrevious
                    default: pendingDisposal = .unspecified
                    }
                    let delayCs = Int(bytes[pos + 2]) | (Int(bytes[pos + 3]) << 8)
                    pendingDelay = delayCs <= 1 ? 0.1 : Double(delayCs) / 100.0
                    pos += 6 // blockSize(1) + 4 bytes + terminator(1)
                } else {
                    skipSubBlocks(&pos)
                }
            } else if introducer == 0x2C { // Image Descriptor
                guard pos + 9 <= n else { break }
                let left = Int(bytes[pos]) | (Int(bytes[pos + 1]) << 8)
                let top = Int(bytes[pos + 2]) | (Int(bytes[pos + 3]) << 8)
                let w = Int(bytes[pos + 4]) | (Int(bytes[pos + 5]) << 8)
                let h = Int(bytes[pos + 6]) | (Int(bytes[pos + 7]) << 8)
                let imgPacked = bytes[pos + 8]
                pos += 9
                if (imgPacked & 0x80) != 0 {
                    let lctSize = 3 * (1 << (Int(imgPacked & 0x07) + 1))
                    pos += lctSize
                }
                guard pos < n else { break }
                pos += 1 // LZW min code size
                skipSubBlocks(&pos)

                frames.append(ParsedGIF.Frame(
                    rect: PixelCropRect(x: left, y: top, width: max(1, w), height: max(1, h)),
                    delaySeconds: pendingDelay,
                    disposal: pendingDisposal
                ))
                pendingDelay = 0.1
                pendingDisposal = .unspecified
            } else {
                break
            }
        }

        return frames.isEmpty ? nil : ParsedGIF(canvasWidth: canvasW, canvasHeight: canvasH, frames: frames)
    }

    // MARK: - Binary APNG `acTL` / `fcTL` Parser

    private struct ParsedAPNG {
        struct Frame {
            let rect: PixelCropRect
            let delaySeconds: Double
            let disposal: FrameDisposalMethod
            let blend: FrameBlendMode
        }
        let canvasWidth: Int
        let canvasHeight: Int
        let loopCount: Int
        let frames: [Frame]
    }

    private static func parseAPNGStructure(data: Data) -> ParsedAPNG? {
        let bytes = [UInt8](data)
        let n = bytes.count
        let sig: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]
        guard n > 32, Array(bytes[0..<8]) == sig else { return nil }

        @inline(__always)
        func u32(_ p: Int) -> UInt32 {
            (UInt32(bytes[p]) << 24) | (UInt32(bytes[p + 1]) << 16) | (UInt32(bytes[p + 2]) << 8) | UInt32(bytes[p + 3])
        }
        @inline(__always)
        func u16(_ p: Int) -> UInt16 {
            (UInt16(bytes[p]) << 8) | UInt16(bytes[p + 1])
        }

        var canvasW = 0
        var canvasH = 0
        var loopCount = 0
        var isAPNG = false
        var frames: [ParsedAPNG.Frame] = []
        var pos = 8

        while pos + 12 <= n {
            let len = Int(u32(pos))
            let total = 12 + len
            guard len >= 0, pos + total <= n else { break }
            let type = String(bytes: bytes[(pos + 4)..<(pos + 8)], encoding: .ascii) ?? ""
            let p = pos + 8

            switch type {
            case "IHDR":
                if len >= 8 {
                    canvasW = Int(u32(p))
                    canvasH = Int(u32(p + 4))
                }
            case "acTL":
                if len >= 8 {
                    isAPNG = true
                    loopCount = Int(u32(p + 4))
                }
            case "fcTL":
                if len >= 26 {
                    let w = Int(u32(p + 4))
                    let h = Int(u32(p + 8))
                    let xOff = Int(u32(p + 12))
                    let yOff = Int(u32(p + 16))
                    let delayNum = Double(u16(p + 20))
                    let delayDenRaw = u16(p + 22)
                    let delayDen = delayDenRaw == 0 ? 100.0 : Double(delayDenRaw)
                    let delaySec = max(0.01, delayNum / delayDen)
                    let disposeOp = bytes[p + 24]
                    let blendOp = bytes[p + 25]

                    let disposal: FrameDisposalMethod
                    switch disposeOp {
                    case 1: disposal = .restoreBackground
                    case 2: disposal = .restorePrevious
                    default: disposal = .keep
                    }
                    let blend: FrameBlendMode = (blendOp == 0) ? .source : .over

                    frames.append(ParsedAPNG.Frame(
                        rect: PixelCropRect(x: xOff, y: yOff, width: max(1, w), height: max(1, h)),
                        delaySeconds: delaySec,
                        disposal: disposal,
                        blend: blend
                    ))
                }
            case "IEND":
                return (isAPNG && !frames.isEmpty) ? ParsedAPNG(canvasWidth: canvasW, canvasHeight: canvasH, loopCount: loopCount, frames: frames) : nil
            default:
                break
            }
            pos += total
        }
        return (isAPNG && !frames.isEmpty) ? ParsedAPNG(canvasWidth: canvasW, canvasHeight: canvasH, loopCount: loopCount, frames: frames) : nil
    }

    private func drawMonoText(_ text: String, in ctx: CGContext, x: Double, baselineY: Double, size: Double, color: CGColor) {
        let font = CTFontCreateWithName("Menlo-Bold" as CFString, CGFloat(size), nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        ctx.textPosition = CGPoint(x: x, y: baselineY)
        CTLineDraw(line, ctx)
    }
}
