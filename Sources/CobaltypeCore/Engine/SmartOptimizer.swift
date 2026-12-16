import CoreGraphics
import Foundation

/// Soft preference guiding candidate selection among feasible Pareto-optimal solutions.
public enum OptimizationPriority: String, CaseIterable, Sendable, Codable, Identifiable {
    case balanced = "balanced"
    case maxQuality = "max_quality"
    case minSize = "min_size"
    case preserveResolution = "preserve_resolution"
    case textAndEdges = "text_and_edges"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .balanced: return L("综合平衡")
        case .maxQuality: return L("画质优先")
        case .minSize: return L("体积最小")
        case .preserveResolution: return L("分辨率优先")
        case .textAndEdges: return L("文字边缘优先")
        }
    }

    public static func parse(_ raw: String) -> OptimizationPriority? {
        OptimizationPriority(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }
}

/// Unified hard and soft constraints for `SmartOptimizer`.
public struct OptimizationConstraints: Equatable, Sendable, Codable {
    // Hard constraints (NEVER silently violated)
    public var maxBytes: Int?
    public var minWidth: Int?
    public var minHeight: Int?
    public var exactWidth: Int?
    public var exactHeight: Int?
    public var minSSIM: Double?
    public var minPSNR: Double?
    public var allowedFormats: [ImageFormat]?
    public var preserveAlpha: Bool
    public var preserveColorSpace: Bool
    public var allowResizing: Bool
    public var metadataPolicy: MetadataPolicy
    public var timeBudgetSeconds: Double?

    // Soft optimization preference
    public var priority: OptimizationPriority

    public init(
        maxBytes: Int? = nil,
        minWidth: Int? = nil,
        minHeight: Int? = nil,
        exactWidth: Int? = nil,
        exactHeight: Int? = nil,
        minSSIM: Double? = nil,
        minPSNR: Double? = nil,
        allowedFormats: [ImageFormat]? = nil,
        preserveAlpha: Bool = true,
        preserveColorSpace: Bool = true,
        allowResizing: Bool = true,
        metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance,
        timeBudgetSeconds: Double? = 8.0,
        priority: OptimizationPriority = .balanced
    ) {
        self.maxBytes = maxBytes
        self.minWidth = minWidth
        self.minHeight = minHeight
        self.exactWidth = exactWidth
        self.exactHeight = exactHeight
        self.minSSIM = minSSIM
        self.minPSNR = minPSNR
        self.allowedFormats = allowedFormats
        self.preserveAlpha = preserveAlpha
        self.preserveColorSpace = preserveColorSpace
        self.allowResizing = allowResizing
        self.metadataPolicy = metadataPolicy
        self.timeBudgetSeconds = timeBudgetSeconds
        self.priority = priority
    }

    enum CodingKeys: String, CodingKey {
        case maxBytes = "max_bytes"
        case minWidth = "min_width"
        case minHeight = "min_height"
        case exactWidth = "exact_width"
        case exactHeight = "exact_height"
        case minSSIM = "min_ssim"
        case minPSNR = "min_psnr"
        case allowedFormats = "allowed_formats"
        case preserveAlpha = "preserve_alpha"
        case preserveColorSpace = "preserve_color_space"
        case allowResizing = "allow_resizing"
        case metadataPolicy = "metadata_policy"
        case timeBudgetSeconds = "time_budget_seconds"
        case priority
    }
}

/// Explanation of a single violated hard constraint when constraints are mutually infeasible.
public struct ConstraintViolation: Equatable, Sendable, Codable {
    public let constraint: String
    public let required: String
    public let bestAchieved: String
    public let explanation: String

    enum CodingKeys: String, CodingKey {
        case constraint
        case required
        case bestAchieved = "best_achieved"
        case explanation
    }
}

/// Machine-readable summary of one evaluated candidate in the optimization search space.
public struct OptimizationCandidateSummary: Equatable, Sendable, Codable, Identifiable {
    public let id: String
    public let format: String
    public let bytes: Int
    public let formattedSize: String
    public let width: Int
    public let height: Int
    public let ssim: Double
    public let weightedSSIM: Double?
    public let psnrDb: Double?
    public let isMathematicalLossless: Bool
    public let fidelityClassification: FidelityClassification
    public let strategy: String
    public let satisfiesAllHardConstraints: Bool
    public let violatedConstraints: [String]
    public var isParetoOptimal: Bool
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case id, format, bytes
        case formattedSize = "formatted_size"
        case width, height, ssim
        case weightedSSIM = "weighted_ssim"
        case psnrDb = "psnr_db"
        case isMathematicalLossless = "is_mathematical_lossless"
        case fidelityClassification = "fidelity_classification"
        case strategy
        case satisfiesAllHardConstraints = "satisfies_all_hard_constraints"
        case violatedConstraints = "violated_constraints"
        case isParetoOptimal = "is_pareto_optimal"
        case elapsedMs = "elapsed_ms"
    }
}

