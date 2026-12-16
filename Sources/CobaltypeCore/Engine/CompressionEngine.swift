import CoreGraphics
import Foundation

public enum CompressionError: Error, LocalizedError, Sendable {
    case cancelled
    case encodingFailed
    case invalidTargetSize
    case losslessUnavailable
    case metadataConflict

    public var errorDescription: String? {
        switch self {
        case .cancelled:
            return L("压缩任务已取消。")
        case .encodingFailed:
            return L("图片编码失败，请尝试切换输出格式。")
        case .invalidTargetSize:
            return L("目标大小至少为 512 B。")
        case .metadataConflict:
            return L("无法同时满足元数据策略和严格无损要求。请改用目标大小模式。")
        case .losslessUnavailable:
            return L("无法在指定的格式或尺寸下保持像素无损。请保留原尺寸和原格式，或选择 PNG。")
        }
    }
}

/// Multi-stage "Best-Effort Lossless to Target Size" compression engine.
///
/// Strategy hierarchy (stopping as early as possible to preserve maximum visual fidelity):
/// 1. **Stage 1 — Strict Pixel-Lossless**: Bit-exact metadata stripping (zero-reencode for JPEG, chunk-strip + optimal deflate/palette/channel-drop for PNG).
/// 2. **Stage 2 — Same-Resolution High-Fidelity**:
///    - For JPEG/HEIC/AVIF: binary search highest quality fitting target size.
///    - For PNG: Median-Cut + K-Means RGBA palette quantization (`PLTE + tRNS`) binary searching highest color count (up to 256) with optional clamped Floyd-Steinberg dithering.
/// 3. **Stage 3 — Smart Adaptive Resolution Scaling** (only if enabled & full resolution cannot maintain crisp fidelity):
///    - Lanczos high-quality downscaling binary searching largest scale factor that retains sharp visual quality, followed by quality refinement up to target bytes.
public struct CompressionEngine: Sendable {
    public init() {}

    /// Compress raw image bytes according to `options`.
    public func compress(
        data: Data,
        options: CompressionOptions,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) throws -> CompressionResult {
        let loaded = try ImageLoader.load(data: data)
        return try compress(loaded: loaded, options: options, onProgress: onProgress)
    }

