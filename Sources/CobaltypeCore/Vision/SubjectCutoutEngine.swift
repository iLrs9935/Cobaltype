import Accelerate
import CoreGraphics
import CoreImage
import Foundation
import Vision

public enum SubjectCutoutError: Error, LocalizedError, Sendable {
    case apiUnavailable
    case noSubjectDetected
    case invalidInstanceIndices([Int])
    case maskGenerationFailed(String)
    case backgroundImageDecodeFailed

    public var errorDescription: String? {
        switch self {
        case .apiUnavailable:
            return L("当前 macOS 版本不支持 Vision 前景实例分割（需要 macOS 14.0+）。")
        case .noSubjectDetected:
            return L("未在图片中检测到可分离的前景主体，请尝试对比度更清晰的主体图像。")
        case .invalidInstanceIndices(let bad):
            return L("指定的实例编号不存在：{0}。", bad.map(String.init).joined(separator: ", "))
        case .maskGenerationFailed(let reason):
            return L("生成主体蒙版失败：{0}", reason)
        case .backgroundImageDecodeFailed:
            return L("无法解码自定义背景图片。")
        }
    }
}

/// Metadata for a single foreground instance detected by Vision.
public struct DetectedSubjectInstance: Equatable, Hashable, Sendable, Codable, Identifiable {
    public let index: Int
    public let boundingBox: PixelCropRect
    public let areaRatio: Double

    public var id: Int { index }

    enum CodingKeys: String, CodingKey {
        case index
        case boundingBox = "bounding_box"
        case areaRatio = "area_ratio"
    }
}

/// Summary returned by `SubjectCutoutEngine.detectSubjects`.
public struct SubjectDetectionReport: Equatable, Sendable, Codable {
    public let supported: Bool
    public let width: Int
    public let height: Int
    public let instanceCount: Int
    public let instances: [DetectedSubjectInstance]
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case supported, width, height
        case instanceCount = "instance_count"
        case instances
        case elapsedMs = "elapsed_ms"
    }
}

/// Manual brush stroke for interactive or scripted mask refinement (top-left normalized `[0, 1]` coordinates).
public struct CutoutBrushStroke: Equatable, Hashable, Sendable, Codable {
    public enum Mode: String, Sendable, Codable {
        case add
        case erase
    }
    public var mode: Mode
    /// Normalized center X in `[0, 1]`
    public var x: Double
    /// Normalized center Y in `[0, 1]` (top-left origin)
    public var y: Double
    /// Normalized radius relative to `min(width, height)`
    public var radius: Double
    /// Softness in `[0, 1]` (0 = hard edge, 1 = soft radial falloff)
    public var softness: Double

    public init(mode: Mode, x: Double, y: Double, radius: Double, softness: Double = 0.25) {
        self.mode = mode
        self.x = x
        self.y = y
        self.radius = max(0.002, min(0.5, radius))
        self.softness = max(0.0, min(1.0, softness))
    }
}

/// Background fill strategy for cutout output.
public enum CutoutBackground: Equatable, Hashable, Sendable, Codable {
    case transparent
    case solidColor(RGB8Color)
    case linearGradient(start: RGB8Color, end: RGB8Color, angleDegrees: Double)
    case customImagePath(String)
}

/// Configuration for `SubjectCutoutEngine.cutout`.
public struct SubjectCutoutOptions: Equatable, Sendable, Codable {
    /// Selected foreground instance indices (`nil` or empty = all detected foreground subjects).
    public var instanceIndices: [Int]?
    /// Background fill (transparent, solid color, gradient, or custom image).
    public var background: CutoutBackground
    /// Edge morphology shift in pixels (`< 0` erodes to remove fringe halos, `> 0` expands mask).
    public var edgeShift: Double
    /// Edge feather Gaussian blur radius in pixels (`0...20`).
    public var edgeFeather: Double
    /// Optional manual mask refinement strokes (add/erase).
    public var brushStrokes: [CutoutBrushStroke]
    /// Auto-crop tight bounding box around non-transparent subject pixels (default false = keep original dimensions).
    public var trimTransparentBounds: Bool
    /// Extra pixel margin around subject when `trimTransparentBounds == true`.
    public var trimPadding: Int
    /// Output grayscale alpha mask image instead of composited subject.
    public var exportMaskOnly: Bool
    /// Output format (`nil` defaults to `.png` for transparent outputs, or `.png`/`.jpeg` for opaque backgrounds).
    public var outputFormat: ImageFormat?
    public var quality: Double
    public var metadataPolicy: MetadataPolicy

