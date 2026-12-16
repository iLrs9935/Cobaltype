import Foundation

public enum ImageServiceError: Error, LocalizedError, Sendable {
    case fileNotFound(String)
    case noImagesFound
    case writeFailed(String, String)
    case invalidFormatOption(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            return L("找不到文件或目录：{0}", path)
        case .noImagesFound:
            return L("未找到任何支持的图片文件。")
        case .writeFailed(let path, let reason):
            return L("写入输出文件失败 ({0})：{1}", path, reason)
        case .invalidFormatOption(let value):
            return L("不支持的格式选项 '{0}'。压缩支持：original、auto、jpeg、png、heic、avif；转换支持：jpeg、png、heic、avif、tiff、bmp。", value)
        }
    }
}

/// Structured inspection report shared by CLI (`--json`) and MCP (`inspect_image`).
public struct ImageInspectReport: Codable, Sendable, Equatable {
    public let path: String
    public let format: String
    public let byteCount: Int
    public let formattedSize: String
    public let width: Int
    public let height: Int
    public let orientation: UInt32
    public let hasAlphaChannel: Bool
    public let hasEffectiveAlpha: Bool
    public let isGrayscale: Bool
    public let exactPaletteColors: Int?
    public let colorProfile: String?
    public let hasMetadata: Bool
    public let bitsPerComponent: Int?
    public let isWideGamut: Bool?
    public let isHDR: Bool?
    public let frameCount: Int?
    public let hasC2PA: Bool?
    public let hasPrivacyMetadata: Bool?
    public let hasProvenanceMetadata: Bool?

    enum CodingKeys: String, CodingKey {
        case path
        case format
        case byteCount = "byte_count"
        case formattedSize = "formatted_size"
        case width
        case height
        case orientation
        case hasAlphaChannel = "has_alpha_channel"
        case hasEffectiveAlpha = "has_effective_alpha"
        case isGrayscale = "is_grayscale"
        case exactPaletteColors = "exact_palette_colors"
        case colorProfile = "color_profile"
        case hasMetadata = "has_metadata"
        case bitsPerComponent = "bits_per_component"
        case isWideGamut = "is_wide_gamut"
        case isHDR = "is_hdr"
        case frameCount = "frame_count"
        case hasC2PA = "has_c2pa"
        case hasPrivacyMetadata = "has_privacy_metadata"
        case hasProvenanceMetadata = "has_provenance_metadata"
    }
}

/// Structured single-file compression report shared by CLI and MCP (`compress_image`).
public struct FileCompressionReport: Codable, Sendable, Equatable {
    public let inputPath: String
    public let outputPath: String
    public let inputFormat: String
    public let outputFormat: String
    public let originalBytes: Int
    public let compressedBytes: Int
    public let targetBytes: Int?
    public let originalSizeFormatted: String
    public let compressedSizeFormatted: String
    public let savingsPercent: Double
    public let reachedTarget: Bool
    public let isPixelLossless: Bool
    public let fidelityTier: String
    public let fidelityLabel: String
    public let ssim: Double
    public let psnrDb: Double?
    public let strategy: String
    public let originalWidth: Int
    public let originalHeight: Int
    public let outputWidth: Int
    public let outputHeight: Int
    public let isResized: Bool
    public let elapsedMs: Int
    public let note: String?

    enum CodingKeys: String, CodingKey {
        case inputPath = "input_path"
        case outputPath = "output_path"
        case inputFormat = "input_format"
        case outputFormat = "output_format"
        case originalBytes = "original_bytes"
        case compressedBytes = "compressed_bytes"
        case targetBytes = "target_bytes"
        case originalSizeFormatted = "original_size_formatted"
        case compressedSizeFormatted = "compressed_size_formatted"
        case savingsPercent = "savings_percent"
        case reachedTarget = "reached_target"
        case isPixelLossless = "is_pixel_lossless"
        case fidelityTier = "fidelity_tier"
        case fidelityLabel = "fidelity_label"
        case ssim
        case psnrDb = "psnr_db"
        case strategy
        case originalWidth = "original_width"
        case originalHeight = "original_height"
        case outputWidth = "output_width"
        case outputHeight = "output_height"
        case isResized = "is_resized"
        case elapsedMs = "elapsed_ms"
        case note
    }
}