/// Actionable compromise option surfaced when hard constraints cannot all be satisfied simultaneously.
public struct CompromiseSuggestion: Equatable, Sendable, Codable {
    public let candidateId: String
    public let relaxedConstraint: String
    public let summary: String
    public let format: String
    public let bytes: Int
    public let width: Int
    public let height: Int
    public let ssim: Double

    enum CodingKeys: String, CodingKey {
        case candidateId = "candidate_id"
        case relaxedConstraint = "relaxed_constraint"
        case summary, format, bytes, width, height, ssim
    }
}

/// Evaluated candidate holding raw encoded bytes + metrics.
public struct OptimizationCandidate: Sendable {
    public let data: Data
    public let format: ImageFormat
    public let summary: OptimizationCandidateSummary
}

/// Feasibility status returned by `SmartOptimizer`.
public enum OptimizationStatus: String, Sendable, Codable {
    case feasible
    case infeasible
}

/// Complete output of `SmartOptimizer.optimize(...)`.
public struct OptimizationResult: Sendable {
    public let status: OptimizationStatus
    /// Chosen winning candidate when `status == .feasible`; ALWAYS `nil` when `status == .infeasible`.
    public let selected: OptimizationCandidate?
    /// Best closest trade-off candidate (only populated as reference when `status == .infeasible`, never silently written as feasible).
    public let bestCompromise: OptimizationCandidate?
    /// Non-dominated Pareto front across (smaller bytes, higher quality, larger resolution).
    public let paretoFront: [OptimizationCandidate]
    /// All evaluated candidates sorted by score.
    public let allCandidates: [OptimizationCandidate]
    /// Hard constraint violations when `status == .infeasible`.
    public let violations: [ConstraintViolation]
    /// Concrete trade-off suggestions when `status == .infeasible`.
    public let compromiseSuggestions: [CompromiseSuggestion]
    /// Provenance advisories (e.g. C2PA invalidation notice).
    public let provenanceWarnings: [String]
    public let elapsedSeconds: Double
}

/// Multi-objective constraint-driven optimizer exploring formats, quality levels,
/// palette sizes, and legal resolution scales with Pareto frontier evaluation.
public struct SmartOptimizer: Sendable {
    public init() {}