    public init(
        instanceIndices: [Int]? = nil,
        background: CutoutBackground = .transparent,
        edgeShift: Double = 0.0,
        edgeFeather: Double = 0.0,
        brushStrokes: [CutoutBrushStroke] = [],
        trimTransparentBounds: Bool = false,
        trimPadding: Int = 12,
        exportMaskOnly: Bool = false,
        outputFormat: ImageFormat? = nil,
        quality: Double = 0.94,
        metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance
    ) {
        self.instanceIndices = instanceIndices
        self.background = background
        self.edgeShift = max(-12.0, min(12.0, edgeShift))
        self.edgeFeather = max(0.0, min(24.0, edgeFeather))
        self.brushStrokes = brushStrokes
        self.trimTransparentBounds = trimTransparentBounds
        self.trimPadding = max(0, min(256, trimPadding))
        self.exportMaskOnly = exportMaskOnly
        self.outputFormat = outputFormat
        self.quality = max(0.1, min(1.0, quality))
        self.metadataPolicy = metadataPolicy
    }
}

/// Complete cutout output including composited bytes, straight RGBA pixels, and grayscale alpha mask.
public struct SubjectCutoutResult: Sendable {
    public let outputData: Data
    public let outputFormat: ImageFormat
    public let rgbaPixels: [UInt8]
    public let maskAlpha: [UInt8]
    public let width: Int
    public let height: Int
    public let detectedInstanceCount: Int
    public let selectedInstances: [Int]
    public let trimmedRect: PixelCropRect?
    public let provenanceAdvisory: ProvenanceImpactAdvisory
    public let elapsedSeconds: Double
}

/// Apple native Vision foreground subject segmentation & cutout engine (macOS 14+, zero external models).
public struct SubjectCutoutEngine: Sendable {
    public init() {}

