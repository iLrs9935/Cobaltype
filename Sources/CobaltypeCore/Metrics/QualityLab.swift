import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Explicit resolution alignment policy when comparing two images of potentially different dimensions.
/// Cobaltype never silently compares mismatched resolutions without stating the exact alignment baseline.
public enum ResolutionAlignmentMode: String, CaseIterable, Sendable, Codable, Identifiable {
    /// Require identical pixel dimensions; return an explicit resolution mismatch error otherwise.
    case strictExactOnly = "strict_exact"
    /// Upscale candidate image to reference dimensions via Lanczos before pixel comparison.
    case upscaleCandidateToReference = "upscale_candidate"
    /// Downscale reference image to candidate dimensions via Lanczos before pixel comparison.
    case downscaleReferenceToCandidate = "downscale_reference"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .strictExactOnly: return L("严格同分辨率")
        case .upscaleCandidateToReference: return L("对齐至原图分辨率")
        case .downscaleReferenceToCandidate: return L("对齐至输出分辨率")
        }
    }

    public static func parse(_ raw: String) -> ResolutionAlignmentMode? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "strict", "strict_exact", "exact":
            return .strictExactOnly
        case "upscale_candidate", "reference", "to_reference":
            return .upscaleCandidateToReference
        case "downscale_reference", "candidate", "to_candidate":
            return .downscaleReferenceToCandidate
        default:
            return nil
        }
    }
}

/// Strict engineering classification of image fidelity.
/// High SSIM is NEVER misclassified as `mathematicalLossless`.
public enum FidelityClassification: String, Sendable, Codable {
    /// Identical resolution and bit-exact pixel equality across active channels.
    case mathematicalLossless = "mathematical_lossless"
    /// Same resolution with imperceptible perceptual difference (SSIM >= 0.985, strong edge retention).
    case visuallyNearLossless = "visually_near_lossless"
    /// High visual fidelity (SSIM >= 0.95) with minor measurable loss.
    case highFidelity = "high_fidelity"
    /// Measurable lossy compression or spatial downscaling.
    case lossy = "lossy"

    public var displayName: String {
        switch self {
        case .mathematicalLossless: return L("数学无损 (Bit-Exact)")
        case .visuallyNearLossless: return L("视觉近无损")
        case .highFidelity: return L("高保真有损")
        case .lossy: return L("有损处理")
        }
    }
}

/// Worst local distortion block detected during Quality Lab inspection.
public struct LocalDistortionHotspot: Equatable, Sendable, Codable {
    public let x: Int
    public let y: Int
    public let width: Int
    public let height: Int
    public let meanAbsError: Double
    public let peakAbsError: Int

    enum CodingKeys: String, CodingKey {
        case x, y, width, height
        case meanAbsError = "mean_abs_error"
        case peakAbsError = "peak_abs_error"
    }
}

/// OCR text legibility & retention comparison between reference and candidate images.
public struct OCRQualityMetrics: Equatable, Sendable, Codable {
    public let referenceTextRegions: Int
    public let candidateTextRegions: Int
    public let referenceCharCount: Int
    public let candidateCharCount: Int
    /// Normalized character similarity in `[0, 1]` (1.0 = identical recognized text).
    public let characterRetentionRatio: Double
    /// Sobel edge sharpness retention measured specifically inside reference text bounding boxes.
    public let textRegionSharpnessRetention: Double?

    enum CodingKeys: String, CodingKey {
        case referenceTextRegions = "reference_text_regions"
        case candidateTextRegions = "candidate_text_regions"
        case referenceCharCount = "reference_char_count"
        case candidateCharCount = "candidate_char_count"
        case characterRetentionRatio = "character_retention_ratio"
        case textRegionSharpnessRetention = "text_region_sharpness_retention"
    }
}

/// Custom pass/fail thresholds for automated quality gate auditing.
public struct QualityAuditThresholds: Equatable, Sendable, Codable {
    public var minSSIM: Double?
    public var minPSNR: Double?
    public var maxMSE: Double?
    public var maxBytes: Int?
    public var minEdgeRetention: Double?
    public var maxMeanColorDelta: Double?
    public var maxAlphaDelta: Double?
    public var minOCRRetention: Double?
    public var requireSameResolution: Bool
    public var requirePreserveAlpha: Bool
    public var requirePreserveColorSpace: Bool
    public var requirePreserveWideGamut: Bool

    public init(
        minSSIM: Double? = nil,
        minPSNR: Double? = nil,
        maxMSE: Double? = nil,
        maxBytes: Int? = nil,
        minEdgeRetention: Double? = nil,
        maxMeanColorDelta: Double? = nil,
        maxAlphaDelta: Double? = nil,
        minOCRRetention: Double? = nil,
        requireSameResolution: Bool = false,
        requirePreserveAlpha: Bool = false,
        requirePreserveColorSpace: Bool = false,
        requirePreserveWideGamut: Bool = false
    ) {
        self.minSSIM = minSSIM
        self.minPSNR = minPSNR
        self.maxMSE = maxMSE
        self.maxBytes = maxBytes
        self.minEdgeRetention = minEdgeRetention
        self.maxMeanColorDelta = maxMeanColorDelta
        self.maxAlphaDelta = maxAlphaDelta
        self.minOCRRetention = minOCRRetention
        self.requireSameResolution = requireSameResolution
        self.requirePreserveAlpha = requirePreserveAlpha
        self.requirePreserveColorSpace = requirePreserveColorSpace
        self.requirePreserveWideGamut = requirePreserveWideGamut
    }

    enum CodingKeys: String, CodingKey {
        case minSSIM = "min_ssim"
        case minPSNR = "min_psnr"
        case maxMSE = "max_mse"
        case maxBytes = "max_bytes"
        case minEdgeRetention = "min_edge_retention"
        case maxMeanColorDelta = "max_mean_color_delta"
        case maxAlphaDelta = "max_alpha_delta"
        case minOCRRetention = "min_ocr_retention"
        case requireSameResolution = "require_same_resolution"
        case requirePreserveAlpha = "require_preserve_alpha"
        case requirePreserveColorSpace = "require_preserve_color_space"
        case requirePreserveWideGamut = "require_preserve_wide_gamut"
    }
}

public enum QualityLabError: Error, LocalizedError, Sendable {
    case resolutionMismatch(refWidth: Int, refHeight: Int, candWidth: Int, candHeight: Int)
    case alignmentFailed
    case heatmapRenderFailed