    /// Compress an already-loaded `LoadedImage` according to `options`.
    public func compress(
        loaded: LoadedImage,
        options: CompressionOptions,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) throws -> CompressionResult {
        let startTime = CFAbsoluteTimeGetCurrent()
        try checkCancellation()

        if options.mode == .targetSize && options.targetBytes < 512 {
            throw CompressionError.invalidTargetSize
        }

        onProgress?(0.05, L("正在分析图片特征…"))

        let metaPolicy = options.effectiveMetadataPolicy
        let filteredProps = MetadataProcessor.filterImageIOProperties(loaded.originalProperties, policy: metaPolicy)
        let filteredPNGChunks = MetadataProcessor.filterPNGTextChunks(loaded.pngTextChunks, policy: metaPolicy)

        // Optional explicit max long-edge resize before compression
        let work: WorkSurface
        let preResized: Bool
        if let maxEdge = options.maxLongEdge, maxEdge >= 32,
           max(loaded.info.width, loaded.info.height) > maxEdge {
            let ratio = Double(maxEdge) / Double(max(loaded.info.width, loaded.info.height))
            let newW = max(1, Int((Double(loaded.info.width) * ratio).rounded()))
            let newH = max(1, Int((Double(loaded.info.height) * ratio).rounded()))
            guard let resized = ImageResizer.resize(
                rgbaPixels: loaded.rgbaPixels,
                srcWidth: loaded.info.width,
                srcHeight: loaded.info.height,
                dstWidth: newW,
                dstHeight: newH,
                colorSpace: loaded.colorSpace,
                hasAlpha: loaded.info.hasEffectiveAlpha
            ) else {
                throw CompressionError.encodingFailed
            }
            work = WorkSurface(
                cgImage: resized.cgImage,
                rgbaPixels: resized.rgbaPixels,
                width: resized.width,
                height: resized.height,
                hasEffectiveAlpha: loaded.info.hasEffectiveAlpha,
                isGrayscale: loaded.info.isGrayscale,
                exactPalette: nil,
                colorSpace: loaded.colorSpace,
                iccProfileData: loaded.iccProfileData,
                isSRGB: isStandardSRGB(loaded.colorSpace),
                preservedProperties: filteredProps,
                preservedPNGChunks: filteredPNGChunks
            )
            preResized = true
        } else {
            work = WorkSurface(
                cgImage: loaded.cgImage,
                rgbaPixels: loaded.rgbaPixels,
                width: loaded.info.width,
                height: loaded.info.height,
                hasEffectiveAlpha: loaded.info.hasEffectiveAlpha,
                isGrayscale: loaded.info.isGrayscale,
                exactPalette: loaded.exactPalette,
                colorSpace: loaded.colorSpace,
                iccProfileData: loaded.iccProfileData,
                isSRGB: isStandardSRGB(loaded.colorSpace),
                preservedProperties: filteredProps,
                preservedPNGChunks: filteredPNGChunks
            )
            preResized = false
        }

        let targetFormats = resolveCandidateFormats(loaded: loaded, options: options)
        let targetBytes: Int? = (options.mode == .targetSize) ? options.targetBytes : nil

        // Single format fast-path
        if targetFormats.count == 1 {
            let fmt = targetFormats[0]
            let candidate = try compressSingleFormat(
                loaded: loaded,
                work: work,
                preResized: preResized,
                targetFormat: fmt,
                options: options,
                onProgress: onProgress
            )
            return try finalizeResult(
                candidate: candidate,
                loaded: loaded,
                targetBytes: targetBytes,
                options: options,
                startTime: startTime
            )
        }

        // Smart Auto multi-format evaluation:
        // First check if keeping original format already achieves 100% pixel-lossless within target!
        if !preResized, loaded.info.format.canCompressNatively,
           let losslessCand = runStage1Lossless(loaded: loaded, work: work, targetFormat: loaded.info.format, options: options) {
            if options.mode == .losslessOnly || (targetBytes != nil && losslessCand.data.count <= targetBytes!) {
                onProgress?(1.0, L("已通过纯无损优化达成目标"))
                return try finalizeResult(
                    candidate: losslessCand,
                    loaded: loaded,
                    targetBytes: targetBytes,
                    options: options,
                    startTime: startTime
                )
            }
        }

        // Evaluate each candidate format and select the highest-fidelity winner that meets targetBytes
        var evaluated: [(candidate: Candidate, report: QualityReport)] = []
        let totalCount = Double(targetFormats.count)
        for (idx, fmt) in targetFormats.enumerated() {
            try checkCancellation()
            // In SmartAuto, if an earlier fast candidate already achieved visually-lossless full-res fit,
            // skip expensive lossy PNG quantization/resizing since Stage 1 lossless PNG was already checked above.
            if fmt == .png && !loaded.info.hasEffectiveAlpha,
               let target = targetBytes,
               evaluated.contains(where: {
                   $0.candidate.data.count <= target &&
                   $0.candidate.width == loaded.info.width &&
                   $0.report.ssim >= 0.975
               }) {
                continue
            }

            let baseProg = 0.1 + 0.8 * (Double(idx) / totalCount)
            onProgress?(baseProg, L("正在评估 {0} 最优方案…", fmt.displayName))

            if let cand = try? compressSingleFormat(
                loaded: loaded,
                work: work,
                preResized: preResized,
                targetFormat: fmt,
                options: options,
                onProgress: nil
            ) {
                let report: QualityReport = cand.strategy == .originalKept && cand.data == loaded.originalData
                    ? .exact
                    : QualityMetrics.evaluate(original: loaded, compressedData: cand.data)
                evaluated.append((cand, report))

                // If a candidate achieved pixel-lossless within target, take it immediately!
                if report.isPixelLossless && (targetBytes == nil || cand.data.count <= targetBytes!) {
                    break
                }
            }
        }

        guard !evaluated.isEmpty else {
            throw CompressionError.encodingFailed
        }

        let chosen = pickBestSmartCandidate(
            evaluated: evaluated,
            originalFormat: loaded.info.format,
            targetBytes: targetBytes
        )

        onProgress?(1.0, L("压缩完成"))
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        let reached = targetBytes.map { chosen.candidate.data.count <= $0 } ?? true
        let note = buildUserNote(
            candidate: chosen.candidate,
            loaded: loaded,
            reachedTarget: reached,
            isExact: chosen.report.isPixelLossless,
            options: options
        )

        return CompressionResult(
            outputData: chosen.candidate.data,
            outputFormat: chosen.candidate.format,
            originalBytes: loaded.info.byteCount,
            compressedBytes: chosen.candidate.data.count,
            targetBytes: targetBytes,
            originalWidth: loaded.info.width,
            originalHeight: loaded.info.height,
            outputWidth: chosen.candidate.width,
            outputHeight: chosen.candidate.height,
            strategy: chosen.candidate.strategy,
            qualityReport: chosen.report,
            reachedTarget: reached,
            elapsedSeconds: elapsed,
            note: note
        )
    }

    // MARK: - Internal Models

    private struct WorkSurface: @unchecked Sendable {
        let cgImage: CGImage
        let rgbaPixels: [UInt8]
        let width: Int
        let height: Int
        let hasEffectiveAlpha: Bool
        let isGrayscale: Bool
        let exactPalette: [RGBA8]?
        let colorSpace: CGColorSpace
        let iccProfileData: Data?
        let isSRGB: Bool
        let preservedProperties: [CFString: Any]?
        let preservedPNGChunks: [PNGTextChunk]
    }

    private struct Candidate: Sendable {
        let data: Data
        let format: ImageFormat
        let width: Int
        let height: Int
        let strategy: CompressionStrategy
    }

    // MARK: - Format Resolution

