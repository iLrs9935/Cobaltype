import CoreGraphics
import CoreImage
import Foundation
import Vision

/// Subject priority weighting mode for Smart Crop composition search.
public enum SmartCropPriority: String, CaseIterable, Sendable, Codable, Identifiable {
    case balanced = "balanced"
    case facesFirst = "faces_first"
    case foregroundSubject = "foreground_subject"
    case textFirst = "text_first"
    case saliency = "saliency"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .balanced: return L("智能均衡")
        case .facesFirst: return L("人像优先")
        case .foregroundSubject: return L("主体优先")
        case .textFirst: return L("文字完整优先")
        case .saliency: return L("视觉显著性")
        }
    }

    public static func parse(_ raw: String) -> SmartCropPriority? {
        SmartCropPriority(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }
}

/// Strategy used when extreme aspect ratios cannot hold all important subjects cleanly by pure cropping.
public enum ExtremeAspectFallbackStrategy: String, CaseIterable, Sendable, Codable, Identifiable {
    /// Automatically choose `.crop` when coverage is safe, or `.padCanvas` / `.extendBackdrop` when truncation would chop key subjects.
    case autoSafe = "auto_safe"
    /// Always crop tightly to target aspect ratio (reports exact coverage & truncation warning if any).
    case forceCrop = "force_crop"
    /// Fit full subject inside target aspect ratio with clean solid editorial padding.
    case padCanvas = "pad_canvas"
    /// Fit full subject inside target aspect ratio and softly extend edge backdrop colors.
    case extendBackdrop = "extend_backdrop"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .autoSafe: return L("自动防截断保护")
        case .forceCrop: return L("严格裁剪")
        case .padCanvas: return L("留白适配画布")
        case .extendBackdrop: return L("柔化扩展画布")
        }
    }

    public static func parse(_ raw: String) -> ExtremeAspectFallbackStrategy? {
        ExtremeAspectFallbackStrategy(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }
}

/// Category of detected compositional region.
public enum SubjectRegionKind: String, Sendable, Codable {
    case face = "face"
    case foreground = "foreground"
    case text = "text"
    case saliency = "saliency"
}

/// Detected visual focus region in top-left upright pixel coordinates.
public struct SubjectFocusRegion: Equatable, Sendable, Codable, Identifiable {
    public let id: String
    public let kind: SubjectRegionKind
    public let rect: PixelCropRect
    public let importanceWeight: Double
    public let confidence: Double

    enum CodingKeys: String, CodingKey {
        case id, kind, rect
        case importanceWeight = "importance_weight"
        case confidence
    }
}

/// Summary of all detected compositional focus regions in an image.
public struct SubjectRegionsReport: Equatable, Sendable, Codable {
    public let width: Int
    public let height: Int
    public let regions: [SubjectFocusRegion]
    public let primaryFocalPointNormalized: [Double] // [x, y] in [0, 1] top-left
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case width, height, regions
        case primaryFocalPointNormalized = "primary_focal_point_normalized"
        case elapsedMs = "elapsed_ms"
    }
}

/// Options controlling subject-aware smart cropping.
public struct SmartCropOptions: Equatable, Sendable, Codable {
    /// Target aspect ratio (`width / height`), e.g. `16.0/9.0`, `1.0`, `3.0/4.0`.
    public var targetAspectRatio: Double
    /// Optional final output pixel width/height after smart crop/pad.
    public var targetWidth: Int?
    public var targetHeight: Int?
    public var priority: SmartCropPriority
    /// Optional manual focal anchor `(x, y)` in `[0, 1]` top-left normalized coordinates.
    public var manualAnchorX: Double?
    public var manualAnchorY: Double?
    /// Include Vision OCR text bounding boxes in protection map (recommended for UI/documents).
    public var protectText: Bool
    /// Behavior when extreme aspect ratio would truncate important faces/subjects.
    public var fallbackStrategy: ExtremeAspectFallbackStrategy
    /// Background color used when `.padCanvas` is applied.
    public var padBackgroundColor: RGB8Color
    public var outputFormat: ImageFormat?
    public var quality: Double
    public var metadataPolicy: MetadataPolicy