    public var errorDescription: String? {
        switch self {
        case .resolutionMismatch(let rw, let rh, let cw, let ch):
            return L("两张图片分辨率不一致（原图 {0}×{1}，候选图 {2}×{3}）。在严格同分辨率模式下拒绝直接做不可比的像素质量计算；请显式指定 alignment 模式（upscale_candidate 或 downscale_reference）。", rw, rh, cw, ch)
        case .alignmentFailed:
            return L("无法对齐对比图像的分辨率。")
        case .heatmapRenderFailed:
            return L("生成像素差异热力图失败。")
        }
    }
}

/// Complete, explainable Quality Lab comparison and audit report.
public struct QualityComparisonReport: Equatable, Sendable, Codable {
    public let alignmentMode: ResolutionAlignmentMode
    public let alignmentApplied: String
    public let resolutionMatched: Bool
    public let referenceWidth: Int
    public let referenceHeight: Int
    public let candidateWidth: Int
    public let candidateHeight: Int
    public let evaluationWidth: Int
    public let evaluationHeight: Int

    public let referenceBytes: Int
    public let candidateBytes: Int
    public let compressionRatio: Double
    public let savingsPercent: Double

    public let isMathematicalLossless: Bool
    public let fidelityClassification: FidelityClassification
    public let fidelityLabel: String

    public let ssim: Double
    public let weightedSSIM: Double?
    public let psnrDb: Double?
    public let mse: Double
    public let rmse: Double

    public let edgeSharpnessRetention: Double
    public let meanColorDeltaRGB: Double
    public let maxColorDeltaRGB: Int
    public let highDistortionPixelPercent: Double
    public let worstLocalHotspot: LocalDistortionHotspot?

    public let referenceHasAlpha: Bool
    public let candidateHasAlpha: Bool
    public let alphaChanged: Bool
    public let meanAlphaDelta: Double

    public let referenceColorProfile: String?
    public let candidateColorProfile: String?
    public let colorSpaceChanged: Bool
    public let referenceBitsPerComponent: Int
    public let candidateBitsPerComponent: Int
    public let bitDepthChanged: Bool
    public let wideGamutLost: Bool
    public let hdrLost: Bool

    public let ocrMetrics: OCRQualityMetrics?
    public let auditPassed: Bool?
    public let failedChecks: [String]
    public let notes: [String]
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case alignmentMode = "alignment_mode"
        case alignmentApplied = "alignment_applied"
        case resolutionMatched = "resolution_matched"
        case referenceWidth = "reference_width"
        case referenceHeight = "reference_height"
        case candidateWidth = "candidate_width"
        case candidateHeight = "candidate_height"
        case evaluationWidth = "evaluation_width"
        case evaluationHeight = "evaluation_height"
        case referenceBytes = "reference_bytes"
        case candidateBytes = "candidate_bytes"
        case compressionRatio = "compression_ratio"
        case savingsPercent = "savings_percent"
        case isMathematicalLossless = "is_mathematical_lossless"
        case fidelityClassification = "fidelity_classification"
        case fidelityLabel = "fidelity_label"
        case ssim
        case weightedSSIM = "weighted_ssim"
        case psnrDb = "psnr_db"
        case mse
        case rmse
        case edgeSharpnessRetention = "edge_sharpness_retention"
        case meanColorDeltaRGB = "mean_color_delta_rgb"
        case maxColorDeltaRGB = "max_color_delta_rgb"
        case highDistortionPixelPercent = "high_distortion_pixel_percent"
        case worstLocalHotspot = "worst_local_hotspot"
        case referenceHasAlpha = "reference_has_alpha"
        case candidateHasAlpha = "candidate_has_alpha"
        case alphaChanged = "alpha_changed"
        case meanAlphaDelta = "mean_alpha_delta"
        case referenceColorProfile = "reference_color_profile"
        case candidateColorProfile = "candidate_color_profile"
        case colorSpaceChanged = "color_space_changed"
        case referenceBitsPerComponent = "reference_bits_per_component"
        case candidateBitsPerComponent = "candidate_bits_per_component"
        case bitDepthChanged = "bit_depth_changed"
        case wideGamutLost = "wide_gamut_lost"
        case hdrLost = "hdr_lost"
        case ocrMetrics = "ocr_metrics"
        case auditPassed = "audit_passed"
        case failedChecks = "failed_checks"
        case notes
        case elapsedMs = "elapsed_ms"
    }
}

/// Generated pixel difference heatmap output.
public struct DifferenceHeatmapResult: @unchecked Sendable {
    public let cgImage: CGImage
    public let pngData: Data
    public let width: Int
    public let height: Int
    public let gain: Double
    public let maxPixelDelta: Int
    public let meanPixelDelta: Double
}

/// Independent explainable Quality Lab engine supporting exact comparison, pixel difference heatmaps,
/// edge/color/alpha/ICC/HDR audits, weighted region SSIM, and Vision OCR text legibility retention.
public enum QualityLab {