    public func optimize(
        loaded: LoadedImage,
        constraints: OptimizationConstraints,
        spatialWeights: [Double]? = nil,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) throws -> OptimizationResult {
        let start = CFAbsoluteTimeGetCurrent()
        let deadline: CFAbsoluteTime? = constraints.timeBudgetSeconds.map { start + max(0.25, $0) }
        func isOverBudget() -> Bool {
            if let deadline { return CFAbsoluteTimeGetCurrent() >= deadline }
            return false
        }

        // Pre-flight static contradiction checks
        if let minW = constraints.minWidth, let exactW = constraints.exactWidth, exactW < minW {
            return makeStaticInfeasible(
                constraint: "resolution",
                required: L("exact_width={0} 与 min_width={1}", exactW, minW),
                explanation: L("精确宽度小于最低宽度要求，约束自相矛盾。"),
                start: start
            )
        }
        if let minH = constraints.minHeight, let exactH = constraints.exactHeight, exactH < minH {
            return makeStaticInfeasible(
                constraint: "resolution",
                required: L("exact_height={0} 与 min_height={1}", exactH, minH),
                explanation: L("精确高度小于最低高度要求，约束自相矛盾。"),
                start: start
            )
        }

        let sourceHasAlpha = loaded.info.hasEffectiveAlpha
        let candidateFormats = resolveCandidateFormats(loaded: loaded, constraints: constraints)

        if candidateFormats.isEmpty {
            return makeStaticInfeasible(
                constraint: "format_alpha_compatibility",
                required: L("preserve_alpha=true 且 allowed_formats={0}", constraints.allowedFormats?.map(\.rawValue).joined(separator: ",") ?? "auto"),
                explanation: L("原图包含有效透明通道且要求保留透明通道，但所允许的输出格式均不支持 Alpha（如 JPEG/BMP）。"),
                start: start
            )
        }

        let filteredProps = MetadataProcessor.filterImageIOProperties(loaded.originalProperties, policy: constraints.metadataPolicy)
        let filteredPNGChunks = MetadataProcessor.filterPNGTextChunks(loaded.pngTextChunks, policy: constraints.metadataPolicy)
        let isSRGB = (loaded.colorSpace.name as String?) == (CGColorSpace.sRGB as String)

        // Determine base working canvas if exactWidth / exactHeight is requested
        let baseWork: (cgImage: CGImage, rgba: [UInt8], width: Int, height: Int, resizedFromOrig: Bool)
        if let ew = constraints.exactWidth, let eh = constraints.exactHeight,
           (ew != loaded.info.width || eh != loaded.info.height) {
            guard let scaled = ImageResizer.resize(
                rgbaPixels: loaded.rgbaPixels,
                srcWidth: loaded.info.width,
                srcHeight: loaded.info.height,
                dstWidth: ew,
                dstHeight: eh,
                colorSpace: loaded.colorSpace,
                hasAlpha: sourceHasAlpha
            ) else {
                throw CompressionError.encodingFailed
            }
            baseWork = (scaled.cgImage, scaled.rgbaPixels, ew, eh, true)
        } else if let ew = constraints.exactWidth, ew != loaded.info.width {
            let eh = max(1, Int((Double(loaded.info.height) * Double(ew) / Double(max(1, loaded.info.width))).rounded()))
            guard let scaled = ImageResizer.resize(
                rgbaPixels: loaded.rgbaPixels,
                srcWidth: loaded.info.width,
                srcHeight: loaded.info.height,
                dstWidth: ew,
                dstHeight: eh,
                colorSpace: loaded.colorSpace,
                hasAlpha: sourceHasAlpha
            ) else {
                throw CompressionError.encodingFailed
            }
            baseWork = (scaled.cgImage, scaled.rgbaPixels, ew, eh, true)
        } else if let eh = constraints.exactHeight, eh != loaded.info.height {
            let ew = max(1, Int((Double(loaded.info.width) * Double(eh) / Double(max(1, loaded.info.height))).rounded()))
            guard let scaled = ImageResizer.resize(
                rgbaPixels: loaded.rgbaPixels,
                srcWidth: loaded.info.width,
                srcHeight: loaded.info.height,
                dstWidth: ew,
                dstHeight: eh,
                colorSpace: loaded.colorSpace,
                hasAlpha: sourceHasAlpha
            ) else {
                throw CompressionError.encodingFailed
            }
            baseWork = (scaled.cgImage, scaled.rgbaPixels, ew, eh, true)
        } else {
            baseWork = (loaded.cgImage, loaded.rgbaPixels, loaded.info.width, loaded.info.height, false)
        }

        // Check if base resolution itself already violates minWidth/minHeight
        if let minW = constraints.minWidth, baseWork.width < minW {
            return makeStaticInfeasible(
                constraint: "min_width",
                required: ">= \(minW)px",
                explanation: L("输入图像宽度 {0}px 已低于最低宽度约束 {1}px。", baseWork.width, minW),
                start: start
            )
        }
        if let minH = constraints.minHeight, baseWork.height < minH {
            return makeStaticInfeasible(
                constraint: "min_height",
                required: ">= \(minH)px",
                explanation: L("输入图像高度 {0}px 已低于最低高度约束 {1}px。", baseWork.height, minH),
                start: start
            )
        }

        var rawCandidates: [(data: Data, format: ImageFormat, width: Int, height: Int, strategy: String, lossless: Bool, elapsedMs: Int)] = []
        var candidateSeq = 0

        func addCandidate(data: Data, format: ImageFormat, w: Int, h: Int, strategy: String, lossless: Bool, t0: CFAbsoluteTime) {
            let ms = Int(((CFAbsoluteTimeGetCurrent() - t0) * 1000.0).rounded())
            rawCandidates.append((data, format, w, h, strategy, lossless, ms))
        }

        // 1. Evaluate each allowed format at full resolution first
        let totalFormats = Double(max(1, candidateFormats.count))
        for (idx, fmt) in candidateFormats.enumerated() {
            if Task.isCancelled { throw CompressionError.cancelled }
            if idx > 0 && isOverBudget() { break }
            onProgress?(0.1 + 0.55 * (Double(idx) / totalFormats), L("正在求解 {0} 候选方案…", fmt.displayName))

            // 1a. Lossless baseline when unmodified
            if !baseWork.resizedFromOrig && !loaded.originalData.isEmpty {
                let t0 = CFAbsoluteTimeGetCurrent()
                if fmt == loaded.info.format {
                    if fmt == .jpeg && constraints.metadataPolicy != .keepAll,
                       constraints.metadataPolicy == .stripAll || !loaded.info.hasProvenanceMetadata,
                       let stripped = JPEGLosslessStripper.stripMetadata(from: loaded.originalData, orientation: loaded.info.orientation) {
                        addCandidate(data: stripped, format: .jpeg, w: baseWork.width, h: baseWork.height, strategy: L("JPEG 零重编码元信息剥离"), lossless: true, t0: t0)
                    } else if constraints.metadataPolicy.permitsOriginal(loaded) {
                        addCandidate(data: loaded.originalData, format: fmt, w: baseWork.width, h: baseWork.height, strategy: L("保留原文件（数学无损）"), lossless: true, t0: t0)
                    }
                }
                if fmt == .png {
                    let tPng = CFAbsoluteTimeGetCurrent()
                    if let losslessPNG = PNGEncoder.encodeLossless(
                        rgbaPixels: baseWork.rgba,
                        width: baseWork.width,
                        height: baseWork.height,
                        hasEffectiveAlpha: sourceHasAlpha,
                        isGrayscale: loaded.info.isGrayscale,
                        exactPalette: loaded.exactPalette,
                        iccProfileData: loaded.iccProfileData,
                        isSRGB: isSRGB,
                        preservedTextChunks: filteredPNGChunks
                    ) {
                        addCandidate(data: losslessPNG, format: .png, w: baseWork.width, h: baseWork.height, strategy: L("PNG Zlib-9 数学无损"), lossless: true, t0: tPng)
                    }
                }
            }

            // 1b. Format-specific quality / palette sweep at full resolution
            if fmt.supportsLossyQuality {
                let qualities: [Double] = (fmt == .avif)
                    ? [0.92, 0.80, 0.65, 0.48]
                    : [0.95, 0.88, 0.78, 0.65, 0.50, 0.35]

                for q in qualities {
                    if Task.isCancelled { throw CompressionError.cancelled }
                    if isOverBudget() && !rawCandidates.isEmpty { break }
                    let t0 = CFAbsoluteTimeGetCurrent()
                    if let d = ImageIOEncoder.encode(
                        cgImage: baseWork.cgImage,
                        format: fmt,
                        quality: q,
                        hasEffectiveAlpha: sourceHasAlpha,
                        preservedProperties: filteredProps
                    ) {
                        addCandidate(
                            data: d, format: fmt, w: baseWork.width, h: baseWork.height,
                            strategy: String(format: L("%@ 品质 %.0f%%"), fmt.displayName, q * 100),
                            lossless: false, t0: t0
                        )
                    }
                }

                // If maxBytes specified, also binary-search the exact tightest quality hitting maxBytes!
                if let maxBytes = constraints.maxBytes, !isOverBudget() {
                    let t0 = CFAbsoluteTimeGetCurrent()
                    var lo = 0.08
                    var hi = 0.98
                    var bestFit: (Data, Double)? = nil
                    for _ in 0..<(fmt == .avif ? 6 : 8) {
                        if Task.isCancelled { throw CompressionError.cancelled }
                        if isOverBudget() { break }
                        let mid = (lo + hi) * 0.5
                        if let d = ImageIOEncoder.encode(
                            cgImage: baseWork.cgImage,
                            format: fmt,
                            quality: mid,
                            hasEffectiveAlpha: sourceHasAlpha,
                            preservedProperties: filteredProps
                        ) {
                            if d.count <= maxBytes {
                                bestFit = (d, mid)
                                lo = mid
                            } else {
                                hi = mid
                            }
                        } else {
                            hi = mid
                        }
                    }
                    if let (bestData, bestQ) = bestFit {
                        addCandidate(
                            data: bestData, format: fmt, w: baseWork.width, h: baseWork.height,
                            strategy: String(format: L("%@ 二分最优品质 %.1f%%"), fmt.displayName, bestQ * 100),
                            lossless: false, t0: t0
                        )
                    }
                }
            } else if fmt == .png {
                // Palette quantization sweep for PNG (256, 128, 64 colors)
                let colorSteps: [(Int, Double)] = constraints.priority == .textAndEdges
                    ? [(256, 0.25), (128, 0.15), (64, 0.0)]
                    : [(256, 0.50), (128, 0.35), (64, 0.0)]
                for (colors, dither) in colorSteps {
                    if Task.isCancelled { throw CompressionError.cancelled }
                    if isOverBudget() && !rawCandidates.isEmpty { break }
                    let t0 = CFAbsoluteTimeGetCurrent()
                    let q = ColorQuantizer.quantize(
                        rgbaPixels: baseWork.rgba,
                        width: baseWork.width,
                        height: baseWork.height,
                        maxColors: colors,
                        hasAlpha: sourceHasAlpha,
                        ditherStrength: dither
                    )
                    if let d = PNGEncoder.encodeIndexed(
                        indices: q.indices,
                        palette: q.palette,
                        width: baseWork.width,
                        height: baseWork.height,
                        iccProfileData: loaded.iccProfileData,
                        isSRGB: isSRGB,
                        preservedTextChunks: filteredPNGChunks
                    ) {
                        addCandidate(
                            data: d, format: .png, w: baseWork.width, h: baseWork.height,
                            strategy: L("PNG {0} 色调色板", colors),
                            lossless: false, t0: t0
                        )
                    }
                }
            }
        }

        // 2. Legal resolution downscaling search (ONLY when allowResizing && exact dimensions not locked && minWidth/minHeight permit)
        let canScaleDown = constraints.allowResizing
            && constraints.exactWidth == nil
            && constraints.exactHeight == nil
            && constraints.maxBytes != nil

        if canScaleDown && !isOverBudget() {
            onProgress?(0.72, L("正在评估合法分辨率缩放候选…"))
            let minScaleW = constraints.minWidth.map { Double($0) / Double(max(1, baseWork.width)) } ?? 0.25
            let minScaleH = constraints.minHeight.map { Double($0) / Double(max(1, baseWork.height)) } ?? 0.25
            let minLegalScale = max(0.20, max(minScaleW, minScaleH))

            let probeScales = [0.85, 0.72, 0.58, 0.45].filter { $0 >= minLegalScale - 0.001 }
            let scaleFormats = Array(candidateFormats.prefix(2))

            for scale in probeScales {
                if Task.isCancelled { throw CompressionError.cancelled }
                if isOverBudget() { break }
                let nw = max(constraints.minWidth ?? 16, Int((Double(baseWork.width) * scale).rounded()))
                let nh = max(constraints.minHeight ?? 16, Int((Double(baseWork.height) * scale).rounded()))
                if nw >= baseWork.width && nh >= baseWork.height { continue }
                guard let resized = ImageResizer.resize(
                    rgbaPixels: baseWork.rgba,
                    srcWidth: baseWork.width,
                    srcHeight: baseWork.height,
                    dstWidth: nw,
                    dstHeight: nh,
                    colorSpace: loaded.colorSpace,
                    hasAlpha: sourceHasAlpha
                ) else { continue }

                for fmt in scaleFormats {
                    if isOverBudget() { break }
                    let t0 = CFAbsoluteTimeGetCurrent()
                    if fmt.supportsLossyQuality {
                        let q = fmt == .jpeg ? 0.84 : 0.78
                        if let d = ImageIOEncoder.encode(
                            cgImage: resized.cgImage,
                            format: fmt,
                            quality: q,
                            hasEffectiveAlpha: sourceHasAlpha,
                            preservedProperties: filteredProps
                        ) {
                            addCandidate(
                                data: d, format: fmt, w: nw, h: nh,
                                strategy: String(format: L("%@ 缩放 %.0f%% + 品质 %.0f%%"), fmt.displayName, scale * 100, q * 100),
                                lossless: false, t0: t0
                            )
                        }
                    } else if fmt == .png {
                        let quant = ColorQuantizer.quantize(
                            rgbaPixels: resized.rgbaPixels,
                            width: nw,
                            height: nh,
                            maxColors: 256,
                            hasAlpha: sourceHasAlpha,
                            ditherStrength: 0.35
                        )
                        if let d = PNGEncoder.encodeIndexed(
                            indices: quant.indices,
                            palette: quant.palette,
                            width: nw,
                            height: nh,
                            iccProfileData: loaded.iccProfileData,
                            isSRGB: isSRGB,
                            preservedTextChunks: filteredPNGChunks
                        ) {
                            addCandidate(
                                data: d, format: .png, w: nw, h: nh,
                                strategy: String(format: L("PNG 缩放 %.0f%% + 256 色"), scale * 100),
                                lossless: false, t0: t0
                            )
                        }
                    }
                }
            }
        }

        // 3. Evaluate quality metrics & validate ALL hard constraints for every candidate
        onProgress?(0.85, L("正在计算质量指标与 Pareto 前沿…"))
        var evaluated: [OptimizationCandidate] = []
        evaluated.reserveCapacity(rawCandidates.count)

        for raw in rawCandidates {
            if Task.isCancelled { throw CompressionError.cancelled }
            candidateSeq += 1
            let cid = "cand_\(candidateSeq)"

            let ssim: Double
            let weightedSSIM: Double?
            let psnrDb: Double?
            let classification: FidelityClassification
            let isMathLossless = raw.lossless && raw.width == loaded.info.width && raw.height == loaded.info.height
                && (raw.data == loaded.originalData || QualityMetrics.evaluate(original: loaded, compressedData: raw.data).isPixelLossless)
            // A putatively lossless candidate must survive a decoded pixel comparison.
            if raw.lossless && !isMathLossless { continue }

            if isMathLossless {
                ssim = 1.0
                weightedSSIM = spatialWeights != nil ? 1.0 : nil
                psnrDb = nil
                classification = .mathematicalLossless
            } else if let weights = spatialWeights {
                let wRes = QualityLab.evaluateWeightedSSIM(
                    reference: loaded,
                    candidateData: raw.data,
                    spatialWeights: weights,
                    maxEvalLongEdge: 512
                )
                ssim = wRes.ssim
                weightedSSIM = wRes.weightedSSIM
                psnrDb = wRes.psnr.isFinite ? (wRes.psnr * 100).rounded() / 100 : nil
                classification = (raw.width == loaded.info.width && raw.height == loaded.info.height && ssim >= 0.985)
                    ? .visuallyNearLossless
                    : (ssim >= 0.95 ? .highFidelity : .lossy)
            } else {
                let rep = QualityMetrics.evaluate(original: loaded, compressedData: raw.data)
                ssim = rep.ssim
                weightedSSIM = nil
                psnrDb = rep.psnr.isFinite ? (rep.psnr * 100).rounded() / 100 : nil
                classification = (raw.width == loaded.info.width && raw.height == loaded.info.height && ssim >= 0.985)
                    ? .visuallyNearLossless
                    : (ssim >= 0.95 ? .highFidelity : .lossy)
            }

            // Hard constraint checks
            var violated: [String] = []
            if let maxB = constraints.maxBytes, raw.data.count > maxB {
                violated.append("max_bytes")
            }
            if let minW = constraints.minWidth, raw.width < minW {
                violated.append("min_width")
            }
            if let minH = constraints.minHeight, raw.height < minH {
                violated.append("min_height")
            }
            if let exW = constraints.exactWidth, raw.width != exW {
                violated.append("exact_width")
            }
            if let exH = constraints.exactHeight, raw.height != exH {
                violated.append("exact_height")
            }
            let effectiveQ = weightedSSIM ?? ssim
            if let minS = constraints.minSSIM, effectiveQ < minS {
                violated.append("min_ssim")
            }
            if let minP = constraints.minPSNR, let actualP = psnrDb, actualP < minP {
                violated.append("min_psnr")
            }
            if constraints.preserveAlpha && sourceHasAlpha && !raw.format.supportsAlpha {
                violated.append("preserve_alpha")
            }

            let summary = OptimizationCandidateSummary(
                id: cid,
                format: raw.format.rawValue,
                bytes: raw.data.count,
                formattedSize: ByteSizeParser.format(raw.data.count),
                width: raw.width,
                height: raw.height,
                ssim: (ssim * 10_000).rounded() / 10_000,
                weightedSSIM: weightedSSIM.map { ($0 * 10_000).rounded() / 10_000 },
                psnrDb: psnrDb,
                isMathematicalLossless: isMathLossless,
                fidelityClassification: classification,
                strategy: raw.strategy,
                satisfiesAllHardConstraints: violated.isEmpty,
                violatedConstraints: violated,
                isParetoOptimal: false,
                elapsedMs: raw.elapsedMs
            )
            evaluated.append(OptimizationCandidate(data: raw.data, format: raw.format, summary: summary))
        }

        // 4. Mark true Pareto non-dominated frontier across (min bytes, max quality, max pixelArea)
        let paretoIndices = computeParetoFrontIndices(evaluated)
        for idx in paretoIndices {
            var s = evaluated[idx].summary
            s.isParetoOptimal = true
            evaluated[idx] = OptimizationCandidate(data: evaluated[idx].data, format: evaluated[idx].format, summary: s)
        }
        let paretoFront = paretoIndices
            .map { evaluated[$0] }
            .sorted { $0.summary.bytes < $1.summary.bytes }

        // 5. Select winning feasible candidate OR construct honest infeasible diagnostics
        let feasible = evaluated.filter { $0.summary.satisfiesAllHardConstraints }
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        var provenanceWarnings: [String] = []
        if loaded.info.hasC2PA {
            provenanceWarnings.append(L("原图包含 C2PA 来源凭证；除数学原样保留外，任何重新编码或缩放都会使旧密码学签名失效。"))
        }

        onProgress?(1.0, feasible.isEmpty ? L("约束无法同时满足，已生成冲突诊断") : L("多目标优化求解完成"))

        if !feasible.isEmpty {
            let winner = pickPreferredCandidate(
                feasible,
                priority: constraints.priority,
                originalFormat: loaded.info.format,
                originalPixels: loaded.info.width * loaded.info.height
            )
            return OptimizationResult(
                status: .feasible,
                selected: winner,
                bestCompromise: nil,
                paretoFront: paretoFront,
                allCandidates: evaluated.sorted { scoreCandidate($0, priority: constraints.priority, originalFormat: loaded.info.format, originalPixels: loaded.info.width * loaded.info.height) > scoreCandidate($1, priority: constraints.priority, originalFormat: loaded.info.format, originalPixels: loaded.info.width * loaded.info.height) },
                violations: [],
                compromiseSuggestions: [],
                provenanceWarnings: winner.summary.isMathematicalLossless ? [] : provenanceWarnings,
                elapsedSeconds: elapsed
            )
        } else {
            let (violations, suggestions, closest) = diagnoseInfeasibility(
                evaluated: evaluated,
                constraints: constraints
            )
            return OptimizationResult(
                status: .infeasible,
                selected: nil,
                bestCompromise: closest,
                paretoFront: paretoFront,
                allCandidates: evaluated.sorted { $0.summary.bytes < $1.summary.bytes },
                violations: violations,
                compromiseSuggestions: suggestions,
                provenanceWarnings: provenanceWarnings,
                elapsedSeconds: elapsed
            )
        }
    }