    private func resolveCandidateFormats(loaded: LoadedImage, options: CompressionOptions) -> [ImageFormat] {
        switch options.formatPolicy {
        case .fixed(let fmt):
            return [fmt.canCompressNatively ? fmt : .png]

        case .keepOriginal:
            if loaded.info.format.canCompressNatively {
                return [loaded.info.format]
            }
            // Non-natively-encodable input (WebP, TIFF, BMP, GIF, RAW)
            if options.mode == .losslessOnly || loaded.info.hasEffectiveAlpha {
                return [.png]
            }
            return [.jpeg]

        case .smartAuto:
            if options.mode == .losslessOnly {
                return loaded.info.format == .jpeg ? [.jpeg] : [.png]
            }
            var list: [ImageFormat] = []
            if loaded.info.format.canEncodeNatively {
                list.append(loaded.info.format)
            }
            if loaded.info.hasEffectiveAlpha {
                // Only consider alpha-preserving formats (PNG & Apple hardware HEIC)
                for fmt in [ImageFormat.png, .heic] where !list.contains(fmt) {
                    list.append(fmt)
                }
            } else {
                // Put fast hardware HEIC & JPEG before lossy PNG quantization for opaque images
                list = [.heic, .jpeg]
                if loaded.info.format.canCompressNatively && !list.contains(loaded.info.format) {
                    list.append(loaded.info.format)
                }
            }
            return list
        }
    }

    // MARK: - Single Format Pipeline

    private func compressSingleFormat(
        loaded: LoadedImage,
        work: WorkSurface,
        preResized: Bool,
        targetFormat: ImageFormat,
        options: CompressionOptions,
        onProgress: (@Sendable (Double, String) -> Void)?
    ) throws -> Candidate {
        try checkCancellation()

        // Stage 1: Strict Pixel-Lossless
        onProgress?(0.15, L("阶段 1：尝试 100% 像素无损优化…"))
        let stage1 = preResized ? nil : runStage1Lossless(loaded: loaded, work: work, targetFormat: targetFormat, options: options)

        if options.mode == .losslessOnly {
            if let stage1 {
                onProgress?(1.0, L("无损优化完成"))
                return stage1
            }
            if !options.effectiveMetadataPolicy.permitsOriginal(loaded) && !preResized && loaded.info.format == targetFormat {
                throw CompressionError.metadataConflict
            }
            throw CompressionError.losslessUnavailable
        }

        let targetBytes = options.targetBytes

        // If Stage 1 already meets targetBytes, we win with 100% lossless!
        if let stage1, stage1.data.count <= targetBytes {
            onProgress?(1.0, L("纯无损已满足目标大小"))
            return stage1
        }

        // Stage 2: Highest-Fidelity Same-Resolution Compression
        onProgress?(0.40, L("阶段 2：原尺寸最高保真压缩…"))
        try checkCancellation()

        if targetFormat.supportsLossyQuality {
            return try runLossyTargetPipeline(
                loaded: loaded,
                work: work,
                stage1Fallback: stage1,
                format: targetFormat,
                targetBytes: targetBytes,
                options: options,
                onProgress: onProgress
            )
        } else {
            return try runPNGTargetPipeline(
                loaded: loaded,
                work: work,
                stage1Fallback: stage1,
                targetBytes: targetBytes,
                options: options,
                onProgress: onProgress
            )
        }
    }

    // MARK: - Stage 1: Strict Lossless

    private func runStage1Lossless(
        loaded: LoadedImage,
        work: WorkSurface,
        targetFormat: ImageFormat,
        options: CompressionOptions
    ) -> Candidate? {
        let origFormat = loaded.info.format
        let canReuse = options.effectiveMetadataPolicy.permitsOriginal(loaded)

        switch targetFormat {
        case .jpeg:
            guard origFormat == .jpeg, !loaded.originalData.isEmpty else { return nil }
            var best = Candidate(
                data: loaded.originalData,
                format: .jpeg,
                width: work.width,
                height: work.height,
                strategy: .originalKept
            )
            if options.effectiveMetadataPolicy != .keepAll,
               options.effectiveMetadataPolicy == .stripAll || !loaded.info.hasProvenanceMetadata,
               let stripped = JPEGLosslessStripper.stripMetadata(
                    from: loaded.originalData,
                    orientation: loaded.info.orientation
               ),
               stripped.count < best.data.count {
                best = Candidate(
                    data: stripped,
                    format: .jpeg,
                    width: work.width,
                    height: work.height,
                    strategy: .losslessMetadataStrip
                )
            }
            return best.strategy == .originalKept && !canReuse ? nil : best

        case .png:
            var candidates: [Candidate] = []
            if origFormat == .png, !loaded.originalData.isEmpty {
                if canReuse {
                    candidates.append(Candidate(
                        data: loaded.originalData,
                        format: .png,
                        width: work.width,
                        height: work.height,
                        strategy: .originalKept
                    ))
                }
                if options.effectiveMetadataPolicy == .stripAll || (options.effectiveMetadataPolicy != .keepAll && work.preservedPNGChunks.isEmpty && !loaded.info.hasC2PA),
                   let chunkStripped = PNGEncoder.stripAncillaryChunks(from: loaded.originalData) {
                    candidates.append(Candidate(
                        data: chunkStripped,
                        format: .png,
                        width: work.width,
                        height: work.height,
                        strategy: .losslessMetadataStrip
                    ))
                }
            }
            if loaded.info.bitsPerComponent <= 8, !loaded.info.isHDR,
               let reencoded = PNGEncoder.encodeLossless(
                rgbaPixels: work.rgbaPixels,
                width: work.width,
                height: work.height,
                hasEffectiveAlpha: work.hasEffectiveAlpha,
                isGrayscale: work.isGrayscale,
                exactPalette: work.exactPalette,
                iccProfileData: work.iccProfileData,
                isSRGB: work.isSRGB,
                preservedTextChunks: work.preservedPNGChunks
            ) {
                candidates.append(Candidate(
                    data: reencoded,
                    format: .png,
                    width: work.width,
                    height: work.height,
                    strategy: .losslessReencode(detail: describePNGLosslessDetail(work))
                ))
            }
            return candidates.min(by: { $0.data.count < $1.data.count })

        case .heic, .avif:
            guard canReuse, origFormat == targetFormat, !loaded.originalData.isEmpty else { return nil }
            return Candidate(
                data: loaded.originalData,
                format: targetFormat,
                width: work.width,
                height: work.height,
                strategy: .originalKept
            )

        default:
            return nil
        }
    }