    /// Compare two loaded images with explicit resolution alignment and optional thresholds / OCR audit.
    public static func compare(
        reference: LoadedImage,
        candidate: LoadedImage,
        alignment: ResolutionAlignmentMode = .strictExactOnly,
        thresholds: QualityAuditThresholds? = nil,
        evaluateOCR: Bool = false,
        spatialWeights: [Double]? = nil,
        maxEvaluationLongEdge: Int = 1024
    ) throws -> QualityComparisonReport {
        let start = CFAbsoluteTimeGetCurrent()

        let refW = reference.info.width
        let refH = reference.info.height
        let candW = candidate.info.width
        let candH = candidate.info.height
        let resolutionMatched = (refW == candW && refH == candH)

        if !resolutionMatched && alignment == .strictExactOnly {
            throw QualityLabError.resolutionMismatch(refWidth: refW, refHeight: refH, candWidth: candW, candHeight: candH)
        }

        // Extract candidate pixels into reference color space for fair perceptual comparison
        let candPixelsInRefCS: [UInt8]
        if candidate.colorSpace == reference.colorSpace {
            candPixelsInRefCS = candidate.rgbaPixels
        } else {
            candPixelsInRefCS = try ImageLoader.extractStraightRGBA8(
                from: candidate.cgImage,
                colorSpace: reference.colorSpace
            )
        }

        let hasAlpha = reference.info.hasEffectiveAlpha || candidate.info.hasEffectiveAlpha

        // 1. Check strict mathematical bit-exact equality when dimensions match
        // RGBA8 cannot prove full precision equality for a different HDR or >8-bit file.
        let sameFile = !reference.originalData.isEmpty && reference.originalData == candidate.originalData
        let nativePrecision = reference.info.bitsPerComponent <= 8 && candidate.info.bitsPerComponent <= 8
            && !reference.info.isHDR && !candidate.info.isHDR
        let isBitExact = resolutionMatched && (sameFile || nativePrecision)
            && reference.rgbaPixels == candPixelsInRefCS

        // 2. Align evaluation dimensions explicitly
        let targetBaseW: Int
        let targetBaseH: Int
        let alignmentDescription: String

        if resolutionMatched {
            targetBaseW = refW
            targetBaseH = refH
            alignmentDescription = "native_exact (\(refW)×\(refH))"
        } else {
            switch alignment {
            case .strictExactOnly:
                throw QualityLabError.resolutionMismatch(refWidth: refW, refHeight: refH, candWidth: candW, candHeight: candH)
            case .upscaleCandidateToReference:
                targetBaseW = refW
                targetBaseH = refH
                alignmentDescription = "upscale_candidate_lanczos (\(candW)×\(candH) → \(refW)×\(refH))"
            case .downscaleReferenceToCandidate:
                targetBaseW = candW
                targetBaseH = candH
                alignmentDescription = "downscale_reference_lanczos (\(refW)×\(refH) → \(candW)×\(candH))"
            }
        }

        // Cap evaluation canvas long edge for fast, bounded memory analysis when huge
        let evalW: Int
        let evalH: Int
        let baseLong = max(targetBaseW, targetBaseH)
        if maxEvaluationLongEdge > 0 && baseLong > maxEvaluationLongEdge {
            let ratio = Double(maxEvaluationLongEdge) / Double(baseLong)
            evalW = max(8, Int((Double(targetBaseW) * ratio).rounded()))
            evalH = max(8, Int((Double(targetBaseH) * ratio).rounded()))
        } else {
            evalW = targetBaseW
            evalH = targetBaseH
        }

        let alignedRef = try alignPixels(
            reference.rgbaPixels,
            srcW: refW,
            srcH: refH,
            dstW: evalW,
            dstH: evalH,
            colorSpace: reference.colorSpace,
            hasAlpha: hasAlpha
        )
        let alignedCand = try alignPixels(
            candPixelsInRefCS,
            srcW: candW,
            srcH: candH,
            dstW: evalW,
            dstH: evalH,
            colorSpace: reference.colorSpace,
            hasAlpha: hasAlpha
        )

        // Align spatial weights if provided (must match evalW * evalH or refW * refH)
        let alignedWeights: [Double]? = spatialWeights.flatMap { weights in
            if weights.count == evalW * evalH { return weights }
            if weights.count == refW * refH {
                return resampleScalarMap(weights, srcW: refW, srcH: refH, dstW: evalW, dstH: evalH)
            }
            return nil
        }

        // 3. Compute pixel error, MSE, PSNR, SSIM, weighted SSIM, edge retention, hotspots, alpha delta
        let stats = computeDetailedMetrics(
            ref: alignedRef,
            cand: alignedCand,
            width: evalW,
            height: evalH,
            hasAlpha: hasAlpha,
            spatialWeights: alignedWeights
        )

        let effectiveSSIM: Double
        if isBitExact {
            effectiveSSIM = 1.0
        } else {
            var s = stats.ssim
            if !resolutionMatched {
                let scaleRatio = min(Double(candW) / Double(max(1, refW)), Double(candH) / Double(max(1, refH)))
                if scaleRatio < 1.0 {
                    s = min(s, s * (0.90 + 0.10 * scaleRatio))
                }
            }
            effectiveSSIM = max(0.0, min(0.99999, s))
        }

        let psnrOut: Double? = (isBitExact || !stats.psnr.isFinite) ? nil : roundTo(stats.psnr, digits: 2)

        // 4. Strict Fidelity Classification (high SSIM != mathematical lossless!)
        let classification: FidelityClassification
        if isBitExact {
            classification = .mathematicalLossless
        } else if resolutionMatched && effectiveSSIM >= 0.985 && stats.edgeRetention >= 0.95 && stats.meanColorDeltaRGB <= 2.5 {
            classification = .visuallyNearLossless
        } else if effectiveSSIM >= 0.95 {
            classification = .highFidelity
        } else {
            classification = .lossy
        }

        // 5. Color space, bit depth, alpha, wide-gamut & HDR drift checks
        let refProf = reference.info.colorProfileName
        let candProf = candidate.info.colorProfileName
        let colorSpaceChanged = (refProf != candProf) && (reference.colorSpace != candidate.colorSpace)
        let bitDepthChanged = reference.info.bitsPerComponent != candidate.info.bitsPerComponent
        let wideGamutLost = reference.info.isWideGamut && !candidate.info.isWideGamut
        let hdrLost = reference.info.isHDR && !candidate.info.isHDR
        let alphaChanged = (reference.info.hasEffectiveAlpha != candidate.info.hasEffectiveAlpha) || stats.meanAlphaDelta > 0.25

        // 6. Optional Vision OCR text legibility & retention evaluation
        let ocrMetrics: OCRQualityMetrics? = evaluateOCR
            ? evaluateOCRRetention(
                refImage: reference.cgImage,
                candImage: candidate.cgImage,
                refPixels: alignedRef,
                candPixels: alignedCand,
                evalWidth: evalW,
                evalHeight: evalH
            )
            : nil

        // 7. Build human notes & optional threshold audit
        var notes: [String] = []
        if !resolutionMatched {
            notes.append(L("分辨率已变化（{0}×{1} → {2}×{3}），当前指标基于 {4} 计算。", refW, refH, candW, candH, alignmentDescription))
        }
        if isBitExact {
            notes.append(L("像素级完全一致（数学无损）。"))
        } else if effectiveSSIM >= 0.985 {
            notes.append(L("视觉高度接近原图（SSIM {0}），但属于有损编码，不等同于数学无损。", String(format: "%.4f", effectiveSSIM)))
        }
        if wideGamutLost {
            notes.append(L("警告：原图为广色域（{0}），候选图已退化为标准色域。", refProf ?? "Wide Gamut"))
        }
        if hdrLost {
            notes.append(L("警告：原图包含 HDR 信息，候选图未保留 HDR 动态范围。"))
        }
        if reference.info.hasEffectiveAlpha && !candidate.info.hasEffectiveAlpha {
            notes.append(L("警告：原图包含有效透明通道，候选图已扁平化为不透明图像。"))
        }

        let compRatio = reference.info.byteCount > 0
            ? Double(candidate.info.byteCount) / Double(reference.info.byteCount)
            : 1.0
        let savingsPct = reference.info.byteCount > 0
            ? roundTo((Double(reference.info.byteCount - candidate.info.byteCount) / Double(reference.info.byteCount)) * 100.0, digits: 2)
            : 0.0

        var failedChecks: [String] = []
        var auditPassed: Bool? = nil

        if let th = thresholds {
            if let minSSIM = th.minSSIM, effectiveSSIM < minSSIM {
                failedChecks.append(String(format: L("SSIM %.4f 低于阈值 %.4f"), effectiveSSIM, minSSIM))
            }
            if let minPSNR = th.minPSNR, let actualPSNR = psnrOut, actualPSNR < minPSNR {
                failedChecks.append(String(format: L("PSNR %.2f dB 低于阈值 %.2f dB"), actualPSNR, minPSNR))
            }
            if let maxMSE = th.maxMSE, stats.mse > maxMSE {
                failedChecks.append(String(format: L("MSE %.3f 超过阈值 %.3f"), stats.mse, maxMSE))
            }
            if let maxBytes = th.maxBytes, candidate.info.byteCount > maxBytes {
                failedChecks.append(L("体积 {0} 超过上限 {1}", ByteSizeParser.format(candidate.info.byteCount), ByteSizeParser.format(maxBytes)))
            }
            if let minEdge = th.minEdgeRetention, stats.edgeRetention < minEdge {
                failedChecks.append(String(format: L("边缘清晰度保留率 %.3f 低于阈值 %.3f"), stats.edgeRetention, minEdge))
            }
            if let maxColor = th.maxMeanColorDelta, stats.meanColorDeltaRGB > maxColor {
                failedChecks.append(String(format: L("平均色彩偏移 %.2f 超过阈值 %.2f"), stats.meanColorDeltaRGB, maxColor))
            }
            if let maxAlpha = th.maxAlphaDelta, stats.meanAlphaDelta > maxAlpha {
                failedChecks.append(String(format: L("Alpha 通道偏移 %.2f 超过阈值 %.2f"), stats.meanAlphaDelta, maxAlpha))
            }
            if let minOCR = th.minOCRRetention, let ocr = ocrMetrics, ocr.referenceCharCount > 0, ocr.characterRetentionRatio < minOCR {
                failedChecks.append(String(format: L("OCR 文字保留率 %.1f%% 低于阈值 %.1f%%"), ocr.characterRetentionRatio * 100, minOCR * 100))
            }
            if th.requireSameResolution && !resolutionMatched {
                failedChecks.append(L("要求保持原始分辨率（{0}×{1}），实际为 {2}×{3}", refW, refH, candW, candH))
            }
            if th.requirePreserveAlpha && reference.info.hasEffectiveAlpha && !candidate.info.hasEffectiveAlpha {
                failedChecks.append(L("要求保留透明通道，但候选图已丢失 Alpha"))
            }
            if th.requirePreserveColorSpace && colorSpaceChanged {
                failedChecks.append(L("要求保留色彩空间（{0}），实际变更为 {1}", refProf ?? "unknown", candProf ?? "unknown"))
            }
            if th.requirePreserveWideGamut && wideGamutLost {
                failedChecks.append(L("要求保留广色域，但候选图已退化为标准色域"))
            }
            auditPassed = failedChecks.isEmpty
        }

        let elapsedMs = Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())