    // MARK: - Helpers

    private func resolveCandidateFormats(loaded: LoadedImage, constraints: OptimizationConstraints) -> [ImageFormat] {
        let baseList: [ImageFormat]
        if let explicit = constraints.allowedFormats, !explicit.isEmpty {
            baseList = explicit.filter(\.canCompressNatively)
        } else if loaded.info.hasEffectiveAlpha && constraints.preserveAlpha {
            baseList = [.png, .heic, .avif]
        } else {
            var auto: [ImageFormat] = [.heic, .jpeg, .png]
            if loaded.info.format.canCompressNatively && !auto.contains(loaded.info.format) {
                auto.insert(loaded.info.format, at: 0)
            }
            baseList = auto
        }

        if loaded.info.hasEffectiveAlpha && constraints.preserveAlpha {
            return baseList.filter(\.supportsAlpha)
        }
        return baseList
    }

    /// True 3-objective Pareto non-dominated set:
    /// Objective 1: minimize `bytes`
    /// Objective 2: maximize `effectiveQuality` (`weightedSSIM ?? ssim`)
    /// Objective 3: maximize `pixelArea` (`width * height`)
    private func computeParetoFrontIndices(_ candidates: [OptimizationCandidate]) -> [Int] {
        var front: [Int] = []
        for i in candidates.indices {
            let ci = candidates[i].summary
            let qi = ci.weightedSSIM ?? ci.ssim
            let ai = ci.width * ci.height

            var dominated = false
            for j in candidates.indices where i != j {
                let cj = candidates[j].summary
                let qj = cj.weightedSSIM ?? cj.ssim
                let aj = cj.width * cj.height

                let noWorse = cj.bytes <= ci.bytes && qj >= qi - 1e-6 && aj >= ai
                let strictlyBetter = cj.bytes < ci.bytes || qj > qi + 1e-4 || aj > ai
                if noWorse && strictlyBetter {
                    dominated = true
                    break
                }
            }
            if !dominated {
                front.append(i)
            }
        }
        return front
    }