    public init(
        targetAspectRatio: Double = 1.0,
        targetWidth: Int? = nil,
        targetHeight: Int? = nil,
        priority: SmartCropPriority = .balanced,
        manualAnchorX: Double? = nil,
        manualAnchorY: Double? = nil,
        protectText: Bool = true,
        fallbackStrategy: ExtremeAspectFallbackStrategy = .autoSafe,
        padBackgroundColor: RGB8Color = RGB8Color(r: 244, g: 247, b: 251),
        outputFormat: ImageFormat? = nil,
        quality: Double = 0.92,
        metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance
    ) {
        self.targetAspectRatio = max(0.1, min(10.0, targetAspectRatio))
        self.targetWidth = targetWidth
        self.targetHeight = targetHeight
        self.priority = priority
        self.manualAnchorX = manualAnchorX.map { max(0.0, min(1.0, $0)) }
        self.manualAnchorY = manualAnchorY.map { max(0.0, min(1.0, $0)) }
        self.protectText = protectText
        self.fallbackStrategy = fallbackStrategy
        self.padBackgroundColor = padBackgroundColor
        self.outputFormat = outputFormat
        self.quality = max(0.1, min(1.0, quality))
        self.metadataPolicy = metadataPolicy
    }
}

/// Candidate composition proposal evaluated by `SmartCropEngine`.
public struct SmartCropCandidateProposal: Equatable, Sendable, Codable {
    public let strategy: String // "crop" | "pad_canvas" | "extend_backdrop"
    public let cropRect: PixelCropRect?
    public let subjectCoverageRatio: Double
    public let faceIntegrityRatio: Double
    public let score: Double
    public let note: String

    enum CodingKeys: String, CodingKey {
        case strategy
        case cropRect = "crop_rect"
        case subjectCoverageRatio = "subject_coverage_ratio"
        case faceIntegrityRatio = "face_integrity_ratio"
        case score, note
    }
}

/// Output produced by `SmartCropEngine.smartCrop`.
public struct SmartCropResult: Sendable {
    public let outputData: Data
    public let outputFormat: ImageFormat
    public let rgbaPixels: [UInt8]
    public let width: Int
    public let height: Int
    public let appliedStrategy: String
    public let chosenCropRect: PixelCropRect?
    public let subjectCoverageRatio: Double
    public let faceIntegrityRatio: Double
    public let subjectTruncationRisk: Bool
    public let detectedRegions: [SubjectFocusRegion]
    public let candidateProposals: [SmartCropCandidateProposal]
    public let warnings: [String]
    public let elapsedSeconds: Double
}

/// Subject-aware Smart Crop engine combining Apple Vision faces, foreground instance segmentation,
/// attention-based saliency, and optional OCR text regions with safe extreme-aspect fallbacks.
public struct SmartCropEngine: Sendable {
    public init() {}

    // MARK: - 1. Detect Multi-Signal Subject Regions

    public func detectSubjectRegions(
        loaded: LoadedImage,
        priority: SmartCropPriority = .balanced,
        includeText: Bool = true
    ) throws -> SubjectRegionsReport {
        let start = CFAbsoluteTimeGetCurrent()
        let width = loaded.info.width
        let height = loaded.info.height
        let cgImage = loaded.cgImage

        let faceReq = VNDetectFaceRectanglesRequest()
        let saliencyReq = VNGenerateAttentionBasedSaliencyImageRequest()
        let textReq = VNRecognizeTextRequest()
        textReq.recognitionLevel = .fast
        textReq.recognitionLanguages = ["zh-Hans", "en-US"]

        var requests: [VNRequest] = [faceReq, saliencyReq]
        if includeText { requests.append(textReq) }

        var fgReq: VNRequest? = nil
        if #available(macOS 14.0, *) {
            let fg = VNGenerateForegroundInstanceMaskRequest()
            fgReq = fg
            requests.append(fg)
        }