        return QualityComparisonReport(
            alignmentMode: alignment,
            alignmentApplied: alignmentDescription,
            resolutionMatched: resolutionMatched,
            referenceWidth: refW,
            referenceHeight: refH,
            candidateWidth: candW,
            candidateHeight: candH,
            evaluationWidth: evalW,
            evaluationHeight: evalH,
            referenceBytes: reference.info.byteCount,
            candidateBytes: candidate.info.byteCount,
            compressionRatio: roundTo(compRatio, digits: 4),
            savingsPercent: savingsPct,
            isMathematicalLossless: isBitExact,
            fidelityClassification: classification,
            fidelityLabel: classification.displayName,
            ssim: roundTo(effectiveSSIM, digits: 5),
            weightedSSIM: stats.weightedSSIM.map { roundTo($0, digits: 5) },
            psnrDb: psnrOut,
            mse: roundTo(isBitExact ? 0.0 : stats.mse, digits: 4),
            rmse: roundTo(isBitExact ? 0.0 : sqrt(stats.mse), digits: 4),
            edgeSharpnessRetention: roundTo(isBitExact ? 1.0 : stats.edgeRetention, digits: 4),
            meanColorDeltaRGB: roundTo(isBitExact ? 0.0 : stats.meanColorDeltaRGB, digits: 3),
            maxColorDeltaRGB: isBitExact ? 0 : stats.maxColorDeltaRGB,
            highDistortionPixelPercent: roundTo(isBitExact ? 0.0 : stats.highDistortionPct, digits: 3),
            worstLocalHotspot: isBitExact ? nil : stats.worstHotspot,
            referenceHasAlpha: reference.info.hasEffectiveAlpha,
            candidateHasAlpha: candidate.info.hasEffectiveAlpha,
            alphaChanged: alphaChanged,
            meanAlphaDelta: roundTo(stats.meanAlphaDelta, digits: 3),
            referenceColorProfile: refProf,
            candidateColorProfile: candProf,
            colorSpaceChanged: colorSpaceChanged,
            referenceBitsPerComponent: reference.info.bitsPerComponent,
            candidateBitsPerComponent: candidate.info.bitsPerComponent,
            bitDepthChanged: bitDepthChanged,
            wideGamutLost: wideGamutLost,
            hdrLost: hdrLost,
            ocrMetrics: ocrMetrics,
            auditPassed: auditPassed,
            failedChecks: failedChecks,
            notes: notes,
            elapsedMs: elapsedMs
        )
    }

    /// Generate a visual pixel-difference heatmap highlighting where lossy compression altered pixels.
    public static func generateDifferenceHeatmap(
        reference: LoadedImage,
        candidate: LoadedImage,
        alignment: ResolutionAlignmentMode = .upscaleCandidateToReference,
        gain: Double = 6.0
    ) throws -> DifferenceHeatmapResult {
        let refW = reference.info.width
        let refH = reference.info.height
        let candW = candidate.info.width
        let candH = candidate.info.height

        if (refW != candW || refH != candH) && alignment == .strictExactOnly {
            throw QualityLabError.resolutionMismatch(refWidth: refW, refHeight: refH, candWidth: candW, candHeight: candH)
        }

        let dstW: Int
        let dstH: Int
        switch alignment {
        case .strictExactOnly, .upscaleCandidateToReference:
            dstW = refW
            dstH = refH
        case .downscaleReferenceToCandidate:
            dstW = candW
            dstH = candH
        }

        let candInRef: [UInt8]
        if candidate.colorSpace == reference.colorSpace {
            candInRef = candidate.rgbaPixels
        } else {
            candInRef = try ImageLoader.extractStraightRGBA8(from: candidate.cgImage, colorSpace: reference.colorSpace)
        }

        let hasAlpha = reference.info.hasEffectiveAlpha || candidate.info.hasEffectiveAlpha
        let pRef = try alignPixels(reference.rgbaPixels, srcW: refW, srcH: refH, dstW: dstW, dstH: dstH, colorSpace: reference.colorSpace, hasAlpha: hasAlpha)
        let pCand = try alignPixels(candInRef, srcW: candW, srcH: candH, dstW: dstW, dstH: dstH, colorSpace: reference.colorSpace, hasAlpha: hasAlpha)

        let pixelCount = dstW * dstH
        var heatmapRGBA = [UInt8](repeating: 255, count: pixelCount * 4)
        let effGain = max(1.0, min(32.0, gain))
        var maxDelta = 0
        var sumDelta = 0.0

        pRef.withUnsafeBufferPointer { rPtr in
            pCand.withUnsafeBufferPointer { cPtr in
                heatmapRGBA.withUnsafeMutableBufferPointer { hPtr in
                    for p in 0..<pixelCount {
                        let i = p * 4
                        let dr = abs(Int(rPtr[i]) - Int(cPtr[i]))
                        let dg = abs(Int(rPtr[i + 1]) - Int(cPtr[i + 1]))
                        let db = abs(Int(rPtr[i + 2]) - Int(cPtr[i + 2]))
                        let da = hasAlpha ? abs(Int(rPtr[i + 3]) - Int(cPtr[i + 3])) : 0
                        let delta = max(max(dr, dg), max(db, da))
                        if delta > maxDelta { maxDelta = delta }
                        sumDelta += Double(dr + dg + db) / 3.0

                        let norm = min(1.0, (Double(delta) / 255.0) * effGain)
                        let (r, g, b) = heatmapPalette(norm)
                        hPtr[i] = r
                        hPtr[i + 1] = g
                        hPtr[i + 2] = b
                        hPtr[i + 3] = 255
                    }
                }
            }
        }

        let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let cg = ImageLoader.makeCGImage(rgbaPixels: heatmapRGBA, width: dstW, height: dstH, colorSpace: srgb, hasAlpha: false),
              let png = PNGEncoder.encodeLossless(
                rgbaPixels: heatmapRGBA,
                width: dstW,
                height: dstH,
                hasEffectiveAlpha: false,
                isGrayscale: false,
                exactPalette: nil,
                iccProfileData: nil,
                isSRGB: true
              ) else {
            throw QualityLabError.heatmapRenderFailed
        }

        return DifferenceHeatmapResult(
            cgImage: cg,
            pngData: png,
            width: dstW,
            height: dstH,
            gain: effGain,
            maxPixelDelta: maxDelta,
            meanPixelDelta: roundTo(sumDelta / Double(max(1, pixelCount)), digits: 3)
        )
    }

    /// Fast region-weighted SSIM helper exposed for `SmartOptimizer` and `ContentAwareCompressor`.
    public static func evaluateWeightedSSIM(
        reference: LoadedImage,
        candidateData: Data,
        spatialWeights: [Double],
        maxEvalLongEdge: Int = 512
    ) -> (ssim: Double, weightedSSIM: Double, psnr: Double) {
        guard let cand = try? ImageLoader.load(data: candidateData) else {
            return (0, 0, 0)
        }
        guard let report = try? compare(
            reference: reference,
            candidate: cand,
            alignment: .upscaleCandidateToReference,
            thresholds: nil,
            evaluateOCR: false,
            spatialWeights: spatialWeights,
            maxEvaluationLongEdge: maxEvalLongEdge
        ) else {
            return (0, 0, 0)
        }
        return (report.ssim, report.weightedSSIM ?? report.ssim, report.psnrDb ?? .infinity)
    }

    // MARK: - Internal Metrics Computation

    private struct DetailedStats {
        let ssim: Double
        let weightedSSIM: Double?
        let psnr: Double
        let mse: Double
        let edgeRetention: Double
        let meanColorDeltaRGB: Double
        let maxColorDeltaRGB: Int
        let highDistortionPct: Double
        let meanAlphaDelta: Double
        let worstHotspot: LocalDistortionHotspot?
    }

    private static func computeDetailedMetrics(
        ref: [UInt8],
        cand: [UInt8],
        width: Int,
        height: Int,
        hasAlpha: Bool,
        spatialWeights: [Double]?
    ) -> DetailedStats {
        let pixelCount = width * height
        guard pixelCount > 0 else {
            return DetailedStats(
                ssim: 1, weightedSSIM: spatialWeights != nil ? 1 : nil, psnr: .infinity, mse: 0,
                edgeRetention: 1, meanColorDeltaRGB: 0, maxColorDeltaRGB: 0,
                highDistortionPct: 0, meanAlphaDelta: 0, worstHotspot: nil
            )
        }

        var refY = [Double](repeating: 0, count: pixelCount)
        var candY = [Double](repeating: 0, count: pixelCount)
        var refCb = [Double](repeating: 0, count: pixelCount)
        var candCb = [Double](repeating: 0, count: pixelCount)
        var refCr = [Double](repeating: 0, count: pixelCount)
        var candCr = [Double](repeating: 0, count: pixelCount)
        var refA = hasAlpha ? [Double](repeating: 0, count: pixelCount) : []
        var candA = hasAlpha ? [Double](repeating: 0, count: pixelCount) : []
        var pixelError = [Double](repeating: 0, count: pixelCount)

        var sumSqErr = 0.0
        var sumRGBDelta = 0.0
        var maxRGBDelta = 0
        var highDistortionCount = 0
        var sumAlphaDelta = 0.0
        let channels = hasAlpha ? 4 : 3

        ref.withUnsafeBufferPointer { rPtr in
            cand.withUnsafeBufferPointer { cPtr in
                for p in 0..<pixelCount {
                    let i = p * 4
                    let r1 = Double(rPtr[i]), g1 = Double(rPtr[i + 1]), b1 = Double(rPtr[i + 2])
                    let r2 = Double(cPtr[i]), g2 = Double(cPtr[i + 1]), b2 = Double(cPtr[i + 2])

                    let dr = r1 - r2
                    let dg = g1 - g2
                    let db = b1 - b2
                    sumSqErr += dr * dr + dg * dg + db * db

                    let adr = abs(dr), adg = abs(dg), adb = abs(db)
                    let meanRGB = (adr + adg + adb) / 3.0
                    let peakRGB = Int(max(adr, max(adg, adb)).rounded())
                    sumRGBDelta += meanRGB
                    pixelError[p] = meanRGB
                    if peakRGB > maxRGBDelta { maxRGBDelta = peakRGB }
                    if peakRGB > 15 { highDistortionCount += 1 }

                    refY[p] = 0.299 * r1 + 0.587 * g1 + 0.114 * b1
                    candY[p] = 0.299 * r2 + 0.587 * g2 + 0.114 * b2
                    refCb[p] = 128.0 - 0.168736 * r1 - 0.331264 * g1 + 0.5 * b1
                    candCb[p] = 128.0 - 0.168736 * r2 - 0.331264 * g2 + 0.5 * b2
                    refCr[p] = 128.0 + 0.5 * r1 - 0.418688 * g1 - 0.081312 * b1
                    candCr[p] = 128.0 + 0.5 * r2 - 0.418688 * g2 - 0.081312 * b2

                    if hasAlpha {
                        let a1 = Double(rPtr[i + 3])
                        let a2 = Double(cPtr[i + 3])
                        let da = a1 - a2
                        sumSqErr += da * da
                        sumAlphaDelta += abs(da)
                        refA[p] = a1
                        candA[p] = a2
                    }
                }
            }
        }

        let mse = sumSqErr / Double(pixelCount * channels)
        let psnr = mse <= 1e-12 ? Double.infinity : (10.0 * log10((255.0 * 255.0) / mse))

        let (ssimY, wSSIMY) = planeSSIM(refY, candY, width: width, height: height, weights: spatialWeights)
        let (ssimCb, wSSIMCb) = planeSSIM(refCb, candCb, width: width, height: height, weights: spatialWeights)
        let (ssimCr, wSSIMCr) = planeSSIM(refCr, candCr, width: width, height: height, weights: spatialWeights)

        let combinedSSIM: Double
        let combinedWeighted: Double?
        if hasAlpha {
            let (ssimA, wSSIMA) = planeSSIM(refA, candA, width: width, height: height, weights: spatialWeights)
            combinedSSIM = 0.72 * ssimY + 0.09 * ssimCb + 0.09 * ssimCr + 0.10 * ssimA
            if let wy = wSSIMY, let wcb = wSSIMCb, let wcr = wSSIMCr, let wa = wSSIMA {
                combinedWeighted = 0.72 * wy + 0.09 * wcb + 0.09 * wcr + 0.10 * wa
            } else {
                combinedWeighted = nil
            }
        } else {
            combinedSSIM = 0.80 * ssimY + 0.10 * ssimCb + 0.10 * ssimCr
            if let wy = wSSIMY, let wcb = wSSIMCb, let wcr = wSSIMCr {
                combinedWeighted = 0.80 * wy + 0.10 * wcb + 0.10 * wcr
            } else {
                combinedWeighted = nil
            }
        }

        let edgeRetention = computeSobelEdgeRetention(refY: refY, candY: candY, width: width, height: height)
        let hotspot = findWorstTileHotspot(pixelError: pixelError, ref: ref, cand: cand, width: width, height: height)

        return DetailedStats(
            ssim: max(0, min(1, combinedSSIM)),
            weightedSSIM: combinedWeighted.map { max(0, min(1, $0)) },
            psnr: psnr,
            mse: mse,
            edgeRetention: edgeRetention,
            meanColorDeltaRGB: sumRGBDelta / Double(pixelCount),
            maxColorDeltaRGB: maxRGBDelta,
            highDistortionPct: (Double(highDistortionCount) / Double(pixelCount)) * 100.0,
            meanAlphaDelta: hasAlpha ? (sumAlphaDelta / Double(pixelCount)) : 0.0,
            worstHotspot: hotspot
        )
    }

    private static func planeSSIM(
        _ a: [Double],
        _ b: [Double],
        width: Int,
        height: Int,
        weights: [Double]?
    ) -> (plain: Double, weighted: Double?) {
        let c1 = (0.01 * 255.0) * (0.01 * 255.0)
        let c2 = (0.03 * 255.0) * (0.03 * 255.0)

        let blockSize = 8
        let step = 4
        if width < blockSize || height < blockSize {
            let n = Double(width * height)
            var sumA = 0.0, sumB = 0.0
            for i in 0..<(width * height) { sumA += a[i]; sumB += b[i] }
            let meanA = sumA / n, meanB = sumB / n
            var varA = 0.0, varB = 0.0, cov = 0.0
            for i in 0..<(width * height) {
                let da = a[i] - meanA, db = b[i] - meanB
                varA += da * da; varB += db * db; cov += da * db
            }
            varA /= n; varB /= n; cov /= n
            let num = (2.0 * meanA * meanB + c1) * (2.0 * cov + c2)
            let den = (meanA * meanA + meanB * meanB + c1) * (varA + varB + c2)
            let val = den > 0 ? (num / den) : 1.0
            return (val, weights != nil ? val : nil)
        }

        let invBlock = 1.0 / Double(blockSize * blockSize)
        var totalSSIM = 0.0
        var blockCount = 0
        var weightedSum = 0.0
        var weightTotal = 0.0

        var y = 0
        while y + blockSize <= height {
            var x = 0
            while x + blockSize <= width {
                var sumA = 0.0, sumB = 0.0, sumA2 = 0.0, sumB2 = 0.0, sumAB = 0.0
                var blockWeight = 0.0

                for by in 0..<blockSize {
                    let row = (y + by) * width + x
                    for bx in 0..<blockSize {
                        let idx = row + bx
                        let va = a[idx], vb = b[idx]
                        sumA += va; sumB += vb
                        sumA2 += va * va; sumB2 += vb * vb; sumAB += va * vb
                        if let w = weights {
                            blockWeight += w[idx]
                        }
                    }
                }

                let muA = sumA * invBlock
                let muB = sumB * invBlock
                let varA = max(0.0, sumA2 * invBlock - muA * muA)
                let varB = max(0.0, sumB2 * invBlock - muB * muB)
                let covAB = sumAB * invBlock - muA * muB

                let num = (2.0 * muA * muB + c1) * (2.0 * covAB + c2)
                let den = (muA * muA + muB * muB + c1) * (varA + varB + c2)
                let blockSSIM = den > 0 ? (num / den) : 1.0

                totalSSIM += blockSSIM
                blockCount += 1
                if weights != nil {
                    let avgW = max(0.05, blockWeight * invBlock)
                    weightedSum += blockSSIM * avgW
                    weightTotal += avgW
                }
                x += step
            }
            y += step
        }

        let plain = blockCount > 0 ? (totalSSIM / Double(blockCount)) : 1.0
        let weighted: Double? = (weights != nil && weightTotal > 0) ? (weightedSum / weightTotal) : nil
        return (plain, weighted)
    }

    /// Sobel 3x3 gradient similarity measuring fine edge & text sharpness preservation.
    private static func computeSobelEdgeRetention(
        refY: [Double],
        candY: [Double],
        width: Int,
        height: Int,
        roi: CGRect? = nil
    ) -> Double {
        guard width >= 3 && height >= 3 else { return 1.0 }

        let xStart: Int
        let xEnd: Int
        let yStart: Int
        let yEnd: Int
        if let roi {
            xStart = max(1, Int(roi.minX.rounded(.down)))
            xEnd = min(width - 2, Int(roi.maxX.rounded(.up)))
            yStart = max(1, Int(roi.minY.rounded(.down)))
            yEnd = min(height - 2, Int(roi.maxY.rounded(.up)))
        } else {
            xStart = 1; xEnd = width - 2; yStart = 1; yEnd = height - 2
        }
        guard xEnd >= xStart, yEnd >= yStart else { return 1.0 }

        var sumRefGrad = 0.0
        var sumAbsDiff = 0.0

        for y in yStart...yEnd {
            let r0 = (y - 1) * width
            let r1 = y * width
            let r2 = (y + 1) * width
            for x in xStart...xEnd {
                let gx1 = -refY[r0 + x - 1] + refY[r0 + x + 1] - 2 * refY[r1 + x - 1] + 2 * refY[r1 + x + 1] - refY[r2 + x - 1] + refY[r2 + x + 1]
                let gy1 = -refY[r0 + x - 1] - 2 * refY[r0 + x] - refY[r0 + x + 1] + refY[r2 + x - 1] + 2 * refY[r2 + x] + refY[r2 + x + 1]
                let m1 = hypot(gx1, gy1)

                let gx2 = -candY[r0 + x - 1] + candY[r0 + x + 1] - 2 * candY[r1 + x - 1] + 2 * candY[r1 + x + 1] - candY[r2 + x - 1] + candY[r2 + x + 1]
                let gy2 = -candY[r0 + x - 1] - 2 * candY[r0 + x] - candY[r0 + x + 1] + candY[r2 + x - 1] + 2 * candY[r2 + x] + candY[r2 + x + 1]
                let m2 = hypot(gx2, gy2)

                sumRefGrad += m1
                sumAbsDiff += abs(m1 - m2)
            }
        }

        guard sumRefGrad > 1e-3 else { return 1.0 }
        return max(0.0, min(1.0, 1.0 - (sumAbsDiff / (sumRefGrad * 1.5))))
    }

    private static func findWorstTileHotspot(
        pixelError: [Double],
        ref: [UInt8],
        cand: [UInt8],
        width: Int,
        height: Int
    ) -> LocalDistortionHotspot? {
        let tile = 16
        guard width >= tile && height >= tile else { return nil }
        var worstMAE = 0.0
        var worstSpot: LocalDistortionHotspot?

        var y = 0
        while y < height {
            let th = min(tile, height - y)
            var x = 0
            while x < width {
                let tw = min(tile, width - x)
                var sum = 0.0
                var peak = 0
                for dy in 0..<th {
                    let row = (y + dy) * width + x
                    for dx in 0..<tw {
                        let p = row + dx
                        sum += pixelError[p]
                        let i = p * 4
                        let d = max(abs(Int(ref[i]) - Int(cand[i])), max(abs(Int(ref[i + 1]) - Int(cand[i + 1])), abs(Int(ref[i + 2]) - Int(cand[i + 2]))))
                        if d > peak { peak = d }
                    }
                }
                let mae = sum / Double(tw * th)
                if mae > worstMAE {
                    worstMAE = mae
                    worstSpot = LocalDistortionHotspot(
                        x: x, y: y, width: tw, height: th,
                        meanAbsError: roundTo(mae, digits: 2),
                        peakAbsError: peak
                    )
                }
                x += tile
            }
            y += tile
        }
        return worstMAE > 0.001 ? worstSpot : nil
    }

    // MARK: - Vision OCR Text Legibility Audit

    private static func evaluateOCRRetention(
        refImage: CGImage,
        candImage: CGImage,
        refPixels: [UInt8],
        candPixels: [UInt8],
        evalWidth: Int,
        evalHeight: Int
    ) -> OCRQualityMetrics {
        let refRes = runFastOCR(on: refImage)
        let candRes = runFastOCR(on: candImage)

        let refNorm = normalizeTextForComparison(refRes.text)
        let candNorm = normalizeTextForComparison(candRes.text)

        let retention: Double
        if refNorm.isEmpty {
            retention = 1.0
        } else {
            let dist = levenshteinDistance(Array(refNorm), Array(candNorm))
            retention = max(0.0, 1.0 - Double(dist) / Double(max(refNorm.count, candNorm.count)))
        }

        var textSharpness: Double? = nil
        if !refRes.boxes.isEmpty {
            let pixelCount = evalWidth * evalHeight
            var refY = [Double](repeating: 0, count: pixelCount)
            var candY = [Double](repeating: 0, count: pixelCount)
            for p in 0..<pixelCount {
                let i = p * 4
                refY[p] = 0.299 * Double(refPixels[i]) + 0.587 * Double(refPixels[i + 1]) + 0.114 * Double(refPixels[i + 2])
                candY[p] = 0.299 * Double(candPixels[i]) + 0.587 * Double(candPixels[i + 1]) + 0.114 * Double(candPixels[i + 2])
            }
            var sumSharp = 0.0
            var count = 0
            for box in refRes.boxes {
                // Vision box is normalized bottom-left; convert to top-left eval pixel space
                let roi = CGRect(
                    x: box.minX * Double(evalWidth),
                    y: (1.0 - box.maxY) * Double(evalHeight),
                    width: box.width * Double(evalWidth),
                    height: box.height * Double(evalHeight)
                )
                if roi.width >= 4 && roi.height >= 4 {
                    sumSharp += computeSobelEdgeRetention(refY: refY, candY: candY, width: evalWidth, height: evalHeight, roi: roi)
                    count += 1
                }
            }
            if count > 0 {
                textSharpness = roundTo(sumSharp / Double(count), digits: 4)
            }
        }

        return OCRQualityMetrics(
            referenceTextRegions: refRes.boxes.count,
            candidateTextRegions: candRes.boxes.count,
            referenceCharCount: refNorm.count,
            candidateCharCount: candNorm.count,
            characterRetentionRatio: roundTo(retention, digits: 4),
            textRegionSharpnessRetention: textSharpness
        )
    }

    private static func runFastOCR(on image: CGImage) -> (text: String, boxes: [CGRect]) {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "en-US"]

        do {
            _ = try VisionExecutionQueue.perform([request], on: image)
            let observations = request.results ?? []
            var lines: [String] = []
            var boxes: [CGRect] = []
            for obs in observations {
                if let top = obs.topCandidates(1).first {
                    lines.append(top.string)
                    boxes.append(obs.boundingBox)
                }
            }
            return (lines.joined(separator: "\n"), boxes)
        } catch {
            return ("", [])
        }
    }

    private static func normalizeTextForComparison(_ s: String) -> String {
        s.components(separatedBy: .whitespacesAndNewlines).joined().lowercased()
    }

    private static func levenshteinDistance(_ a: [Character], _ b: [Character]) -> Int {
        let m = a.count
        let n = b.count
        if m == 0 { return n }
        if n == 0 { return m }
        // Cap length for bounded O(min) memory
        let capM = min(m, 1200)
        let capN = min(n, 1200)
        var prev = Array(0...capN)
        var curr = [Int](repeating: 0, count: capN + 1)
        for i in 1...capM {
            curr[0] = i
            for j in 1...capN {
                let cost = (a[i - 1] == b[j - 1]) ? 0 : 1
                curr[j] = min(prev[j] + 1, min(curr[j - 1] + 1, prev[j - 1] + cost))
            }
            swap(&prev, &curr)
        }
        return prev[capN]
    }

    // MARK: - Helpers

    private static func alignPixels(
        _ rgba: [UInt8],
        srcW: Int,
        srcH: Int,
        dstW: Int,
        dstH: Int,
        colorSpace: CGColorSpace,
        hasAlpha: Bool
    ) throws -> [UInt8] {
        if srcW == dstW && srcH == dstH {
            return rgba
        }
        guard let resized = ImageResizer.resize(
            rgbaPixels: rgba,
            srcWidth: srcW,
            srcHeight: srcH,
            dstWidth: dstW,
            dstHeight: dstH,
            colorSpace: colorSpace,
            hasAlpha: hasAlpha
        ) else {
            throw QualityLabError.alignmentFailed
        }
        return resized.rgbaPixels
    }

    private static func resampleScalarMap(_ map: [Double], srcW: Int, srcH: Int, dstW: Int, dstH: Int) -> [Double] {
        var out = [Double](repeating: 1.0, count: dstW * dstH)
        for y in 0..<dstH {
            let sy = min(srcH - 1, Int((Double(y) / Double(max(1, dstH)) * Double(srcH)).rounded(.down)))
            for x in 0..<dstW {
                let sx = min(srcW - 1, Int((Double(x) / Double(max(1, dstW)) * Double(srcW)).rounded(.down)))
                out[y * dstW + x] = map[sy * srcW + sx]
            }
        }
        return out
    }

    /// Editorial scientific difference ramp: Deep Navy (0) -> Cobalt -> Cyan -> Amber -> Crimson (1).
    private static func heatmapPalette(_ t: Double) -> (UInt8, UInt8, UInt8) {
        let stops: [(Double, Double, Double, Double)] = [
            (0.00, 15, 23, 42),     // Deep midnight navy (exact match)
            (0.20, 30, 86, 197),    // Editorial cobalt (tiny diff)
            (0.45, 56, 189, 248),   // Sky cyan (mild diff)
            (0.72, 245, 158, 11),   // Warm amber (noticeable diff)
            (1.00, 220, 38, 38)     // High-error crimson
        ]
        let clamped = max(0.0, min(1.0, t))
        for i in 0..<(stops.count - 1) {
            let s0 = stops[i]
            let s1 = stops[i + 1]
            if clamped <= s1.0 {
                let u = (clamped - s0.0) / max(1e-6, s1.0 - s0.0)
                let r = UInt8(max(0, min(255, Int((s0.1 + (s1.1 - s0.1) * u).rounded()))))
                let g = UInt8(max(0, min(255, Int((s0.2 + (s1.2 - s0.2) * u).rounded()))))
                let b = UInt8(max(0, min(255, Int((s0.3 + (s1.3 - s0.3) * u).rounded()))))
                return (r, g, b)
            }
        }
        return (220, 38, 38)
    }

    private static func roundTo(_ v: Double, digits: Int) -> Double {
        guard v.isFinite else { return v }
        let p = pow(10.0, Double(digits))
        return (v * p).rounded() / p
    }
}