    private func pickPreferredCandidate(
        _ feasible: [OptimizationCandidate],
        priority: OptimizationPriority,
        originalFormat: ImageFormat,
        originalPixels: Int
    ) -> OptimizationCandidate {
        feasible.max { lhs, rhs in
            scoreCandidate(lhs, priority: priority, originalFormat: originalFormat, originalPixels: originalPixels)
                < scoreCandidate(rhs, priority: priority, originalFormat: originalFormat, originalPixels: originalPixels)
        }!
    }

    private func scoreCandidate(
        _ cand: OptimizationCandidate,
        priority: OptimizationPriority,
        originalFormat: ImageFormat,
        originalPixels: Int
    ) -> Double {
        let s = cand.summary
        let q = s.weightedSSIM ?? s.ssim
        let areaRatio = Double(s.width * s.height) / Double(max(1, originalPixels))
        let sizeTerm = -log10(Double(max(1024, s.bytes))) * 0.04
        let formatBonus = (cand.format == originalFormat) ? 0.005 : 0.0
        let losslessBonus = s.isMathematicalLossless ? 0.08 : 0.0

        switch priority {
        case .maxQuality:
            return q * 2.0 + areaRatio * 0.25 + losslessBonus + formatBonus + sizeTerm * 0.1
        case .minSize:
            return -Double(s.bytes) / 1_000_000.0 + q * 0.15
        case .preserveResolution:
            return areaRatio * 1.5 + q * 1.2 + losslessBonus + formatBonus + sizeTerm * 0.2
        case .textAndEdges:
            let weighted = s.weightedSSIM ?? s.ssim
            return weighted * 2.4 + areaRatio * 0.6 + losslessBonus + formatBonus
        case .balanced:
            return q * 1.4 + areaRatio * 0.45 + sizeTerm + losslessBonus + formatBonus
        }
    }