    // MARK: - Stage 2 & 3: Lossy Formats (JPEG / HEIC / AVIF)

    private func runLossyTargetPipeline(
        loaded: LoadedImage,
        work: WorkSurface,
        stage1Fallback: Candidate?,
        format: ImageFormat,
        targetBytes: Int,
        options: CompressionOptions,
        onProgress: (@Sendable (Double, String) -> Void)?
    ) throws -> Candidate {
        let highQualityFloor: Double = {
            switch format {
            case .jpeg: return 0.68
            case .heic: return 0.58
            case .avif: return 0.52
            default: return 0.65
            }
        }()

        let crispResizeQuality: Double = {
            switch format {
            case .jpeg: return 0.78
            case .heic: return 0.72
            case .avif: return 0.66
            default: return 0.75
            }
        }()

        func encodeAt(cgImage: CGImage, quality: Double) -> Data? {
            ImageIOEncoder.encode(
                cgImage: cgImage,
                format: format,
                quality: quality,
                hasEffectiveAlpha: work.hasEffectiveAlpha,
                preservedProperties: work.preservedProperties
            )
        }

        // First probe upper quality 0.98
        if let topData = encodeAt(cgImage: work.cgImage, quality: 0.98), topData.count <= targetBytes {
            // Check if stage1 lossless was smaller/already fits (already checked above, but safe)
            return Candidate(
                data: topData,
                format: format,
                width: work.width,
                height: work.height,
                strategy: .qualitySearch(quality: 0.98)
            )
        }

        // Probe high-quality floor at full resolution
        let floorSearchMin = options.allowResizing ? highQualityFloor : 0.05
        let floorData = encodeAt(cgImage: work.cgImage, quality: floorSearchMin)

        if let floorData, floorData.count <= targetBytes {
            // Binary search [floorSearchMin, 0.98] for highest quality fitting targetBytes!
            var lo = floorSearchMin
            var hi = 0.98
            var bestData = floorData
            var bestQ = floorSearchMin

            let iterations = (format == .avif) ? 7 : 10
            for _ in 0..<iterations {
                try checkCancellation()
                let mid = (lo + hi) * 0.5
                if let d = encodeAt(cgImage: work.cgImage, quality: mid) {
                    if d.count <= targetBytes {
                        bestData = d
                        bestQ = mid
                        lo = mid
                    } else {
                        hi = mid
                    }
                } else {
                    hi = mid
                }
            }

            return guardAgainstLargerThanLossless(
                candidate: Candidate(
                    data: bestData,
                    format: format,
                    width: work.width,
                    height: work.height,
                    strategy: .qualitySearch(quality: bestQ)
                ),
                stage1: stage1Fallback
            )
        }

        // Full resolution could not fit at floorSearchMin.
        // Case 1: Resizing is NOT allowed -> return smallest valid image we can produce (quality 0.05).
        if !options.allowResizing {
            guard let minData = floorData ?? encodeAt(cgImage: work.cgImage, quality: 0.05) else {
                throw CompressionError.encodingFailed
            }
            return guardAgainstLargerThanLossless(
                candidate: Candidate(
                    data: minData,
                    format: format,
                    width: work.width,
                    height: work.height,
                    strategy: .qualitySearch(quality: 0.05)
                ),
                stage1: stage1Fallback
            )
        }

        // Case 2: Resizing IS allowed.
        // Also check if a moderately lower quality at full resolution (down to 0.42) fits cleanly so we can compare perceptual SSIM!
        onProgress?(0.65, L("阶段 3：寻找最佳分辨率与画质平衡…"))

        var fullResMediumCandidate: Candidate?
        let mediumFloor = format == .jpeg ? 0.42 : 0.35
        if let medData = encodeAt(cgImage: work.cgImage, quality: mediumFloor), medData.count <= targetBytes {
            var lo = mediumFloor
            var hi = highQualityFloor
            var bestD = medData
            var bestQ = mediumFloor
            for _ in 0..<7 {
                try checkCancellation()
                let mid = (lo + hi) * 0.5
                if let d = encodeAt(cgImage: work.cgImage, quality: mid), d.count <= targetBytes {
                    bestD = d
                    bestQ = mid
                    lo = mid
                } else {
                    hi = mid
                }
            }
            fullResMediumCandidate = Candidate(
                data: bestD,
                format: format,
                width: work.width,
                height: work.height,
                strategy: .qualitySearch(quality: bestQ)
            )
        }

        // Binary search largest scale factor in [minScale, 0.94] at crispResizeQuality
        let minEdgeAllowed = 32.0
        let origShort = Double(min(work.width, work.height))
        let minScale = max(0.05, min(0.15, minEdgeAllowed / max(origShort, 1.0)))

        var loScale = minScale
        var hiScale = 0.94
        var bestResized: (data: Data, width: Int, height: Int, scale: Double, quality: Double, cgImage: CGImage)?

        for _ in 0..<8 {
            try checkCancellation()
            let midScale = (loScale + hiScale) * 0.5
            let w = max(16, Int((Double(work.width) * midScale).rounded()))
            let h = max(16, Int((Double(work.height) * midScale).rounded()))
            guard let resized = ImageResizer.resize(
                rgbaPixels: work.rgbaPixels,
                srcWidth: work.width,
                srcHeight: work.height,
                dstWidth: w,
                dstHeight: h,
                colorSpace: work.colorSpace,
                hasAlpha: work.hasEffectiveAlpha
            ) else { continue }

            if let d = encodeAt(cgImage: resized.cgImage, quality: crispResizeQuality), d.count <= targetBytes {
                bestResized = (d, w, h, midScale, crispResizeQuality, resized.cgImage)
                loScale = midScale
            } else {
                hiScale = midScale
            }
        }

        // If we found a fitting scale, refine quality UPWARDS at that scale to squeeze maximum detail into targetBytes!
        var resizedCandidate: Candidate?
        if var best = bestResized {
            var qLo = best.quality
            var qHi = 0.96
            for _ in 0..<6 {
                try checkCancellation()
                let qMid = (qLo + qHi) * 0.5
                if let d = encodeAt(cgImage: best.cgImage, quality: qMid), d.count <= targetBytes {
                    best.data = d
                    best.quality = qMid
                    qLo = qMid
                } else {
                    qHi = qMid
                }
            }
            resizedCandidate = Candidate(
                data: best.data,
                format: format,
                width: best.width,
                height: best.height,
                strategy: .adaptiveResize(scale: best.scale, quality: best.quality, paletteColors: nil)
            )
        } else {
            // Extreme tiny targetBytes: try minScale with quality binary search down to 0.08
            let w = max(16, Int((Double(work.width) * minScale).rounded()))
            let h = max(16, Int((Double(work.height) * minScale).rounded()))
            if let resized = ImageResizer.resize(
                rgbaPixels: work.rgbaPixels,
                srcWidth: work.width,
                srcHeight: work.height,
                dstWidth: w,
                dstHeight: h,
                colorSpace: work.colorSpace,
                hasAlpha: work.hasEffectiveAlpha
            ) {
                var qLo = 0.05
                var qHi = crispResizeQuality
                var bestD = encodeAt(cgImage: resized.cgImage, quality: qLo)
                var bestQ = qLo
                if let initD = bestD, initD.count <= targetBytes {
                    for _ in 0..<6 {
                        try checkCancellation()
                        let qMid = (qLo + qHi) * 0.5
                        if let d = encodeAt(cgImage: resized.cgImage, quality: qMid), d.count <= targetBytes {
                            bestD = d
                            bestQ = qMid
                            qLo = qMid
                        } else {
                            qHi = qMid
                        }
                    }
                }
                if let d = bestD {
                    resizedCandidate = Candidate(
                        data: d,
                        format: format,
                        width: w,
                        height: h,
                        strategy: .adaptiveResize(scale: minScale, quality: bestQ, paletteColors: nil)
                    )
                }
            }
        }

        // Compare fullResMediumCandidate vs resizedCandidate by actual SSIM so we genuinely keep the best-looking image!
        switch (fullResMediumCandidate, resizedCandidate) {
        case (.some(let fullCand), .some(let resCand)):
            let fullReport = QualityMetrics.evaluate(original: loaded, compressedData: fullCand.data)
            let resReport = QualityMetrics.evaluate(original: loaded, compressedData: resCand.data)
            // Slightly prefer keeping original resolution if SSIM is essentially tied (within 0.01)
            let winner = (fullReport.ssim + 0.01 >= resReport.ssim) ? fullCand : resCand
            return guardAgainstLargerThanLossless(candidate: winner, stage1: stage1Fallback)

        case (.some(let fullCand), .none):
            return guardAgainstLargerThanLossless(candidate: fullCand, stage1: stage1Fallback)

        case (.none, .some(let resCand)):
            return guardAgainstLargerThanLossless(candidate: resCand, stage1: stage1Fallback)

        case (.none, .none):
            if let stage1Fallback { return stage1Fallback }
            throw CompressionError.encodingFailed
        }
    }