/// Per-file failure entry in a batch run.
public struct BatchFileFailure: Codable, Sendable, Equatable {
    public let inputPath: String
    public let error: String

    enum CodingKeys: String, CodingKey {
        case inputPath = "input_path"
        case error
    }
}

/// Structured batch compression summary shared by CLI and MCP (`compress_batch`).
public struct BatchCompressionReport: Codable, Sendable, Equatable {
    public let totalFiles: Int
    public let succeededCount: Int
    public let failedCount: Int
    public let reachedTargetCount: Int
    public let totalOriginalBytes: Int
    public let totalCompressedBytes: Int
    public let totalOriginalFormatted: String
    public let totalCompressedFormatted: String
    public let totalSavingsPercent: Double
    public let elapsedMs: Int
    public let results: [FileCompressionReport]
    public let failures: [BatchFileFailure]

    enum CodingKeys: String, CodingKey {
        case totalFiles = "total_files"
        case succeededCount = "succeeded_count"
        case failedCount = "failed_count"
        case reachedTargetCount = "reached_target_count"
        case totalOriginalBytes = "total_original_bytes"
        case totalCompressedBytes = "total_compressed_bytes"
        case totalOriginalFormatted = "total_original_formatted"
        case totalCompressedFormatted = "total_compressed_formatted"
        case totalSavingsPercent = "total_savings_percent"
        case elapsedMs = "elapsed_ms"
        case results
        case failures
    }
}

/// Structured single-file report for Resize, Convert, and Crop/Transform operations.
public struct OperationFileReport: Codable, Sendable, Equatable {
    public let operation: String
    public let inputPath: String
    public let outputPath: String
    public let inputFormat: String
    public let outputFormat: String
    public let originalBytes: Int
    public let outputBytes: Int
    public let originalSizeFormatted: String
    public let outputSizeFormatted: String
    public let originalWidth: Int
    public let originalHeight: Int
    public let outputWidth: Int
    public let outputHeight: Int
    public let summary: String
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case operation
        case inputPath = "input_path"
        case outputPath = "output_path"
        case inputFormat = "input_format"
        case outputFormat = "output_format"
        case originalBytes = "original_bytes"
        case outputBytes = "output_bytes"
        case originalSizeFormatted = "original_size_formatted"
        case outputSizeFormatted = "output_size_formatted"
        case originalWidth = "original_width"
        case originalHeight = "original_height"
        case outputWidth = "output_width"
        case outputHeight = "output_height"
        case summary
        case elapsedMs = "elapsed_ms"
    }
}

/// Structured batch summary for Resize, Convert, and Crop/Transform operations.
public struct BatchOperationReport: Codable, Sendable, Equatable {
    public let operation: String
    public let totalFiles: Int
    public let succeededCount: Int
    public let failedCount: Int
    public let totalOriginalBytes: Int
    public let totalOutputBytes: Int
    public let totalOriginalFormatted: String
    public let totalOutputFormatted: String
    public let elapsedMs: Int
    public let results: [OperationFileReport]
    public let failures: [BatchFileFailure]

    enum CodingKeys: String, CodingKey {
        case operation
        case totalFiles = "total_files"
        case succeededCount = "succeeded_count"
        case failedCount = "failed_count"
        case totalOriginalBytes = "total_original_bytes"
        case totalOutputBytes = "total_output_bytes"
        case totalOriginalFormatted = "total_original_formatted"
        case totalOutputFormatted = "total_output_formatted"
        case elapsedMs = "elapsed_ms"
        case results
        case failures
    }
}

/// Shared disk-level image inspection and compression service used by both CLI and MCP server.
public struct ImageProcessingService: Sendable {
    public static let supportedInputExtensions: Set<String> = [
        "jpg", "jpeg", "jpe", "png", "heic", "heif", "avif",
        "webp", "tif", "tiff", "bmp", "gif", "dng", "cr2", "cr3", "nef", "arw"
    ]

    private let engine = CompressionEngine()
    private let opsEngine = ImageOperationsEngine()

    public init() {}