    private func diagnoseInfeasibility(
        evaluated: [OptimizationCandidate],
        constraints: OptimizationConstraints
    ) -> ([ConstraintViolation], [CompromiseSuggestion], OptimizationCandidate?) {
        var violations: [ConstraintViolation] = []
        var suggestions: [CompromiseSuggestion] = []

        let smallest = evaluated.min(by: { $0.summary.bytes < $1.summary.bytes })
        let highestQuality = evaluated.max(by: { ($0.summary.weightedSSIM ?? $0.summary.ssim) < ($1.summary.weightedSSIM ?? $1.summary.ssim) })

        if let maxB = constraints.maxBytes {
            let meetingQuality = evaluated.filter { cand in
                let q = cand.summary.weightedSSIM ?? cand.summary.ssim
                let okS = constraints.minSSIM.map { q >= $0 } ?? true
                let okP = constraints.minPSNR.map { (cand.summary.psnrDb ?? 999) >= $0 } ?? true
                return okS && okP
            }
            if let smallestMeetingQ = meetingQuality.min(by: { $0.summary.bytes < $1.summary.bytes }) {
                violations.append(ConstraintViolation(
                    constraint: "max_bytes",
                    required: "<= \(ByteSizeParser.format(maxB))",
                    bestAchieved: ByteSizeParser.format(smallestMeetingQ.summary.bytes),
                    explanation: L("在满足画质与分辨率硬约束的前提下，最小可达体积为 {0}，超过上限 {1}。", ByteSizeParser.format(smallestMeetingQ.summary.bytes), ByteSizeParser.format(maxB))
                ))
                suggestions.append(CompromiseSuggestion(
                    candidateId: smallestMeetingQ.summary.id,
                    relaxedConstraint: "max_bytes",
                    summary: L("放宽体积上限至 {0}（{1}, SSIM {2}）", ByteSizeParser.format(smallestMeetingQ.summary.bytes), smallestMeetingQ.format.displayName, String(format: "%.4f", smallestMeetingQ.summary.ssim)),
                    format: smallestMeetingQ.summary.format,
                    bytes: smallestMeetingQ.summary.bytes,
                    width: smallestMeetingQ.summary.width,
                    height: smallestMeetingQ.summary.height,
                    ssim: smallestMeetingQ.summary.ssim
                ))
            } else if let s = smallest {
                violations.append(ConstraintViolation(
                    constraint: "max_bytes",
                    required: "<= \(ByteSizeParser.format(maxB))",
                    bestAchieved: ByteSizeParser.format(s.summary.bytes),
                    explanation: L("在允许的格式与分辨率范围内，最小体积仍为 {0}。", ByteSizeParser.format(s.summary.bytes))
                ))
            }
        }

        if let minS = constraints.minSSIM {
            let meetingSize = evaluated.filter { cand in
                constraints.maxBytes.map { cand.summary.bytes <= $0 } ?? true
            }
            if let bestInSize = meetingSize.max(by: { ($0.summary.weightedSSIM ?? $0.summary.ssim) < ($1.summary.weightedSSIM ?? $1.summary.ssim) }) {
                let achieved = bestInSize.summary.weightedSSIM ?? bestInSize.summary.ssim
                violations.append(ConstraintViolation(
                    constraint: "min_ssim",
                    required: String(format: ">= %.4f", minS),
                    bestAchieved: String(format: "%.4f", achieved),
                    explanation: L("在满足体积上限的前提下，最高可达 SSIM 为 {0}，低于要求的 {1}。", String(format: "%.4f", achieved), String(format: "%.4f", minS))
                ))
                suggestions.append(CompromiseSuggestion(
                    candidateId: bestInSize.summary.id,
                    relaxedConstraint: "min_ssim",
                    summary: L("接受 SSIM {0} 以严格满足体积上限（{1}, {2}）", String(format: "%.4f", achieved), bestInSize.format.displayName, ByteSizeParser.format(bestInSize.summary.bytes)),
                    format: bestInSize.summary.format,
                    bytes: bestInSize.summary.bytes,
                    width: bestInSize.summary.width,
                    height: bestInSize.summary.height,
                    ssim: bestInSize.summary.ssim
                ))
            } else if let hq = highestQuality {
                violations.append(ConstraintViolation(
                    constraint: "min_ssim",
                    required: String(format: ">= %.4f", minS),
                    bestAchieved: String(format: "%.4f", hq.summary.ssim),
                    explanation: L("所有候选方案中最高 SSIM 为 {0}。", String(format: "%.4f", hq.summary.ssim))
                ))
            }
        }

        if let minP = constraints.minPSNR {
            let meetingSize = evaluated.filter { cand in
                constraints.maxBytes.map { cand.summary.bytes <= $0 } ?? true
            }
            if let bestP = meetingSize.max(by: { ($0.summary.psnrDb ?? 999) < ($1.summary.psnrDb ?? 999) }),
               let achieved = bestP.summary.psnrDb, achieved < minP {
                violations.append(ConstraintViolation(
                    constraint: "min_psnr",
                    required: String(format: ">= %.1f dB", minP),
                    bestAchieved: String(format: "%.1f dB", achieved),
                    explanation: L("在体积约束内最高可达 PSNR 为 {0} dB，低于要求的 {1} dB。", String(format: "%.1f", achieved), String(format: "%.1f", minP))
                ))
            }
        }

        let closest = evaluated.min { lhs, rhs in
            let lv = lhs.summary.violatedConstraints.count
            let rv = rhs.summary.violatedConstraints.count
            if lv != rv { return lv < rv }
            return lhs.summary.bytes < rhs.summary.bytes
        }

        return (violations, suggestions, closest)
    }

    private func makeStaticInfeasible(
        constraint: String,
        required: String,
        explanation: String,
        start: CFAbsoluteTime
    ) -> OptimizationResult {
        OptimizationResult(
            status: .infeasible,
            selected: nil,
            bestCompromise: nil,
            paretoFront: [],
            allCandidates: [],
            violations: [
                ConstraintViolation(
                    constraint: constraint,
                    required: required,
                    bestAchieved: "N/A",
                    explanation: explanation
                )
            ],
            compromiseSuggestions: [],
            provenanceWarnings: [],
            elapsedSeconds: CFAbsoluteTimeGetCurrent() - start
        )
    }
}