    /// Runtime capability check for `VNGenerateForegroundInstanceMaskRequest`.
    public static var isSupportedOnCurrentHost: Bool {
        if #available(macOS 14.0, *) {
            return true
        }
        return false
    }

    // MARK: - 1. Multi-Instance Subject Detection

    public func detectSubjects(loaded: LoadedImage) throws -> SubjectDetectionReport {
        let start = CFAbsoluteTimeGetCurrent()
        guard #available(macOS 14.0, *) else {
            throw SubjectCutoutError.apiUnavailable
        }

        let width = loaded.info.width
        let height = loaded.info.height
        let request = VNGenerateForegroundInstanceMaskRequest()
        var detected: [DetectedSubjectInstance] = []
        let totalPixels = Double(max(1, width * height))

        try VisionExecutionQueue.withLockedHandler(cgImage: loaded.cgImage) { handler in
            try handler.perform([request])
            guard let obs = request.results?.first else { return }
            let allIndices = Array(obs.allInstances).sorted()
            for idx in allIndices {
                if Task.isCancelled { throw CompressionError.cancelled }
                guard let maskBuf = try? obs.generateScaledMaskForImage(forInstances: IndexSet(integer: idx), from: handler) else {
                    continue
                }
                let maskBytes = extractMaskAlphaBytes(from: maskBuf, targetWidth: width, targetHeight: height)
                let (bbox, nonZeroCount) = computeMaskBoundingBox(maskBytes, width: width, height: height, threshold: 24)
                if let bbox, nonZeroCount > 0 {
                    detected.append(DetectedSubjectInstance(
                        index: idx,
                        boundingBox: bbox,
                        areaRatio: ((Double(nonZeroCount) / totalPixels) * 10_000.0).rounded() / 10_000.0
                    ))
                }
            }
        }

        return SubjectDetectionReport(
            supported: true,
            width: width,
            height: height,
            instanceCount: detected.count,
            instances: detected,
            elapsedMs: Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
        )
    }

    // MARK: - 2. Full Cutout + Edge Refine + Background Compositing + Optional Trim

    public func cutout(
        loaded: LoadedImage,
        options: SubjectCutoutOptions = SubjectCutoutOptions(),
        customBackgroundData: Data? = nil
    ) throws -> SubjectCutoutResult {
        let start = CFAbsoluteTimeGetCurrent()
        guard #available(macOS 14.0, *) else {
            throw SubjectCutoutError.apiUnavailable
        }

        let width = loaded.info.width
        let height = loaded.info.height

        let request = VNGenerateForegroundInstanceMaskRequest()
        let (available, chosenSet, rawMaskBuffer): (IndexSet, IndexSet, CVPixelBuffer) = try VisionExecutionQueue.withLockedHandler(cgImage: loaded.cgImage) { handler in
            try handler.perform([request])
            guard let obs = request.results?.first, !obs.allInstances.isEmpty else {
                throw SubjectCutoutError.noSubjectDetected
            }
            let avail = obs.allInstances
            let chosen: IndexSet
            if let requested = options.instanceIndices, !requested.isEmpty {
                let invalid = requested.filter { !avail.contains($0) }
                if !invalid.isEmpty {
                    throw SubjectCutoutError.invalidInstanceIndices(invalid)
                }
                chosen = IndexSet(requested)
            } else {
                chosen = avail
            }
            let buf: CVPixelBuffer
            do {
                buf = try obs.generateScaledMaskForImage(forInstances: chosen, from: handler)
            } catch {
                throw SubjectCutoutError.maskGenerationFailed(error.localizedDescription)
            }
            return (avail, chosen, buf)
        }

        // Apply optional Core Image edge shift (erode/dilate) and feathering on the continuous float mask
        var maskCI = CIImage(cvPixelBuffer: rawMaskBuffer)
        let targetExtent = CGRect(x: 0, y: 0, width: width, height: height)
        if abs(maskCI.extent.width - Double(width)) > 0.5 || abs(maskCI.extent.height - Double(height)) > 0.5 {
            let sx = Double(width) / max(1.0, maskCI.extent.width)
            let sy = Double(height) / max(1.0, maskCI.extent.height)
            maskCI = maskCI.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        }

        if abs(options.edgeShift) >= 0.25 {
            let filterName = options.edgeShift < 0 ? "CIMorphologyMinimum" : "CIMorphologyMaximum"
            if let morph = CIFilter(name: filterName) {
                morph.setValue(maskCI.clampedToExtent(), forKey: kCIInputImageKey)
                morph.setValue(abs(options.edgeShift), forKey: kCIInputRadiusKey)
                if let out = morph.outputImage?.cropped(to: targetExtent) {
                    maskCI = out
                }
            }
        }
        if options.edgeFeather >= 0.25 {
            if let blur = CIFilter(name: "CIGaussianBlur") {
                blur.setValue(maskCI.clampedToExtent(), forKey: kCIInputImageKey)
                blur.setValue(options.edgeFeather, forKey: kCIInputRadiusKey)
                if let out = blur.outputImage?.cropped(to: targetExtent) {
                    maskCI = out
                }
            }
        }

        var maskAlpha = renderCIImageToMaskAlpha(maskCI, width: width, height: height)

        // Apply optional manual brush add/erase refinement strokes
        if !options.brushStrokes.isEmpty {
            applyBrushStrokes(options.brushStrokes, to: &maskAlpha, width: width, height: height)
        }

        // Compute foreground pixels with soft alpha preserved (straight RGBA8)
        let pixelCount = width * height
        var fgRGBA = [UInt8](repeating: 0, count: pixelCount * 4)
        loaded.rgbaPixels.withUnsafeBufferPointer { src in
            maskAlpha.withUnsafeBufferPointer { mask in
                fgRGBA.withUnsafeMutableBufferPointer { dst in
                    for p in 0..<pixelCount {
                        let i = p * 4
                        let origA = Int(src[i + 3])
                        let maskA = Int(mask[p])
                        let outA = UInt8((origA * maskA + 127) / 255)
                        if outA == 0 {
                            dst[i] = 0; dst[i + 1] = 0; dst[i + 2] = 0; dst[i + 3] = 0
                        } else {
                            dst[i] = src[i]
                            dst[i + 1] = src[i + 1]
                            dst[i + 2] = src[i + 2]
                            dst[i + 3] = outA
                        }
                    }
                }
            }
        }

        var finalPixels: [UInt8]
        var finalW = width
        var finalH = height
        var trimmedRect: PixelCropRect? = nil

        if options.exportMaskOnly {
            finalPixels = [UInt8](repeating: 255, count: pixelCount * 4)
            for p in 0..<pixelCount {
                let v = maskAlpha[p]
                let i = p * 4
                finalPixels[i] = v; finalPixels[i + 1] = v; finalPixels[i + 2] = v; finalPixels[i + 3] = 255
            }
        } else {
            // Optional tight transparent bounds auto-trim BEFORE opaque background compositing
            var workingFG = fgRGBA
            if options.trimTransparentBounds,
               let bbox = computeMaskBoundingBox(maskAlpha, width: width, height: height, threshold: 8).bbox {
                let pad = options.trimPadding
                let rx = max(0, bbox.x - pad)
                let ry = max(0, bbox.y - pad)
                let rMaxX = min(width, bbox.x + bbox.width + pad)
                let rMaxY = min(height, bbox.y + bbox.height + pad)
                let crop = PixelCropRect(x: rx, y: ry, width: max(1, rMaxX - rx), height: max(1, rMaxY - ry))
                workingFG = cropRGBA(workingFG, width: width, rect: crop)
                finalW = crop.width
                finalH = crop.height
                trimmedRect = crop
            }

            // Composite onto selected background using exact straight-alpha Porter-Duff SourceOver
            switch options.background {
            case .transparent:
                finalPixels = workingFG

            case .solidColor(let bg):
                finalPixels = compositeOverSolid(fg: workingFG, width: finalW, height: finalH, bg: bg)

            case .linearGradient(let startC, let endC, let angleDeg):
                finalPixels = compositeOverGradient(fg: workingFG, width: finalW, height: finalH, start: startC, end: endC, angleDegrees: angleDeg)

            case .customImagePath(let path):
                let bgData: Data
                if let provided = customBackgroundData {
                    bgData = provided
                } else {
                    let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
                    guard let d = try? Data(contentsOf: url) else {
                        throw SubjectCutoutError.backgroundImageDecodeFailed
                    }
                    bgData = d
                }
                guard let bgLoaded = try? ImageLoader.load(data: bgData) else {
                    throw SubjectCutoutError.backgroundImageDecodeFailed
                }
                finalPixels = try compositeOverCustomImage(fg: workingFG, width: finalW, height: finalH, bg: bgLoaded, colorSpace: loaded.colorSpace)
            }
        }

        let analysis = ImageLoader.analyzeRGBA(finalPixels)
        let wantsAlpha = !options.exportMaskOnly && options.background == .transparent && analysis.hasEffectiveAlpha
        let targetFmt: ImageFormat
        if let requested = options.outputFormat, requested.canEncodeNatively {
            targetFmt = (wantsAlpha && !requested.supportsAlpha) ? .png : requested
        } else {
            targetFmt = (wantsAlpha || options.exportMaskOnly) ? .png : .png
        }

        guard let outCG = ImageLoader.makeCGImage(
            rgbaPixels: finalPixels,
            width: finalW,
            height: finalH,
            colorSpace: loaded.colorSpace,
            hasAlpha: analysis.hasEffectiveAlpha
        ) else {
            throw SubjectCutoutError.maskGenerationFailed(L("无法构建抠图图像。"))
        }

        let outputData: Data
        if targetFmt == .png {
            let isSRGB = (loaded.colorSpace.name as String?) == (CGColorSpace.sRGB as String)
            let chunks = MetadataProcessor.filterPNGTextChunks(loaded.pngTextChunks, policy: options.metadataPolicy)
            guard let png = PNGEncoder.encodeLossless(
                rgbaPixels: finalPixels,
                width: finalW,
                height: finalH,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                isGrayscale: analysis.isGrayscale,
                exactPalette: analysis.exactPalette,
                iccProfileData: loaded.iccProfileData,
                isSRGB: isSRGB,
                preservedTextChunks: chunks
            ) else {
                throw CompressionError.encodingFailed
            }
            outputData = png
        } else {
            guard let enc = ImageIOEncoder.encode(
                cgImage: outCG,
                format: targetFmt,
                quality: options.quality,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                backgroundColor: .white,
                preservedProperties: loaded.originalProperties,
                metadataPolicy: options.metadataPolicy
            ) else {
                throw CompressionError.encodingFailed
            }
            outputData = enc
        }

        let advisory = MetadataProcessor.buildProvenanceAdvisory(
            sourceHasC2PA: loaded.info.hasC2PA,
            pixelsOrBitstreamChanged: true,
            policy: options.metadataPolicy,
            preservedDeclarations: loaded.metadataAudit.provenanceFields
        )

        return SubjectCutoutResult(
            outputData: outputData,
            outputFormat: targetFmt,
            rgbaPixels: finalPixels,
            maskAlpha: maskAlpha,
            width: finalW,
            height: finalH,
            detectedInstanceCount: available.count,
            selectedInstances: Array(chosenSet).sorted(),
            trimmedRect: trimmedRect,
            provenanceAdvisory: advisory,
            elapsedSeconds: CFAbsoluteTimeGetCurrent() - start
        )
    }

    // MARK: - Mask Extraction, Brush Refinement & Compositing Helpers

    private func extractMaskAlphaBytes(from buffer: CVPixelBuffer, targetWidth: Int, targetHeight: Int) -> [UInt8] {
        let ci = CIImage(cvPixelBuffer: buffer)
        return renderCIImageToMaskAlpha(ci, width: targetWidth, height: targetHeight)
    }

    private func renderCIImageToMaskAlpha(_ ciImage: CIImage, width: Int, height: Int) -> [UInt8] {
        let extent = CGRect(x: 0, y: 0, width: width, height: height)
        var scaled = ciImage
        if abs(scaled.extent.width - Double(width)) > 0.5 || abs(scaled.extent.height - Double(height)) > 0.5 {
            let sx = Double(width) / max(1.0, scaled.extent.width)
            let sy = Double(height) / max(1.0, scaled.extent.height)
            scaled = scaled.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        }
        let grayCS = CGColorSpaceCreateDeviceGray()
        let ctx = CIContext(options: [.workingColorSpace: grayCS])
        var out = [UInt8](repeating: 0, count: width * height)
        out.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            ctx.render(
                scaled,
                toBitmap: base,
                rowBytes: width,
                bounds: extent,
                format: .L8,
                colorSpace: grayCS
            )
        }
        return out
    }

    private func applyBrushStrokes(_ strokes: [CutoutBrushStroke], to mask: inout [UInt8], width: Int, height: Int) {
        let minDim = Double(min(width, height))
        for stroke in strokes {
            let cx = stroke.x * Double(width)
            let cy = stroke.y * Double(height)
            let r = max(1.0, stroke.radius * minDim)
            let r2 = r * r
            let innerR = r * (1.0 - stroke.softness)

            let minX = max(0, Int((cx - r).rounded(.down)))
            let maxX = min(width - 1, Int((cx + r).rounded(.up)))
            let minY = max(0, Int((cy - r).rounded(.down)))
            let maxY = min(height - 1, Int((cy + r).rounded(.up)))
            guard minX <= maxX, minY <= maxY else { continue }

            for y in minY...maxY {
                let dy = Double(y) - cy
                let row = y * width
                for x in minX...maxX {
                    let dx = Double(x) - cx
                    let d2 = dx * dx + dy * dy
                    guard d2 <= r2 else { continue }
                    let dist = sqrt(d2)
                    let strength: Double
                    if dist <= innerR || r <= innerR {
                        strength = 1.0
                    } else {
                        strength = max(0.0, min(1.0, 1.0 - (dist - innerR) / (r - innerR)))
                    }
                    let idx = row + x
                    let cur = Double(mask[idx])
                    switch stroke.mode {
                    case .add:
                        mask[idx] = UInt8(max(0, min(255, Int((cur + (255.0 - cur) * strength).rounded()))))
                    case .erase:
                        mask[idx] = UInt8(max(0, min(255, Int((cur * (1.0 - strength)).rounded()))))
                    }
                }
            }
        }
    }

    private func computeMaskBoundingBox(_ mask: [UInt8], width: Int, height: Int, threshold: UInt8) -> (bbox: PixelCropRect?, count: Int) {
        var minX = width, minY = height, maxX = -1, maxY = -1
        var count = 0
        mask.withUnsafeBufferPointer { ptr in
            for y in 0..<height {
                let row = y * width
                for x in 0..<width {
                    if ptr[row + x] >= threshold {
                        count += 1
                        if x < minX { minX = x }
                        if x > maxX { maxX = x }
                        if y < minY { minY = y }
                        if y > maxY { maxY = y }
                    }
                }
            }
        }
        guard maxX >= minX && maxY >= minY else { return (nil, 0) }
        return (PixelCropRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1), count)
    }

    private func cropRGBA(_ rgba: [UInt8], width: Int, rect: PixelCropRect) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: rect.width * rect.height * 4)
        let rowBytes = rect.width * 4
        rgba.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for y in 0..<rect.height {
                    let sOff = ((rect.y + y) * width + rect.x) * 4
                    let dOff = y * rowBytes
                    _ = memcpy(dst.baseAddress!.advanced(by: dOff), src.baseAddress!.advanced(by: sOff), rowBytes)
                }
            }
        }
        return out
    }

    private func compositeOverSolid(fg: [UInt8], width: Int, height: Int, bg: RGB8Color) -> [UInt8] {
        let count = width * height
        var out = [UInt8](repeating: 255, count: count * 4)
        let br = Double(bg.r), bgG = Double(bg.g), bb = Double(bg.b)
        for p in 0..<count {
            let i = p * 4
            let a = Double(fg[i + 3]) / 255.0
            let inv = 1.0 - a
            out[i]     = UInt8(max(0, min(255, Int((Double(fg[i]) * a + br * inv).rounded()))))
            out[i + 1] = UInt8(max(0, min(255, Int((Double(fg[i + 1]) * a + bgG * inv).rounded()))))
            out[i + 2] = UInt8(max(0, min(255, Int((Double(fg[i + 2]) * a + bb * inv).rounded()))))
            out[i + 3] = 255
        }
        return out
    }

    private func compositeOverGradient(
        fg: [UInt8],
        width: Int,
        height: Int,
        start: RGB8Color,
        end: RGB8Color,
        angleDegrees: Double
    ) -> [UInt8] {
        let rad = angleDegrees * .pi / 180.0
        let dx = cos(rad)
        let dy = sin(rad)
        var out = [UInt8](repeating: 255, count: width * height * 4)
        let wF = Double(max(1, width - 1))
        let hF = Double(max(1, height - 1))

        for y in 0..<height {
            let ny = Double(y) / hF - 0.5
            for x in 0..<width {
                let nx = Double(x) / wF - 0.5
                let t = max(0.0, min(1.0, (nx * dx + ny * dy) + 0.5))
                let br = Double(start.r) + (Double(end.r) - Double(start.r)) * t
                let bgG = Double(start.g) + (Double(end.g) - Double(start.g)) * t
                let bb = Double(start.b) + (Double(end.b) - Double(start.b)) * t

                let i = (y * width + x) * 4
                let a = Double(fg[i + 3]) / 255.0
                let inv = 1.0 - a
                out[i]     = UInt8(max(0, min(255, Int((Double(fg[i]) * a + br * inv).rounded()))))
                out[i + 1] = UInt8(max(0, min(255, Int((Double(fg[i + 1]) * a + bgG * inv).rounded()))))
                out[i + 2] = UInt8(max(0, min(255, Int((Double(fg[i + 2]) * a + bb * inv).rounded()))))
                out[i + 3] = 255
            }
        }
        return out
    }

    private func compositeOverCustomImage(
        fg: [UInt8],
        width: Int,
        height: Int,
        bg: LoadedImage,
        colorSpace: CGColorSpace
    ) throws -> [UInt8] {
        let ops = ImageOperationsEngine()
        let fittedBG = try ops.resize(
            loaded: bg,
            options: ResizeOptions(mode: .dimensions(width: width, height: height, fit: .fill), outputFormat: .png)
        )
        let bgLoaded = try ImageLoader.load(data: fittedBG.outputData)
        let bgPixels = bgLoaded.rgbaPixels

        let count = width * height
        var out = [UInt8](repeating: 255, count: count * 4)
        for p in 0..<count {
            let i = p * 4
            let a = Double(fg[i + 3]) / 255.0
            let inv = 1.0 - a
            out[i]     = UInt8(max(0, min(255, Int((Double(fg[i]) * a + Double(bgPixels[i]) * inv).rounded()))))
            out[i + 1] = UInt8(max(0, min(255, Int((Double(fg[i + 1]) * a + Double(bgPixels[i + 1]) * inv).rounded()))))
            out[i + 2] = UInt8(max(0, min(255, Int((Double(fg[i + 2]) * a + Double(bgPixels[i + 2]) * inv).rounded()))))
            out[i + 3] = 255
        }
        return out
    }
}