    // MARK: - Stage 2 & 3: PNG Pipeline (Quantization + Adaptive Resize)

    private func runPNGTargetPipeline(
        loaded: LoadedImage,
        work: WorkSurface,
        stage1Fallback: Candidate?,
        targetBytes: Int,
        options: CompressionOptions,
        onProgress: (@Sendable (Double, String) -> Void)?
    ) throws -> Candidate {
        func quantizeEncode(
            rgba: [UInt8],
            width: Int,
            height: Int,
            colors: Int,
            dither: Double
        ) -> Data? {
            let q = ColorQuantizer.quantize(
                rgbaPixels: rgba,
                width: width,
                height: height,
                maxColors: colors,
                hasAlpha: work.hasEffectiveAlpha,
                ditherStrength: dither
            )
            return PNGEncoder.encodeIndexed(
                indices: q.indices,
                palette: q.palette,
                width: width,
                height: height,
                iccProfileData: work.iccProfileData,
                isSRGB: work.isSRGB,
                preservedTextChunks: work.preservedPNGChunks
            )
        }

        // Stage 2a: 256-color palette with gentle clamped dithering (best near-lossless PNG)
        try checkCancellation()
        if let d256Dither = quantizeEncode(rgba: work.rgbaPixels, width: work.width, height: work.height, colors: 256, dither: 0.55),
           d256Dither.count <= targetBytes {
            return guardAgainstLargerThanLossless(
                candidate: Candidate(
                    data: d256Dither,
                    format: .png,
                    width: work.width,
                    height: work.height,
                    strategy: .paletteQuantization(colors: 256, dithered: true)
                ),
                stage1: stage1Fallback
            )
        }

        // Stage 2b: 256-color palette without dithering (dramatically higher deflate ratio, crisp flat graphics!)
        try checkCancellation()
        if let d256Clean = quantizeEncode(rgba: work.rgbaPixels, width: work.width, height: work.height, colors: 256, dither: 0.0),
           d256Clean.count <= targetBytes {
            return guardAgainstLargerThanLossless(
                candidate: Candidate(
                    data: d256Clean,
                    format: .png,
                    width: work.width,
                    height: work.height,
                    strategy: .paletteQuantization(colors: 256, dithered: false)
                ),
                stage1: stage1Fallback
            )
        }

        // Stage 2c: Binary search palette colors in [minColors, 240] (without dithering for size efficiency)
        let minColors = options.allowResizing ? 48 : 16
        let minColData = quantizeEncode(rgba: work.rgbaPixels, width: work.width, height: work.height, colors: minColors, dither: 0.0)

        if let minColData, minColData.count <= targetBytes {
            var lo = minColors
            var hi = 240
            var bestData = minColData
            var bestColors = minColors
            var bestDithered = false

            for _ in 0..<6 {
                try checkCancellation()
                let mid = (lo + hi) / 2
                if mid == lo || mid == hi { break }
                if let d = quantizeEncode(rgba: work.rgbaPixels, width: work.width, height: work.height, colors: mid, dither: 0.0),
                   d.count <= targetBytes {
                    bestData = d
                    bestColors = mid
                    lo = mid
                } else {
                    hi = mid
                }
            }

            // Check if adding mild dithering at bestColors still fits (smoother gradients!)
            if bestColors >= 64,
               let dithered = quantizeEncode(rgba: work.rgbaPixels, width: work.width, height: work.height, colors: bestColors, dither: 0.35),
               dithered.count <= targetBytes {
                bestData = dithered
                bestDithered = true
            }

            return guardAgainstLargerThanLossless(
                candidate: Candidate(
                    data: bestData,
                    format: .png,
                    width: work.width,
                    height: work.height,
                    strategy: .paletteQuantization(colors: bestColors, dithered: bestDithered)
                ),
                stage1: stage1Fallback
            )
        }

        // If resizing is disabled, return smallest quantized PNG (16 colors) or Stage 1 if smaller
        if !options.allowResizing {
            guard let fallbackData = minColData else {
                if let stage1Fallback { return stage1Fallback }
                throw CompressionError.encodingFailed
            }
            return guardAgainstLargerThanLossless(
                candidate: Candidate(
                    data: fallbackData,
                    format: .png,
                    width: work.width,
                    height: work.height,
                    strategy: .paletteQuantization(colors: minColors, dithered: false)
                ),
                stage1: stage1Fallback
            )
        }

        // Stage 3: Adaptive Lanczos Resizing + High-Fidelity PNG (try lossless first, then 256-color palette!)
        onProgress?(0.68, L("阶段 3：PNG 智能缩放与调色板优化…"))

        let origShort = Double(min(work.width, work.height))
        let minScale = max(0.05, min(0.15, 32.0 / max(origShort, 1.0)))
        var loScale = minScale
        var hiScale = 0.90

        var bestScaled: Candidate?

        for _ in 0..<7 {
            try checkCancellation()
            let midScale = (loScale + hiScale) * 0.5
            let w = max(16, Int((Double(work.width) * midScale).rounded()))
            let h = max(16, Int((Double(work.height) * midScale).rounded()))

            guard let resized = ImageResizer.resize(
                rgbaPixels: work.rgbaPixels,
                srcWidth: work.width,
                srcHeight: work.height,
                dstWidth: w,
                dstHeight: h,
                colorSpace: work.colorSpace,
                hasAlpha: work.hasEffectiveAlpha
            ) else { continue }

            // Try lossless PNG at this scale first? Only if small enough likely to fit, or check 256-color first (fast!)
            if let d256 = quantizeEncode(rgba: resized.rgbaPixels, width: w, height: h, colors: 256, dither: 0.40),
               d256.count <= targetBytes {
                bestScaled = Candidate(
                    data: d256,
                    format: .png,
                    width: w,
                    height: h,
                    strategy: .adaptiveResize(scale: midScale, quality: nil, paletteColors: 256)
                )
                loScale = midScale
            } else if let d256Clean = quantizeEncode(rgba: resized.rgbaPixels, width: w, height: h, colors: 256, dither: 0.0),
                      d256Clean.count <= targetBytes {
                bestScaled = Candidate(
                    data: d256Clean,
                    format: .png,
                    width: w,
                    height: h,
                    strategy: .adaptiveResize(scale: midScale, quality: nil, paletteColors: 256)
                )
                loScale = midScale
            } else {
                hiScale = midScale
            }
        }

        // If found a fitting scale with 256 colors, check if lossless PNG at that exact scale ALSO fits!
        if let found = bestScaled,
           let resized = ImageResizer.resize(
                rgbaPixels: work.rgbaPixels,
                srcWidth: work.width,
                srcHeight: work.height,
                dstWidth: found.width,
                dstHeight: found.height,
                colorSpace: work.colorSpace,
                hasAlpha: work.hasEffectiveAlpha
           ),
           let losslessScaled = PNGEncoder.encodeLossless(
                rgbaPixels: resized.rgbaPixels,
                width: found.width,
                height: found.height,
                hasEffectiveAlpha: work.hasEffectiveAlpha,
                isGrayscale: work.isGrayscale,
                exactPalette: nil,
                iccProfileData: work.iccProfileData,
                isSRGB: work.isSRGB
           ),
           losslessScaled.count <= targetBytes {
            let s = Double(found.width) / Double(work.width)
            return Candidate(
                data: losslessScaled,
                format: .png,
                width: found.width,
                height: found.height,
                strategy: .adaptiveResize(scale: s, quality: nil, paletteColors: nil)
            )
        }

        if let bestScaled {
            return guardAgainstLargerThanLossless(candidate: bestScaled, stage1: stage1Fallback)
        }

        // Extreme tiny target: minScale + 32 colors
        let w = max(16, Int((Double(work.width) * minScale).rounded()))
        let h = max(16, Int((Double(work.height) * minScale).rounded()))
        if let resized = ImageResizer.resize(
            rgbaPixels: work.rgbaPixels,
            srcWidth: work.width,
            srcHeight: work.height,
            dstWidth: w,
            dstHeight: h,
            colorSpace: work.colorSpace,
            hasAlpha: work.hasEffectiveAlpha
        ),
           let tiny = quantizeEncode(rgba: resized.rgbaPixels, width: w, height: h, colors: 32, dither: 0.0) {
            return guardAgainstLargerThanLossless(
                candidate: Candidate(
                    data: tiny,
                    format: .png,
                    width: w,
                    height: h,
                    strategy: .adaptiveResize(scale: minScale, quality: nil, paletteColors: 32)
                ),
                stage1: stage1Fallback
            )
        }

        if let minColData {
            return guardAgainstLargerThanLossless(
                candidate: Candidate(
                    data: minColData,
                    format: .png,
                    width: work.width,
                    height: work.height,
                    strategy: .paletteQuantization(colors: minColors, dithered: false)
                ),
                stage1: stage1Fallback
            )
        }

        if let stage1Fallback { return stage1Fallback }
        throw CompressionError.encodingFailed
    }

