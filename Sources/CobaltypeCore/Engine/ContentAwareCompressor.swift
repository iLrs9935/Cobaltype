import CoreGraphics
import CoreImage
import Foundation
import Vision

/// Summary of high-value visual regions identified for Content-aware Compression weighting.
public struct ImportanceMapSummary: Equatable, Sendable, Codable {
    public let textRegionCount: Int
    public let faceRegionCount: Int
    public let hasForegroundSubject: Bool
    public let highValuePixelPercent: Double
    public let edgePixelPercent: Double
    public let analysisElapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case textRegionCount = "text_region_count"
        case faceRegionCount = "face_region_count"
        case hasForegroundSubject = "has_foreground_subject"
        case highValuePixelPercent = "high_value_pixel_percent"
        case edgePixelPercent = "edge_pixel_percent"
        case analysisElapsedMs = "analysis_elapsed_ms"
    }
}

/// Options controlling Content-aware Compression.
public struct ContentAwareCompressionOptions: Equatable, Sendable, Codable {
    public var targetBytes: Int
    public var allowedFormats: [ImageFormat]?
    public var allowResizing: Bool
    public var minWidth: Int?
    public var minHeight: Int?
    public var preserveAlpha: Bool
    public var metadataPolicy: MetadataPolicy
    public var textWeight: Double
    public var faceWeight: Double
    public var subjectWeight: Double
    public var edgeWeight: Double
    public var timeBudgetSeconds: Double

    public init(
        targetBytes: Int,
        allowedFormats: [ImageFormat]? = nil,
        allowResizing: Bool = true,
        minWidth: Int? = nil,
        minHeight: Int? = nil,
        preserveAlpha: Bool = true,
        metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance,
        textWeight: Double = 4.5,
        faceWeight: Double = 4.0,
        subjectWeight: Double = 2.5,
        edgeWeight: Double = 2.2,
        timeBudgetSeconds: Double = 8.0
    ) {
        self.targetBytes = targetBytes
        self.allowedFormats = allowedFormats
        self.allowResizing = allowResizing
        self.minWidth = minWidth
        self.minHeight = minHeight
        self.preserveAlpha = preserveAlpha
        self.metadataPolicy = metadataPolicy
        self.textWeight = max(1.0, min(10.0, textWeight))
        self.faceWeight = max(1.0, min(10.0, faceWeight))
        self.subjectWeight = max(1.0, min(10.0, subjectWeight))
        self.edgeWeight = max(1.0, min(10.0, edgeWeight))
        self.timeBudgetSeconds = max(1.0, timeBudgetSeconds)
    }
}

/// Measured result of Content-aware Compression including regional fidelity & edge sharpness metrics.
public struct ContentAwareCompressionResult: Sendable {
    public let outputData: Data
    public let outputFormat: ImageFormat
    public let originalBytes: Int
    public let compressedBytes: Int
    public let targetBytes: Int
    public let reachedTarget: Bool
    public let width: Int
    public let height: Int
    public let ssim: Double
    public let weightedSSIM: Double
    public let edgeSharpnessRetention: Double
    public let psnrDb: Double?
    public let strategy: String
    public let importanceSummary: ImportanceMapSummary
    public let evaluatedCandidateCount: Int
    public let provenanceWarnings: [String]
    public let elapsedSeconds: Double
}

/// Content-aware image compression engine that identifies text, faces, foreground subjects,
/// and fine technical edges to build a spatial fidelity weight map, then searches codecs,
/// quantization parameters, dithering levels, and legal scales to maximize high-value region
/// fidelity within a fixed byte budget (without tampering with image content).
public struct ContentAwareCompressor: Sendable {
    private let optimizer = SmartOptimizer()

    public init() {}

    /// Build a spatial importance weight map aligned to `mapWidth × mapHeight` (`<= 512px` long edge for speed).
    public func buildImportanceMap(
        loaded: LoadedImage,
        textWeight: Double = 4.5,
        faceWeight: Double = 4.0,
        subjectWeight: Double = 2.5,
        edgeWeight: Double = 2.2
    ) -> (weights: [Double], mapWidth: Int, mapHeight: Int, summary: ImportanceMapSummary) {
        let start = CFAbsoluteTimeGetCurrent()
        let srcW = loaded.info.width
        let srcH = loaded.info.height
        let maxEdge = 512
        let ratio = min(1.0, Double(maxEdge) / Double(max(1, max(srcW, srcH))))
        let mw = max(16, Int((Double(srcW) * ratio).rounded()))
        let mh = max(16, Int((Double(srcH) * ratio).rounded()))

        var weights = [Double](repeating: 1.0, count: mw * mh)

        // 1. Vision OCR text boxes + Face rectangles + Foreground mask
        let textReq = VNRecognizeTextRequest()
        textReq.recognitionLevel = .fast
        textReq.recognitionLanguages = ["zh-Hans", "en-US"]
        let faceReq = VNDetectFaceRectanglesRequest()
        var requests: [VNRequest] = [textReq, faceReq]

        var fgReq: VNRequest? = nil
        if #available(macOS 14.0, *) {
            let fg = VNGenerateForegroundInstanceMaskRequest()
            fgReq = fg
            requests.append(fg)
        }