    /// Parse explicit output format (`jpeg`, `jpg`, `png`, `heic`, `avif`, `tiff`, `tif`, `bmp`).
    public static func parseOutputFormat(_ raw: String) throws -> ImageFormat {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "jpeg", "jpg": return .jpeg
        case "png": return .png
        case "heic", "heif": return .heic
        case "avif": return .avif
        case "tiff", "tif": return .tiff
        case "bmp": return .bmp
        default: throw ImageServiceError.invalidFormatOption(raw)
        }
    }

    /// Parse string format policy (`original`, `auto`, `jpeg`, `jpg`, `png`, `heic`, `avif`).
    public static func parseFormatPolicy(_ raw: String) throws -> OutputFormatPolicy {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "original", "keep", "keep_original", "same":
            return .keepOriginal
        case "auto", "smart", "smart_auto":
            return .smartAuto
        case "jpeg", "jpg":
            return .fixed(.jpeg)
        case "png":
            return .fixed(.png)
        case "heic", "heif":
            return .fixed(.heic)
        case "avif":
            return .fixed(.avif)
        default:
            throw ImageServiceError.invalidFormatOption(raw)
        }
    }

    /// Inspect an image file on disk.
    public func inspectFile(at path: String) throws -> ImageInspectReport {
        let url = resolveURL(path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImageServiceError.fileNotFound(url.path)
        }
        let data = try Data(contentsOf: url)
        let loaded = try ImageLoader.load(data: data)
        let info = loaded.info

        return ImageInspectReport(
            path: url.path,
            format: info.format.rawValue,
            byteCount: info.byteCount,
            formattedSize: ByteSizeParser.format(info.byteCount),
            width: info.width,
            height: info.height,
            orientation: info.orientation,
            hasAlphaChannel: info.hasAlphaChannel,
            hasEffectiveAlpha: info.hasEffectiveAlpha,
            isGrayscale: info.isGrayscale,
            exactPaletteColors: loaded.exactPalette?.count,
            colorProfile: info.colorProfileName,
            hasMetadata: info.hasMetadata,
            bitsPerComponent: info.bitsPerComponent,
            isWideGamut: info.isWideGamut,
            isHDR: info.isHDR,
            frameCount: info.frameCount,
            hasC2PA: info.hasC2PA,
            hasPrivacyMetadata: info.hasPrivacyMetadata,
            hasProvenanceMetadata: info.hasProvenanceMetadata
        )
    }

    /// Compress a single file and save it to disk.
    public func compressFile(
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil,
        suffix: String = "_compressed",
        inPlace: Bool = false,
        options: CompressionOptions
    ) throws -> FileCompressionReport {
        let inputURL = resolveURL(inputPath)
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            throw ImageServiceError.fileNotFound(inputURL.path)
        }

        let rawData = try Data(contentsOf: inputURL)
        let loaded = try ImageLoader.load(data: rawData)
        let result = try engine.compress(loaded: loaded, options: options)

        var destinationURL = try resolveDestinationURL(
            inputURL: inputURL,
            outputPath: outputPath,
            outputDir: outputDir,
            suffix: suffix,
            inPlace: inPlace,
            outputFormat: result.outputFormat
        )

        try ensureParentDirectory(for: destinationURL)
        do {
            destinationURL = try OutputWriter.write(
                result.outputData, to: destinationURL,
                replace: inPlace || outputPath.map { !$0.isEmpty && resolveURL($0).path == destinationURL.path } == true
            )
        } catch {
            throw ImageServiceError.writeFailed(destinationURL.path, error.localizedDescription)
        }

        let savingsPct = ((result.savingsRatio * 1000.0).rounded() / 10.0)
        let psnrValue: Double? = result.qualityReport.psnr.isFinite
            ? ((result.qualityReport.psnr * 10.0).rounded() / 10.0)
            : nil

        return FileCompressionReport(
            inputPath: inputURL.path,
            outputPath: destinationURL.path,
            inputFormat: loaded.info.format.rawValue,
            outputFormat: result.outputFormat.rawValue,
            originalBytes: result.originalBytes,
            compressedBytes: result.compressedBytes,
            targetBytes: result.targetBytes,
            originalSizeFormatted: ByteSizeParser.format(result.originalBytes),
            compressedSizeFormatted: ByteSizeParser.format(result.compressedBytes),
            savingsPercent: savingsPct,
            reachedTarget: result.reachedTarget,
            isPixelLossless: result.qualityReport.isPixelLossless,
            fidelityTier: result.fidelityTier.rawValue,
            fidelityLabel: result.fidelityTier.label,
            ssim: (result.qualityReport.ssim * 10000.0).rounded() / 10000.0,
            psnrDb: psnrValue,
            strategy: result.strategy.summary,
            originalWidth: result.originalWidth,
            originalHeight: result.originalHeight,
            outputWidth: result.outputWidth,
            outputHeight: result.outputHeight,
            isResized: result.isResized,
            elapsedMs: Int((result.elapsedSeconds * 1000.0).rounded()),
            note: result.note
        )
    }

    /// Expand file and directory paths into a deduplicated, sorted list of image URLs.
    public func expandInputPaths(_ paths: [String], recursive: Bool) throws -> [URL] {
        let fm = FileManager.default
        var seen = Set<String>()
        var result: [URL] = []

        for raw in paths {
            let url = resolveURL(raw)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else {
                throw ImageServiceError.fileNotFound(url.path)
            }

            if isDir.boolValue {
                if recursive {
                    if let enumerator = fm.enumerator(
                        at: url,
                        includingPropertiesForKeys: [.isRegularFileKey],
                        options: [.skipsHiddenFiles]
                    ) {
                        for case let itemURL as URL in enumerator {
                            let ext = itemURL.pathExtension.lowercased()
                            if Self.supportedInputExtensions.contains(ext), seen.insert(itemURL.path).inserted {
                                result.append(itemURL)
                            }
                        }
                    }
                } else {
                    let contents = try fm.contentsOfDirectory(
                        at: url,
                        includingPropertiesForKeys: [.isRegularFileKey],
                        options: [.skipsHiddenFiles]
                    )
                    for itemURL in contents {
                        let ext = itemURL.pathExtension.lowercased()
                        if Self.supportedInputExtensions.contains(ext), seen.insert(itemURL.path).inserted {
                            result.append(itemURL)
                        }
                    }
                }
            } else {
                if seen.insert(url.path).inserted {
                    result.append(url)
                }
            }
        }

        result.sort { $0.path < $1.path }
        return result
    }

    /// Compress multiple files or directories in parallel with bounded concurrency.
    public func compressBatch(
        inputPaths: [String],
        outputDir: String? = nil,
        suffix: String = "_compressed",
        recursive: Bool = false,
        inPlace: Bool = false,
        maxConcurrency: Int = ProcessInfo.processInfo.activeProcessorCount,
        options: CompressionOptions
    ) async throws -> BatchCompressionReport {
        let start = CFAbsoluteTimeGetCurrent()
        let fileURLs = try expandInputPaths(inputPaths, recursive: recursive)
        guard !fileURLs.isEmpty else {
            throw ImageServiceError.noImagesFound
        }

        let limit = max(1, min(maxConcurrency, fileURLs.count))
        let service = self

        enum JobOutcome: Sendable {
            case success(Int, FileCompressionReport)
            case failure(Int, BatchFileFailure)
        }

        var outcomes: [JobOutcome] = []
        outcomes.reserveCapacity(fileURLs.count)

        await withTaskGroup(of: JobOutcome.self) { group in
            var nextIndex = 0

            func enqueue(_ idx: Int) {
                let url = fileURLs[idx]
                group.addTask {
                    do {
                        let report = try await CobaltypeBlockingExecutor.run {
                            try service.compressFile(
                                inputPath: url.path,
                                outputPath: nil,
                                outputDir: outputDir,
                                suffix: suffix,
                                inPlace: inPlace,
                                options: options
                            )
                        }
                        return .success(idx, report)
                    } catch {
                        return .failure(idx, BatchFileFailure(inputPath: url.path, error: error.localizedDescription))
                    }
                }
            }

            while nextIndex < limit {
                enqueue(nextIndex)
                nextIndex += 1
            }

            while let done = await group.next() {
                outcomes.append(done)
                if nextIndex < fileURLs.count {
                    enqueue(nextIndex)
                    nextIndex += 1
                }
            }
        }

        // Restore deterministic input order
        var indexedResults: [(Int, FileCompressionReport)] = []
        var indexedFailures: [(Int, BatchFileFailure)] = []
        for outcome in outcomes {
            switch outcome {
            case .success(let idx, let report): indexedResults.append((idx, report))
            case .failure(let idx, let failure): indexedFailures.append((idx, failure))
            }
        }
        let sortedResults = indexedResults.sorted(by: { $0.0 < $1.0 }).map(\.1)
        let sortedFailures = indexedFailures.sorted(by: { $0.0 < $1.0 }).map(\.1)

        let totalOrig = sortedResults.reduce(0) { $0 + $1.originalBytes }
        let totalComp = sortedResults.reduce(0) { $0 + $1.compressedBytes }
        let reachedCount = sortedResults.filter(\.reachedTarget).count
        let totalSavings = totalOrig > 0
            ? ((Double(totalOrig - totalComp) / Double(totalOrig) * 1000.0).rounded() / 10.0)
            : 0.0
        let elapsedMs = Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())

        return BatchCompressionReport(
            totalFiles: fileURLs.count,
            succeededCount: sortedResults.count,
            failedCount: sortedFailures.count,
            reachedTargetCount: reachedCount,
            totalOriginalBytes: totalOrig,
            totalCompressedBytes: totalComp,
            totalOriginalFormatted: ByteSizeParser.format(totalOrig),
            totalCompressedFormatted: ByteSizeParser.format(totalComp),
            totalSavingsPercent: totalSavings,
            elapsedMs: elapsedMs,
            results: sortedResults,
            failures: sortedFailures
        )
    }

    // MARK: - Resize / Convert / Transform Single & Batch

    public func resizeFile(
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil,
        suffix: String = "_resized",
        inPlace: Bool = false,
        options: ResizeOptions
    ) throws -> OperationFileReport {
        try runOperationOnFile(
            inputPath: inputPath,
            outputPath: outputPath,
            outputDir: outputDir,
            suffix: suffix,
            inPlace: inPlace
        ) { loaded in
            try opsEngine.resize(loaded: loaded, options: options)
        }
    }

    public func convertFile(
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil,
        suffix: String = "",
        inPlace: Bool = false,
        options: ConvertOptions
    ) throws -> OperationFileReport {
        // When converting formats, default to clean sibling `<stem>.<newExt>` if extension differs;
        // if same format and not inPlace, append `_converted` to avoid clobbering input unexpectedly.
        let resolvedSuffix = suffix
        return try runOperationOnFile(
            inputPath: inputPath,
            outputPath: outputPath,
            outputDir: outputDir,
            suffix: resolvedSuffix,
            inPlace: inPlace,
            allowEmptySuffixWhenFormatChanges: true
        ) { loaded in
            try opsEngine.convert(loaded: loaded, options: options)
        }
    }

    public func transformFile(
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil,
        suffix: String = "_edited",
        inPlace: Bool = false,
        options: TransformOptions
    ) throws -> OperationFileReport {
        try runOperationOnFile(
            inputPath: inputPath,
            outputPath: outputPath,
            outputDir: outputDir,
            suffix: suffix,
            inPlace: inPlace
        ) { loaded in
            try opsEngine.transform(loaded: loaded, options: options)
        }
    }

    public func resizeBatch(
        inputPaths: [String],
        outputDir: String? = nil,
        suffix: String = "_resized",
        recursive: Bool = false,
        inPlace: Bool = false,
        maxConcurrency: Int = ProcessInfo.processInfo.activeProcessorCount,
        options: ResizeOptions
    ) async throws -> BatchOperationReport {
        try await runOperationBatch(
            operation: "resize",
            inputPaths: inputPaths,
            recursive: recursive,
            maxConcurrency: maxConcurrency
        ) { url in
            try self.resizeFile(
                inputPath: url.path,
                outputPath: nil,
                outputDir: outputDir,
                suffix: suffix,
                inPlace: inPlace,
                options: options
            )
        }
    }

    public func convertBatch(
        inputPaths: [String],
        outputDir: String? = nil,
        suffix: String = "",
        recursive: Bool = false,
        inPlace: Bool = false,
        maxConcurrency: Int = ProcessInfo.processInfo.activeProcessorCount,
        options: ConvertOptions
    ) async throws -> BatchOperationReport {
        try await runOperationBatch(
            operation: "convert",
            inputPaths: inputPaths,
            recursive: recursive,
            maxConcurrency: maxConcurrency
        ) { url in
            try self.convertFile(
                inputPath: url.path,
                outputPath: nil,
                outputDir: outputDir,
                suffix: suffix,
                inPlace: inPlace,
                options: options
            )
        }
    }

    public func transformBatch(
        inputPaths: [String],
        outputDir: String? = nil,
        suffix: String = "_edited",
        recursive: Bool = false,
        inPlace: Bool = false,
        maxConcurrency: Int = ProcessInfo.processInfo.activeProcessorCount,
        options: TransformOptions
    ) async throws -> BatchOperationReport {
        try await runOperationBatch(
            operation: "transform",
            inputPaths: inputPaths,
            recursive: recursive,
            maxConcurrency: maxConcurrency
        ) { url in
            try self.transformFile(
                inputPath: url.path,
                outputPath: nil,
                outputDir: outputDir,
                suffix: suffix,
                inPlace: inPlace,
                options: options
            )
        }
    }

    private func runOperationOnFile(
        inputPath: String,
        outputPath: String?,
        outputDir: String?,
        suffix: String,
        inPlace: Bool,
        allowEmptySuffixWhenFormatChanges: Bool = false,
        execute: (LoadedImage) throws -> ImageOperationResult
    ) throws -> OperationFileReport {
        let inputURL = resolveURL(inputPath)
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            throw ImageServiceError.fileNotFound(inputURL.path)
        }
        let rawData = try Data(contentsOf: inputURL)
        let loaded = try ImageLoader.load(data: rawData)
        let res = try execute(loaded)

        let effectiveSuffix: String
        if allowEmptySuffixWhenFormatChanges && suffix.isEmpty && !inPlace {
            let srcExt = inputURL.pathExtension.lowercased()
            let dstExt = res.outputFormat.fileExtension.lowercased()
            let sameExt = srcExt == dstExt || (srcExt == "jpeg" && dstExt == "jpg") || (srcExt == "jpg" && dstExt == "jpeg")
            effectiveSuffix = (sameExt && outputDir == nil) ? "_converted" : ""
        } else {
            effectiveSuffix = suffix
        }

        var destinationURL = try resolveDestinationURL(
            inputURL: inputURL,
            outputPath: outputPath,
            outputDir: outputDir,
            suffix: effectiveSuffix,
            inPlace: inPlace,
            outputFormat: res.outputFormat,
            allowEmptySuffix: allowEmptySuffixWhenFormatChanges
        )
        try ensureParentDirectory(for: destinationURL)
        do {
            destinationURL = try OutputWriter.write(
                res.outputData, to: destinationURL,
                replace: inPlace || outputPath.map { !$0.isEmpty && resolveURL($0).path == destinationURL.path } == true
            )
        } catch {
            throw ImageServiceError.writeFailed(destinationURL.path, error.localizedDescription)
        }

        return OperationFileReport(
            operation: res.operation,
            inputPath: inputURL.path,
            outputPath: destinationURL.path,
            inputFormat: loaded.info.format.rawValue,
            outputFormat: res.outputFormat.rawValue,
            originalBytes: res.originalBytes,
            outputBytes: res.outputBytes,
            originalSizeFormatted: ByteSizeParser.format(res.originalBytes),
            outputSizeFormatted: ByteSizeParser.format(res.outputBytes),
            originalWidth: res.originalWidth,
            originalHeight: res.originalHeight,
            outputWidth: res.outputWidth,
            outputHeight: res.outputHeight,
            summary: res.summary,
            elapsedMs: Int((res.elapsedSeconds * 1000.0).rounded())
        )
    }

    private func runOperationBatch(
        operation: String,
        inputPaths: [String],
        recursive: Bool,
        maxConcurrency: Int,
        worker: @escaping @Sendable (URL) throws -> OperationFileReport
    ) async throws -> BatchOperationReport {
        let start = CFAbsoluteTimeGetCurrent()
        let fileURLs = try expandInputPaths(inputPaths, recursive: recursive)
        guard !fileURLs.isEmpty else {
            throw ImageServiceError.noImagesFound
        }

        let limit = max(1, min(maxConcurrency, fileURLs.count))

        enum Outcome: Sendable {
            case success(Int, OperationFileReport)
            case failure(Int, BatchFileFailure)
        }

        var outcomes: [Outcome] = []
        outcomes.reserveCapacity(fileURLs.count)

        await withTaskGroup(of: Outcome.self) { group in
            var nextIdx = 0

            func enqueue(_ idx: Int) {
                let url = fileURLs[idx]
                group.addTask {
                    do {
                        return .success(idx, try await CobaltypeBlockingExecutor.run { try worker(url) })
                    } catch {
                        return .failure(idx, BatchFileFailure(inputPath: url.path, error: error.localizedDescription))
                    }
                }
            }

            while nextIdx < limit {
                enqueue(nextIdx)
                nextIdx += 1
            }
            while let done = await group.next() {
                outcomes.append(done)
                if nextIdx < fileURLs.count {
                    enqueue(nextIdx)
                    nextIdx += 1
                }
            }
        }

        var indexedResults: [(Int, OperationFileReport)] = []
        var indexedFailures: [(Int, BatchFileFailure)] = []
        for o in outcomes {
            switch o {
            case .success(let idx, let rep): indexedResults.append((idx, rep))
            case .failure(let idx, let fail): indexedFailures.append((idx, fail))
            }
        }
        let sortedResults = indexedResults.sorted { $0.0 < $1.0 }.map(\.1)
        let sortedFailures = indexedFailures.sorted { $0.0 < $1.0 }.map(\.1)

        let totalOrig = sortedResults.reduce(0) { $0 + $1.originalBytes }
        let totalOut = sortedResults.reduce(0) { $0 + $1.outputBytes }
        let elapsedMs = Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())

        return BatchOperationReport(
            operation: operation,
            totalFiles: fileURLs.count,
            succeededCount: sortedResults.count,
            failedCount: sortedFailures.count,
            totalOriginalBytes: totalOrig,
            totalOutputBytes: totalOut,
            totalOriginalFormatted: ByteSizeParser.format(totalOrig),
            totalOutputFormatted: ByteSizeParser.format(totalOut),
            elapsedMs: elapsedMs,
            results: sortedResults,
            failures: sortedFailures
        )
    }

    // MARK: - Path Resolution Helpers

    private func resolveURL(_ path: String) -> URL {
        let expanded = (path as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") {
            return URL(fileURLWithPath: expanded).standardizedFileURL
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        return cwd.appendingPathComponent(expanded).standardizedFileURL
    }

    private func resolveDestinationURL(
        inputURL: URL,
        outputPath: String?,
        outputDir: String?,
        suffix: String,
        inPlace: Bool,
        outputFormat: ImageFormat,
        allowEmptySuffix: Bool = false
    ) throws -> URL {
        if let outputPath, !outputPath.isEmpty {
            let candidate = resolveURL(outputPath)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDir), isDir.boolValue {
                let name = makeOutputFilename(from: inputURL, suffix: suffix, ext: outputFormat.fileExtension, allowEmptySuffix: allowEmptySuffix)
                return candidate.appendingPathComponent(name)
            }
            return candidate
        }

        if let outputDir, !outputDir.isEmpty {
            let dirURL = resolveURL(outputDir)
            let stem = inputURL.deletingPathExtension().lastPathComponent
            let cleanSuffix = inPlace ? "" : suffix
            let fileName = "\(stem)\(cleanSuffix).\(outputFormat.fileExtension)"
            return dirURL.appendingPathComponent(fileName)
        }

        if inPlace {
            let inputExt = inputURL.pathExtension.lowercased()
            let targetExt = outputFormat.fileExtension.lowercased()
            // Keep exact path if format matches (or equivalent jpg/jpeg)
            let sameExt = inputExt == targetExt
                || (inputExt == "jpeg" && targetExt == "jpg")
                || (inputExt == "jpg" && targetExt == "jpeg")
            if sameExt {
                return inputURL
            }
            return inputURL.deletingPathExtension().appendingPathExtension(outputFormat.fileExtension)
        }

        let parent = inputURL.deletingLastPathComponent()
        let fileName = makeOutputFilename(from: inputURL, suffix: suffix, ext: outputFormat.fileExtension, allowEmptySuffix: allowEmptySuffix)
        return parent.appendingPathComponent(fileName)
    }

    private func makeOutputFilename(from inputURL: URL, suffix: String, ext: String, allowEmptySuffix: Bool = false) -> String {
        let stem = inputURL.deletingPathExtension().lastPathComponent
        let effectiveSuffix = (suffix.isEmpty && !allowEmptySuffix) ? "_compressed" : suffix
        return "\(stem)\(effectiveSuffix).\(ext)"
    }

    private func ensureParentDirectory(for fileURL: URL) throws {
        let dir = fileURL.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }
}