    // MARK: - Helpers

    private func guardAgainstLargerThanLossless(candidate: Candidate, stage1: Candidate?) -> Candidate {
        if let stage1, stage1.data.count <= candidate.data.count {
            return stage1
        }
        return candidate
    }

    private func pickBestSmartCandidate(
        evaluated: [(candidate: Candidate, report: QualityReport)],
        originalFormat: ImageFormat,
        targetBytes: Int?
    ) -> (candidate: Candidate, report: QualityReport) {
        let fitting: [(candidate: Candidate, report: QualityReport)]
        if let targetBytes {
            let within = evaluated.filter { $0.candidate.data.count <= targetBytes }
            fitting = within.isEmpty ? evaluated : within
        } else {
            fitting = evaluated
        }

        // If none fit targetBytes, pick the smallest byte count.
        if let targetBytes, evaluated.allSatisfy({ $0.candidate.data.count > targetBytes }) {
            return evaluated.min(by: { $0.candidate.data.count < $1.candidate.data.count })!
        }

        // Among candidates fitting targetBytes, maximize visual fidelity (SSIM),
        // giving a small tie-breaker bonus to pixel-lossless and preserving original format.
        return fitting.max { lhs, rhs in
            let lhsScore = smartFidelityScore(lhs.candidate, lhs.report, originalFormat: originalFormat)
            let rhsScore = smartFidelityScore(rhs.candidate, rhs.report, originalFormat: originalFormat)
            return lhsScore < rhsScore
        }!
    }