        var fgMaskBytes: [UInt8]? = nil
        try? VisionExecutionQueue.withLockedHandler(cgImage: loaded.cgImage) { handler in
            for request in requests {
                try? handler.perform([request])
            }
            if #available(macOS 14.0, *),
               let fg = fgReq as? VNGenerateForegroundInstanceMaskRequest,
               let obs = fg.results?.first,
               !obs.allInstances.isEmpty,
               let maskBuf = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler) {
                let ci = CIImage(cvPixelBuffer: maskBuf)
                let sx = Double(mw) / max(1.0, ci.extent.width)
                let sy = Double(mh) / max(1.0, ci.extent.height)
                let scaled = ci.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                let gray = CGColorSpaceCreateDeviceGray()
                let ctx = CIContext(options: [.workingColorSpace: gray])
                var maskBytes = [UInt8](repeating: 0, count: mw * mh)
                maskBytes.withUnsafeMutableBytes { raw in
                    if let base = raw.baseAddress {
                        ctx.render(scaled, toBitmap: base, rowBytes: mw, bounds: CGRect(x: 0, y: 0, width: mw, height: mh), format: .L8, colorSpace: gray)
                    }
                }
                fgMaskBytes = maskBytes
            }
        }

        let textBoxes = (textReq.results ?? []).map(\.boundingBox)
        let faceBoxes = (faceReq.results ?? []).map(\.boundingBox)

        func paintVisionBox(_ box: CGRect, value: Double) {
            let x1 = max(0, Int((box.minX * Double(mw)).rounded(.down)) - 2)
            let x2 = min(mw - 1, Int((box.maxX * Double(mw)).rounded(.up)) + 2)
            let y1 = max(0, Int(((1.0 - box.maxY) * Double(mh)).rounded(.down)) - 2)
            let y2 = min(mh - 1, Int(((1.0 - box.minY) * Double(mh)).rounded(.up)) + 2)
            guard x1 <= x2 && y1 <= y2 else { return }
            for y in y1...y2 {
                let row = y * mw
                for x in x1...x2 {
                    if value > weights[row + x] { weights[row + x] = value }
                }
            }
        }

        // Foreground instance soft mask painting
        var hasFG = false
        if let maskBytes = fgMaskBytes {
            hasFG = true
            for idx in 0..<(mw * mh) where maskBytes[idx] >= 48 {
                let factor = Double(maskBytes[idx]) / 255.0
                let w = 1.0 + (subjectWeight - 1.0) * factor
                if w > weights[idx] { weights[idx] = w }
            }
        }

        for b in faceBoxes { paintVisionBox(b, value: faceWeight) }
        for b in textBoxes { paintVisionBox(b, value: textWeight) }

        // 2. High-gradient technical edge / fine-line detection via Sobel on downsampled luma
        let sampleRGBA: [UInt8]
        if mw == srcW && mh == srcH {
            sampleRGBA = loaded.rgbaPixels
        } else if let resized = ImageResizer.resize(
            rgbaPixels: loaded.rgbaPixels, srcWidth: srcW, srcHeight: srcH,
            dstWidth: mw, dstHeight: mh, colorSpace: loaded.colorSpace, hasAlpha: false
        ) {
            sampleRGBA = resized.rgbaPixels
        } else {
            sampleRGBA = []
        }

        var edgePixels = 0
        if sampleRGBA.count == mw * mh * 4 && mw >= 3 && mh >= 3 {
            var luma = [Double](repeating: 0, count: mw * mh)
            for i in 0..<(mw * mh) {
                let p = i * 4
                luma[i] = 0.299 * Double(sampleRGBA[p]) + 0.587 * Double(sampleRGBA[p + 1]) + 0.114 * Double(sampleRGBA[p + 2])
            }
            for y in 1..<(mh - 1) {
                let r0 = (y - 1) * mw, r1 = y * mw, r2 = (y + 1) * mw
                for x in 1..<(mw - 1) {
                    let gx = -luma[r0 + x - 1] + luma[r0 + x + 1] - 2 * luma[r1 + x - 1] + 2 * luma[r1 + x + 1] - luma[r2 + x - 1] + luma[r2 + x + 1]
                    let gy = -luma[r0 + x - 1] - 2 * luma[r0 + x] - luma[r0 + x + 1] + luma[r2 + x - 1] + 2 * luma[r2 + x] + luma[r2 + x + 1]
                    let mag = hypot(gx, gy)
                    if mag > 55.0 {
                        edgePixels += 1
                        if edgeWeight > weights[r1 + x] {
                            weights[r1 + x] = edgeWeight
                        }
                    }
                }
            }
        }

        let total = max(1, mw * mh)
        let highValCount = weights.filter { $0 > 1.25 }.count
        let summary = ImportanceMapSummary(
            textRegionCount: textBoxes.count,
            faceRegionCount: faceBoxes.count,
            hasForegroundSubject: hasFG,
            highValuePixelPercent: ((Double(highValCount) / Double(total)) * 1000.0).rounded() / 10.0,
            edgePixelPercent: ((Double(edgePixels) / Double(total)) * 1000.0).rounded() / 10.0,
            analysisElapsedMs: Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
        )
        return (weights, mw, mh, summary)
    }

    /// Compress an image maximizing fidelity on high-value regions (text, faces, subjects, fine edges)
    /// within `options.targetBytes`.
    public func compress(
        loaded: LoadedImage,
        options: ContentAwareCompressionOptions,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) throws -> ContentAwareCompressionResult {
        let start = CFAbsoluteTimeGetCurrent()
        onProgress?(0.10, L("正在分析文字、主体与技术线条保真权重…"))

        let (weights, _, _, importanceSummary) = buildImportanceMap(
            loaded: loaded,
            textWeight: options.textWeight,
            faceWeight: options.faceWeight,
            subjectWeight: options.subjectWeight,
            edgeWeight: options.edgeWeight
        )

        // When text/edges dominate, ensure PNG (crisp edges, zero 4:2:0 chroma subsampling!) AND HEIC/JPEG are both explored
        let resolvedFormats: [ImageFormat]
        if let explicit = options.allowedFormats, !explicit.isEmpty {
            resolvedFormats = explicit
        } else if loaded.info.hasEffectiveAlpha && options.preserveAlpha {
            resolvedFormats = [.png, .heic]
        } else if importanceSummary.textRegionCount > 0 || importanceSummary.edgePixelPercent > 8.0 {
            resolvedFormats = [.png, .heic, .jpeg]
        } else {
            resolvedFormats = [.heic, .jpeg, .png]
        }

        onProgress?(0.30, L("正在基于区域加权保真度搜索最优编码方案…"))
        let constraints = OptimizationConstraints(
            maxBytes: options.targetBytes,
            minWidth: options.minWidth,
            minHeight: options.minHeight,
            allowedFormats: resolvedFormats,
            preserveAlpha: options.preserveAlpha,
            preserveColorSpace: true,
            allowResizing: options.allowResizing,
            metadataPolicy: options.metadataPolicy,
            timeBudgetSeconds: options.timeBudgetSeconds,
            priority: .textAndEdges
        )

        let optResult = try optimizer.optimize(
            loaded: loaded,
            constraints: constraints,
            spatialWeights: weights,
            onProgress: { p, msg in onProgress?(0.30 + p * 0.60, msg) }
        )

        guard let chosen = optResult.selected ?? optResult.bestCompromise else {
            throw CompressionError.encodingFailed
        }

        onProgress?(0.95, L("正在计算边缘清晰度与区域保真指标…"))
        let candLoaded = try ImageLoader.load(data: chosen.data)
        let labReport = try QualityLab.compare(
            reference: loaded,
            candidate: candLoaded,
            alignment: .upscaleCandidateToReference,
            evaluateOCR: false,
            spatialWeights: weights,
            maxEvaluationLongEdge: 512
        )

        onProgress?(1.0, L("内容感知压缩完成"))
        return ContentAwareCompressionResult(
            outputData: chosen.data,
            outputFormat: chosen.format,
            originalBytes: loaded.info.byteCount,
            compressedBytes: chosen.data.count,
            targetBytes: options.targetBytes,
            reachedTarget: chosen.data.count <= options.targetBytes,
            width: chosen.summary.width,
            height: chosen.summary.height,
            ssim: labReport.ssim,
            weightedSSIM: labReport.weightedSSIM ?? labReport.ssim,
            edgeSharpnessRetention: labReport.edgeSharpnessRetention,
            psnrDb: labReport.psnrDb,
            strategy: L("内容感知优选 · {0}", chosen.summary.strategy),
            importanceSummary: importanceSummary,
            evaluatedCandidateCount: optResult.allCandidates.count,
            provenanceWarnings: optResult.provenanceWarnings,
            elapsedSeconds: CFAbsoluteTimeGetCurrent() - start
        )
    }
}