        var fgMaskBBox: PixelCropRect? = nil
        try? VisionExecutionQueue.withLockedHandler(cgImage: cgImage) { handler in
            for request in requests {
                try? handler.perform([request])
            }
            if #available(macOS 14.0, *),
               let fg = fgReq as? VNGenerateForegroundInstanceMaskRequest,
               let obs = fg.results?.first,
               !obs.allInstances.isEmpty,
               let maskBuf = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler) {
                fgMaskBBox = extractForegroundMaskBBox(ciImage: CIImage(cvPixelBuffer: maskBuf), width: width, height: height)
            }
        }

        let weights = regionWeights(for: priority)
        var regions: [SubjectFocusRegion] = []
        var seq = 0

        // 1. Faces (highest truncation sensitivity)
        if let faces = faceReq.results {
            for face in faces {
                seq += 1
                let rect = visionToPixelRect(face.boundingBox, w: width, h: height, expandFraction: 0.14)
                regions.append(SubjectFocusRegion(
                    id: "face_\(seq)",
                    kind: .face,
                    rect: rect,
                    importanceWeight: weights.face,
                    confidence: Double(face.confidence)
                ))
            }
        }

        // 2. Foreground Instances (macOS 14+)
        if let bbox = fgMaskBBox {
            seq += 1
            regions.append(SubjectFocusRegion(
                id: "fg_\(seq)",
                kind: .foreground,
                rect: bbox,
                importanceWeight: weights.foreground,
                confidence: 0.92
            ))
        }

        // 3. Attention Saliency Objects
        if let salObs = saliencyReq.results?.first, let objects = salObs.salientObjects {
            for obj in objects {
                seq += 1
                let rect = visionToPixelRect(obj.boundingBox, w: width, h: height, expandFraction: 0.04)
                regions.append(SubjectFocusRegion(
                    id: "sal_\(seq)",
                    kind: .saliency,
                    rect: rect,
                    importanceWeight: weights.saliency,
                    confidence: Double(obj.confidence)
                ))
            }
        }

        // 4. OCR Text Blocks (for UI/documents/posters)
        if includeText, let textObs = textReq.results {
            // Merge nearby text lines into top salient text boxes (up to 12 largest)
            let sortedText = textObs.sorted { ($0.boundingBox.width * $0.boundingBox.height) > ($1.boundingBox.width * $1.boundingBox.height) }
            for t in sortedText.prefix(12) {
                seq += 1
                let rect = visionToPixelRect(t.boundingBox, w: width, h: height, expandFraction: 0.04)
                regions.append(SubjectFocusRegion(
                    id: "txt_\(seq)",
                    kind: .text,
                    rect: rect,
                    importanceWeight: weights.text,
                    confidence: Double(t.confidence)
                ))
            }
        }

        // Compute weighted focal centroid
        var sumW = 0.0
        var sumX = 0.0
        var sumY = 0.0
        for r in regions {
            let area = Double(r.rect.width * r.rect.height)
            let wgt = r.importanceWeight * max(0.1, r.confidence) * sqrt(max(1.0, area))
            let cx = (Double(r.rect.x) + Double(r.rect.width) * 0.5) / Double(max(1, width))
            let cy = (Double(r.rect.y) + Double(r.rect.height) * 0.5) / Double(max(1, height))
            sumX += cx * wgt
            sumY += cy * wgt
            sumW += wgt
        }
        let focalX = sumW > 1e-6 ? sumX / sumW : 0.5
        let focalY = sumW > 1e-6 ? sumY / sumW : 0.5

        return SubjectRegionsReport(
            width: width,
            height: height,
            regions: regions,
            primaryFocalPointNormalized: [(focalX * 1000).rounded() / 1000, (focalY * 1000).rounded() / 1000],
            elapsedMs: Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
        )
    }

    // MARK: - 2. Smart Crop Execution with Extreme-Aspect Safety

    public func smartCrop(
        loaded: LoadedImage,
        options: SmartCropOptions,
        precomputedRegions: [SubjectFocusRegion]? = nil
    ) throws -> SmartCropResult {
        let start = CFAbsoluteTimeGetCurrent()
        let srcW = loaded.info.width
        let srcH = loaded.info.height

        let resolvedAspect: Double
        if let tw = options.targetWidth, let th = options.targetHeight, tw > 0, th > 0 {
            resolvedAspect = Double(tw) / Double(th)
        } else {
            resolvedAspect = options.targetAspectRatio
        }

        let detectedRegions: [SubjectFocusRegion]
        if let precomputed = precomputedRegions {
            let w = regionWeights(for: options.priority)
            detectedRegions = precomputed.compactMap { region in
                if region.kind == .text && !options.protectText { return nil }
                let weight: Double
                switch region.kind {
                case .face: weight = w.face
                case .foreground: weight = w.foreground
                case .saliency: weight = w.saliency
                case .text: weight = w.text
                }
                return SubjectFocusRegion(
                    id: region.id,
                    kind: region.kind,
                    rect: region.rect,
                    importanceWeight: weight,
                    confidence: region.confidence
                )
            }
        } else {
            detectedRegions = try detectSubjectRegions(
                loaded: loaded,
                priority: options.priority,
                includeText: options.protectText
            ).regions
        }

        // Compute optimal pure-crop window for target aspect ratio
        let cropSize = ImageOperationsEngine.centeredCropRect(
            imageWidth: srcW,
            imageHeight: srcH,
            aspectRatio: resolvedAspect
        )
        let bestCropEval = searchOptimalCropWindow(
            imageWidth: srcW,
            imageHeight: srcH,
            cropWidth: cropSize.width,
            cropHeight: cropSize.height,
            regions: detectedRegions,
            manualAnchorX: options.manualAnchorX,
            manualAnchorY: options.manualAnchorY
        )

        let truncationRisk = bestCropEval.faceIntegrity < 0.85 || bestCropEval.subjectCoverage < 0.72

        // Build candidate proposals (always include pure crop; include safe pad/extend when truncation risk exists or requested)
        var proposals: [SmartCropCandidateProposal] = [
            SmartCropCandidateProposal(
                strategy: "crop",
                cropRect: bestCropEval.rect,
                subjectCoverageRatio: round4(bestCropEval.subjectCoverage),
                faceIntegrityRatio: round4(bestCropEval.faceIntegrity),
                score: round4(bestCropEval.score),
                note: truncationRisk
                    ? L("极端宽高比下纯裁剪会截断部分主体（主体完整度 {0}%）。", Int(bestCropEval.subjectCoverage * 100))
                    : L("主体完整构图，边缘留白自然（主体完整度 {0}%）。", Int(bestCropEval.subjectCoverage * 100))
            )
        ]

        if truncationRisk || options.fallbackStrategy == .padCanvas || options.fallbackStrategy == .extendBackdrop {
            proposals.append(SmartCropCandidateProposal(
                strategy: "pad_canvas",
                cropRect: nil,
                subjectCoverageRatio: 1.0,
                faceIntegrityRatio: 1.0,
                score: 0.94,
                note: L("等比完整保留原图主体，两侧/上下采用洁净留白画布适配目标比例（零截断）。")
            ))
            proposals.append(SmartCropCandidateProposal(
                strategy: "extend_backdrop",
                cropRect: nil,
                subjectCoverageRatio: 1.0,
                faceIntegrityRatio: 1.0,
                score: 0.92,
                note: L("等比完整保留原图主体，并用柔化边缘色调自然延展画布背景（零截断）。")
            ))
        }

        // Choose final execution strategy
        let chosenStrategy: String
        var warnings: [String] = []
        switch options.fallbackStrategy {
        case .forceCrop:
            chosenStrategy = "crop"
            if truncationRisk {
                warnings.append(L("目标宽高比与原图差异较大，已按强制裁剪模式执行；部分主体覆盖率为 {0}%。", Int(bestCropEval.subjectCoverage * 100)))
            }
        case .padCanvas:
            chosenStrategy = "pad_canvas"
        case .extendBackdrop:
            chosenStrategy = "extend_backdrop"
        case .autoSafe:
            if truncationRisk {
                chosenStrategy = "extend_backdrop"
                warnings.append(L("检测到极端宽高比可能截断人脸或主要主体，已自动切换为「柔化扩展画布」以保护主体完整。"))
            } else {
                chosenStrategy = "crop"
            }
        }

        // Produce pixel surface according to chosen strategy
        var outPixels: [UInt8]
        var outW: Int
        var outH: Int
        var appliedCropRect: PixelCropRect? = nil

        if chosenStrategy == "crop" {
            let rect = bestCropEval.rect
            outPixels = cropStraightRGBA(loaded.rgbaPixels, width: srcW, rect: rect)
            outW = rect.width
            outH = rect.height
            appliedCropRect = rect
        } else {
            // Compute padded/extended canvas matching resolvedAspect while holding full original image
            let canvasDims = computeEnclosingCanvas(srcWidth: srcW, srcHeight: srcH, targetAspect: resolvedAspect)
            outW = canvasDims.width
            outH = canvasDims.height
            outPixels = try renderPaddedOrExtendedCanvas(
                loaded: loaded,
                canvasWidth: outW,
                canvasHeight: outH,
                extendBackdrop: chosenStrategy == "extend_backdrop",
                padColor: options.padBackgroundColor
            )
        }

        // Optional final targetWidth / targetHeight Lanczos scaling
        if let tw = options.targetWidth, let th = options.targetHeight, (tw != outW || th != outH) {
            guard let scaled = ImageResizer.resize(
                rgbaPixels: outPixels,
                srcWidth: outW,
                srcHeight: outH,
                dstWidth: tw,
                dstHeight: th,
                colorSpace: loaded.colorSpace,
                hasAlpha: loaded.info.hasEffectiveAlpha
            ) else {
                throw ImageOperationError.processingFailed(L("智能裁剪后缩放失败。"))
            }
            outPixels = scaled.rgbaPixels
            outW = tw
            outH = th
        } else if let tw = options.targetWidth, tw != outW {
            let th = max(1, Int((Double(tw) / resolvedAspect).rounded()))
            if let scaled = ImageResizer.resize(rgbaPixels: outPixels, srcWidth: outW, srcHeight: outH, dstWidth: tw, dstHeight: th, colorSpace: loaded.colorSpace, hasAlpha: loaded.info.hasEffectiveAlpha) {
                outPixels = scaled.rgbaPixels; outW = tw; outH = th
            }
        } else if let th = options.targetHeight, th != outH {
            let tw = max(1, Int((Double(th) * resolvedAspect).rounded()))
            if let scaled = ImageResizer.resize(rgbaPixels: outPixels, srcWidth: outW, srcHeight: outH, dstWidth: tw, dstHeight: th, colorSpace: loaded.colorSpace, hasAlpha: loaded.info.hasEffectiveAlpha) {
                outPixels = scaled.rgbaPixels; outW = tw; outH = th
            }
        }

        let analysis = ImageLoader.analyzeRGBA(outPixels)
        guard let outCG = ImageLoader.makeCGImage(
            rgbaPixels: outPixels, width: outW, height: outH,
            colorSpace: loaded.colorSpace, hasAlpha: analysis.hasEffectiveAlpha
        ) else {
            throw ImageOperationError.processingFailed(L("构建智能裁剪图像失败。"))
        }

        let targetFmt = options.outputFormat?.canEncodeNatively == true
            ? options.outputFormat!
            : (loaded.info.format.canEncodeNatively ? loaded.info.format : (analysis.hasEffectiveAlpha ? .png : .jpeg))

        let encoded: Data
        if targetFmt == .png {
            let isSRGB = (loaded.colorSpace.name as String?) == (CGColorSpace.sRGB as String)
            let chunks = MetadataProcessor.filterPNGTextChunks(loaded.pngTextChunks, policy: options.metadataPolicy)
            guard let png = PNGEncoder.encodeLossless(
                rgbaPixels: outPixels, width: outW, height: outH,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                isGrayscale: analysis.isGrayscale,
                exactPalette: analysis.exactPalette,
                iccProfileData: loaded.iccProfileData,
                isSRGB: isSRGB,
                preservedTextChunks: chunks
            ) else {
                throw CompressionError.encodingFailed
            }
            encoded = png
        } else {
            guard let d = ImageIOEncoder.encode(
                cgImage: outCG, format: targetFmt, quality: options.quality,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                backgroundColor: options.padBackgroundColor,
                preservedProperties: loaded.originalProperties,
                metadataPolicy: options.metadataPolicy
            ) else {
                throw CompressionError.encodingFailed
            }
            encoded = d
        }

        if loaded.info.hasC2PA {
            warnings.append(L("原图包含 C2PA 凭证；智能裁剪/构图调整会使旧签名失效，导出时未复制失效签名。"))
        }

        return SmartCropResult(
            outputData: encoded,
            outputFormat: targetFmt,
            rgbaPixels: outPixels,
            width: outW,
            height: outH,
            appliedStrategy: chosenStrategy,
            chosenCropRect: appliedCropRect,
            subjectCoverageRatio: chosenStrategy == "crop" ? round4(bestCropEval.subjectCoverage) : 1.0,
            faceIntegrityRatio: chosenStrategy == "crop" ? round4(bestCropEval.faceIntegrity) : 1.0,
            subjectTruncationRisk: truncationRisk,
            detectedRegions: detectedRegions,
            candidateProposals: proposals,
            warnings: warnings,
            elapsedSeconds: CFAbsoluteTimeGetCurrent() - start
        )
    }

    // MARK: - Window Search & Canvas Synthesis

    private struct WindowEval {
        let rect: PixelCropRect
        let score: Double
        let subjectCoverage: Double
        let faceIntegrity: Double
    }

    private func searchOptimalCropWindow(
        imageWidth: Int,
        imageHeight: Int,
        cropWidth: Int,
        cropHeight: Int,
        regions: [SubjectFocusRegion],
        manualAnchorX: Double?,
        manualAnchorY: Double?
    ) -> WindowEval {
        let maxX = max(0, imageWidth - cropWidth)
        let maxY = max(0, imageHeight - cropHeight)

        // If manual anchor is provided, center tightly around it while staying inside image bounds
        if let ax = manualAnchorX, let ay = manualAnchorY {
            let cx = Int((ax * Double(imageWidth) - Double(cropWidth) * 0.5).rounded())
            let cy = Int((ay * Double(imageHeight) - Double(cropHeight) * 0.5).rounded())
            let r = PixelCropRect(x: max(0, min(maxX, cx)), y: max(0, min(maxY, cy)), width: cropWidth, height: cropHeight)
            let metrics = evaluateWindow(r, regions: regions, imageWidth: imageWidth, imageHeight: imageHeight)
            return WindowEval(rect: r, score: metrics.score, subjectCoverage: metrics.coverage, faceIntegrity: metrics.faceIntegrity)
        }

        if maxX == 0 && maxY == 0 {
            let full = PixelCropRect(x: 0, y: 0, width: cropWidth, height: cropHeight)
            return WindowEval(rect: full, score: 1.0, subjectCoverage: 1.0, faceIntegrity: 1.0)
        }

        let steps = 40
        var xs: [Int] = []
        var ys: [Int] = []
        if maxX == 0 {
            xs = [0]
        } else {
            for i in 0...steps { xs.append(Int((Double(maxX) * Double(i) / Double(steps)).rounded())) }
        }
        if maxY == 0 {
            ys = [0]
        } else {
            for i in 0...steps { ys.append(Int((Double(maxY) * Double(i) / Double(steps)).rounded())) }
        }

        var best = WindowEval(
            rect: PixelCropRect(x: maxX / 2, y: maxY / 2, width: cropWidth, height: cropHeight),
            score: -1e9, subjectCoverage: 1.0, faceIntegrity: 1.0
        )

        for y in ys {
            for x in xs {
                let candidate = PixelCropRect(x: x, y: y, width: cropWidth, height: cropHeight)
                let eval = evaluateWindow(candidate, regions: regions, imageWidth: imageWidth, imageHeight: imageHeight)
                if eval.score > best.score {
                    best = WindowEval(rect: candidate, score: eval.score, subjectCoverage: eval.coverage, faceIntegrity: eval.faceIntegrity)
                }
            }
        }
        return best
    }

    private func evaluateWindow(
        _ win: PixelCropRect,
        regions: [SubjectFocusRegion],
        imageWidth: Int,
        imageHeight: Int
    ) -> (score: Double, coverage: Double, faceIntegrity: Double) {
        if regions.isEmpty {
            // Neutral center preference when no salient region was detected
            let dx = (Double(win.x) + Double(win.width) * 0.5) / Double(max(1, imageWidth)) - 0.5
            let dy = (Double(win.y) + Double(win.height) * 0.5) / Double(max(1, imageHeight)) - 0.5
            return (1.0 - hypot(dx, dy) * 0.1, 1.0, 1.0)
        }

        var totalWeight = 0.0
        var weightedCov = 0.0
        var faceMinCov = 1.0
        var marginBonus = 0.0

        for r in regions {
            let rArea = Double(max(1, r.rect.width * r.rect.height))
            let ix1 = max(win.x, r.rect.x)
            let iy1 = max(win.y, r.rect.y)
            let ix2 = min(win.x + win.width, r.rect.x + r.rect.width)
            let iy2 = min(win.y + win.height, r.rect.y + r.rect.height)
            let inter = (ix2 > ix1 && iy2 > iy1) ? Double((ix2 - ix1) * (iy2 - iy1)) : 0.0
            let cov = inter / rArea

            let w = r.importanceWeight * max(0.2, r.confidence)
            totalWeight += w
            weightedCov += cov * w

            if r.kind == .face {
                faceMinCov = min(faceMinCov, cov)
                // Slight bonus for breathing room above face & near upper-third rule of thirds
                let faceCenterY = (Double(r.rect.y) + Double(r.rect.height) * 0.5 - Double(win.y)) / Double(max(1, win.height))
                if faceCenterY >= 0.22 && faceCenterY <= 0.48 {
                    marginBonus += 0.06
                }
            }

            // Penalize touching/slicing the very edge of a high-importance region
            if cov > 0.05 && cov < 0.96 {
                marginBonus -= (1.0 - cov) * (r.kind == .face ? 0.55 : 0.18)
            }
        }

        let avgCoverage = totalWeight > 1e-6 ? (weightedCov / totalWeight) : 1.0
        // Slight tie-breaker toward centered framing when coverages are equal
        let cx = (Double(win.x) + Double(win.width) * 0.5) / Double(max(1, imageWidth))
        let cy = (Double(win.y) + Double(win.height) * 0.5) / Double(max(1, imageHeight))
        let centerTieBreak = -0.02 * hypot(cx - 0.5, cy - 0.5)

        let score = avgCoverage + marginBonus + centerTieBreak
        return (score, avgCoverage, faceMinCov)
    }

    private func computeEnclosingCanvas(srcWidth: Int, srcHeight: Int, targetAspect: Double) -> (width: Int, height: Int) {
        let currentAspect = Double(srcWidth) / Double(max(1, srcHeight))
        if currentAspect < targetAspect {
            let newW = max(srcWidth, Int((Double(srcHeight) * targetAspect).rounded()))
            return (newW, srcHeight)
        } else {
            let newH = max(srcHeight, Int((Double(srcWidth) / targetAspect).rounded()))
            return (srcWidth, newH)
        }
    }

    private func renderPaddedOrExtendedCanvas(
        loaded: LoadedImage,
        canvasWidth: Int,
        canvasHeight: Int,
        extendBackdrop: Bool,
        padColor: RGB8Color
    ) throws -> [UInt8] {
        let cs = loaded.colorSpace
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        guard let ctx = CGContext(
            data: nil, width: canvasWidth, height: canvasHeight,
            bitsPerComponent: 8, bytesPerRow: canvasWidth * 4,
            space: cs, bitmapInfo: bitmapInfo.rawValue
        ) else {
            throw ImageOperationError.processingFailed(L("创建扩展画布失败。"))
        }

        if extendBackdrop {
            // Draw softly blurred aspect-fill version of the source image as natural backdrop extension
            let ciSrc = CIImage(cgImage: loaded.cgImage).clampedToExtent()
            if let blur = CIFilter(name: "CIGaussianBlur") {
                blur.setValue(ciSrc, forKey: kCIInputImageKey)
                blur.setValue(max(18.0, Double(min(canvasWidth, canvasHeight)) * 0.045), forKey: kCIInputRadiusKey)
                let ciCtx = CIContext(options: [.workingColorSpace: cs])
                let srcExtent = CGRect(x: 0, y: 0, width: loaded.info.width, height: loaded.info.height)
                if let outCI = blur.outputImage?.cropped(to: srcExtent),
                   let blurredCG = ciCtx.createCGImage(outCI, from: srcExtent) {
                    ctx.draw(blurredCG, in: CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
                }
            }
            // Subtle softening glaze so central artwork stays crisp and legible
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.14)
            ctx.fill(CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
        } else {
            ctx.setFillColor(red: CGFloat(padColor.r) / 255, green: CGFloat(padColor.g) / 255, blue: CGFloat(padColor.b) / 255, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
        }

        let drawX = (canvasWidth - loaded.info.width) / 2
        let drawY = (canvasHeight - loaded.info.height) / 2
        ctx.draw(loaded.cgImage, in: CGRect(x: drawX, y: drawY, width: loaded.info.width, height: loaded.info.height))

        guard let cg = ctx.makeImage() else {
            throw ImageOperationError.processingFailed(L("扩展画布渲染失败。"))
        }
        return try ImageLoader.extractStraightRGBA8(from: cg, colorSpace: cs)
    }

    private func regionWeights(for priority: SmartCropPriority) -> (face: Double, foreground: Double, text: Double, saliency: Double) {
        switch priority {
        case .balanced: return (4.0, 2.5, 2.0, 1.2)
        case .facesFirst: return (6.0, 1.8, 1.0, 0.8)
        case .foregroundSubject: return (2.8, 5.0, 1.2, 1.2)
        case .textFirst: return (2.0, 1.5, 5.5, 0.8)
        case .saliency: return (2.0, 2.0, 1.2, 4.5)
        }
    }

    private func visionToPixelRect(_ box: CGRect, w: Int, h: Int, expandFraction: Double) -> PixelCropRect {
        let exW = box.width * expandFraction
        let exH = box.height * expandFraction
        let x1 = max(0.0, box.minX - exW)
        let x2 = min(1.0, box.maxX + exW)
        let yTop = max(0.0, 1.0 - box.maxY - exH)
        let yBot = min(1.0, 1.0 - box.minY + exH)
        let px = Int((x1 * Double(w)).rounded(.down))
        let py = Int((yTop * Double(h)).rounded(.down))
        let pw = max(1, min(w - px, Int(((x2 - x1) * Double(w)).rounded(.up))))
        let ph = max(1, min(h - py, Int(((yBot - yTop) * Double(h)).rounded(.up))))
        return PixelCropRect(x: px, y: py, width: pw, height: ph)
    }

    private func extractForegroundMaskBBox(ciImage: CIImage, width: Int, height: Int) -> PixelCropRect? {
        // Sample at <= 256px for <2ms fast bounding-box extraction
        let sampleLong = 256.0
        let scale = min(1.0, sampleLong / Double(max(width, height)))
        let sw = max(8, Int((Double(width) * scale).rounded()))
        let sh = max(8, Int((Double(height) * scale).rounded()))

        let sx = Double(sw) / max(1.0, ciImage.extent.width)
        let sy = Double(sh) / max(1.0, ciImage.extent.height)
        let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        let grayCS = CGColorSpaceCreateDeviceGray()
        let ctx = CIContext(options: [.workingColorSpace: grayCS])
        var buf = [UInt8](repeating: 0, count: sw * sh)
        buf.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            ctx.render(scaled, toBitmap: base, rowBytes: sw, bounds: CGRect(x: 0, y: 0, width: sw, height: sh), format: .L8, colorSpace: grayCS)
        }

        var minX = sw, minY = sh, maxX = -1, maxY = -1
        for y in 0..<sh {
            let row = y * sw
            for x in 0..<sw where buf[row + x] >= 32 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX && maxY >= minY else { return nil }
        let px = Int((Double(minX) / Double(sw) * Double(width)).rounded(.down))
        let py = Int((Double(minY) / Double(sh) * Double(height)).rounded(.down))
        let pw = max(1, min(width - px, Int((Double(maxX - minX + 1) / Double(sw) * Double(width)).rounded(.up))))
        let ph = max(1, min(height - py, Int((Double(maxY - minY + 1) / Double(sh) * Double(height)).rounded(.up))))
        return PixelCropRect(x: px, y: py, width: pw, height: ph)
    }

    private func cropStraightRGBA(_ rgba: [UInt8], width: Int, rect: PixelCropRect) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: rect.width * rect.height * 4)
        let rowBytes = rect.width * 4
        rgba.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for row in 0..<rect.height {
                    let sOff = ((rect.y + row) * width + rect.x) * 4
                    let dOff = row * rowBytes
                    _ = memcpy(dst.baseAddress!.advanced(by: dOff), src.baseAddress!.advanced(by: sOff), rowBytes)
                }
            }
        }
        return out
    }

    private func round4(_ v: Double) -> Double {
        (v * 10_000.0).rounded() / 10_000.0
    }
}