    private func smartFidelityScore(
        _ candidate: Candidate,
        _ report: QualityReport,
        originalFormat: ImageFormat
    ) -> Double {
        var score = report.ssim
        if report.isPixelLossless { score += 0.10 }
        if candidate.format == originalFormat { score += 0.004 }
        return score
    }

    private func finalizeResult(
        candidate: Candidate,
        loaded: LoadedImage,
        targetBytes: Int?,
        options: CompressionOptions,
        startTime: CFAbsoluteTime
    ) throws -> CompressionResult {
        let report: QualityReport = candidate.strategy == .originalKept && candidate.data == loaded.originalData
            ? .exact
            : QualityMetrics.evaluate(original: loaded, compressedData: candidate.data)

        if options.mode == .losslessOnly && !report.isPixelLossless {
            throw CompressionError.losslessUnavailable
        }
        let reached = targetBytes.map { candidate.data.count <= $0 } ?? true
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        let note = buildUserNote(candidate: candidate, loaded: loaded, reachedTarget: reached, isExact: report.isPixelLossless, options: options)

        return CompressionResult(
            outputData: candidate.data,
            outputFormat: candidate.format,
            originalBytes: loaded.info.byteCount,
            compressedBytes: candidate.data.count,
            targetBytes: targetBytes,
            originalWidth: loaded.info.width,
            originalHeight: loaded.info.height,
            outputWidth: candidate.width,
            outputHeight: candidate.height,
            strategy: candidate.strategy,
            qualityReport: report,
            reachedTarget: reached,
            elapsedSeconds: elapsed,
            note: note
        )
    }

    private func buildUserNote(
        candidate: Candidate,
        loaded: LoadedImage,
        reachedTarget: Bool,
        isExact: Bool,
        options: CompressionOptions
    ) -> String? {
        var notes: [String] = []
        if !reachedTarget {
            if !options.allowResizing {
                notes.append(L("保持原尺寸下已达最小体积，可开启「允许智能缩放」或切换为「智能最优格式 / HEIC / AVIF」进一步压缩。"))
            } else {
                notes.append(L("目标体积过小，当前已输出保证画面可读性的最小体积。"))
            }
        } else if options.mode == .targetSize, isExact, loaded.info.byteCount <= options.targetBytes {
            if candidate.strategy == .originalKept {
                notes.append(L("原图已小于目标体积，已 100% 原样保留。"))
            } else if candidate.data.count < loaded.info.byteCount {
                notes.append(L("原图已小于目标体积，已为您完成 100% 无损瘦身。"))
            }
        } else if options.mode == .targetSize, options.formatPolicy == .smartAuto, candidate.format != loaded.info.format {
            notes.append(L("已自动选择 {0} 格式，在目标体积内获得最高清晰度。", candidate.format.displayName))
        }

        if loaded.info.hasC2PA && candidate.strategy != .originalKept {
            notes.append(L("注意：原图包含 C2PA 来源凭证，重新编码/修改容器会使原有密码学签名失效，未复制失效签名。"))
        }
        return notes.isEmpty ? nil : notes.joined(separator: " ")
    }

    private func describePNGLosslessDetail(_ work: WorkSurface) -> String {
        if let pal = work.exactPalette, pal.count <= 256 {
            return L("精确 {0} 色索引 + Zlib-9", pal.count)
        }
        if work.isGrayscale {
            return work.hasEffectiveAlpha ? L("灰度透明通道 + Zlib-9") : L("无损灰度优化 + Zlib-9")
        }
        if !work.hasEffectiveAlpha {
            return L("优化 RGB 滤波 + Zlib-9")
        }
        return L("自适应滤波 + Zlib-9")
    }

    private func isStandardSRGB(_ colorSpace: CGColorSpace) -> Bool {
        guard let name = colorSpace.name as String? else { return false }
        return name == (CGColorSpace.sRGB as String)
    }

    private func checkCancellation() throws {
        if Task.isCancelled {
            throw CompressionError.cancelled
        }
    }
}
