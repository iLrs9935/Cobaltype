import Foundation

// MARK: - Unified Codable Disk-Level Reports Shared by GUI, CLI (--json), and MCP

public struct RedactFileReport: Equatable, Sendable, Codable {
    public let mode: String // "scan" | "redact"
    public let inputPath: String
    public let outputPath: String?
    public let outputFormat: String?
    public let width: Int
    public let height: Int
    public let detectedRegions: [SensitiveRegion]
    public let appliedRegionCount: Int
    public let metadataAudit: MetadataAuditSummary
    public let verification: RedactionVerificationReport?
    public let provenanceAdvisory: ProvenanceImpactAdvisory?
    public let warnings: [String]
    public let disclaimer: String
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case mode
        case inputPath = "input_path"
        case outputPath = "output_path"
        case outputFormat = "output_format"
        case width, height
        case detectedRegions = "detected_regions"
        case appliedRegionCount = "applied_region_count"
        case metadataAudit = "metadata_audit"
        case verification
        case provenanceAdvisory = "provenance_advisory"
        case warnings, disclaimer
        case elapsedMs = "elapsed_ms"
    }
}

public struct CutoutFileReport: Equatable, Sendable, Codable {
    public let mode: String // "detect" | "cutout"
    public let supported: Bool
    public let inputPath: String
    public let outputPath: String?
    public let outputFormat: String?
    public let width: Int
    public let height: Int
    public let outputBytes: Int?
    public let detectedInstances: [DetectedSubjectInstance]
    public let selectedInstances: [Int]
    public let trimmedRect: PixelCropRect?
    public let provenanceAdvisory: ProvenanceImpactAdvisory?
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case mode, supported
        case inputPath = "input_path"
        case outputPath = "output_path"
        case outputFormat = "output_format"
        case width, height
        case outputBytes = "output_bytes"
        case detectedInstances = "detected_instances"
        case selectedInstances = "selected_instances"
        case trimmedRect = "trimmed_rect"
        case provenanceAdvisory = "provenance_advisory"
        case elapsedMs = "elapsed_ms"
    }
}

public struct StudioAssetReport: Equatable, Sendable, Codable {
    public let inputPath: String
    public let outputPath: String
    public let outputFormat: String
    public let templateName: String
    public let width: Int
    public let height: Int
    public let outputBytes: Int
    public let formattedSize: String
    public let provenanceAdvisory: ProvenanceImpactAdvisory
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case inputPath = "input_path"
        case outputPath = "output_path"
        case outputFormat = "output_format"
        case templateName = "template_name"
        case width, height
        case outputBytes = "output_bytes"
        case formattedSize = "formatted_size"
        case provenanceAdvisory = "provenance_advisory"
        case elapsedMs = "elapsed_ms"
    }
}

public struct SmartCropFileReport: Equatable, Sendable, Codable {
    public let mode: String // "detect" | "crop"
    public let inputPath: String
    public let outputPath: String?
    public let outputFormat: String?
    public let originalWidth: Int
    public let originalHeight: Int
    public let outputWidth: Int
    public let outputHeight: Int
    public let outputBytes: Int?
    public let appliedStrategy: String?
    public let chosenCropRect: PixelCropRect?
    public let subjectCoverageRatio: Double?
    public let faceIntegrityRatio: Double?
    public let subjectTruncationRisk: Bool
    public let detectedRegions: [SubjectFocusRegion]
    public let candidateProposals: [SmartCropCandidateProposal]
    public let warnings: [String]
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case mode
        case inputPath = "input_path"
        case outputPath = "output_path"
        case outputFormat = "output_format"
        case originalWidth = "original_width"
        case originalHeight = "original_height"
        case outputWidth = "output_width"
        case outputHeight = "output_height"
        case outputBytes = "output_bytes"
        case appliedStrategy = "applied_strategy"
        case chosenCropRect = "chosen_crop_rect"
        case subjectCoverageRatio = "subject_coverage_ratio"
        case faceIntegrityRatio = "face_integrity_ratio"
        case subjectTruncationRisk = "subject_truncation_risk"
        case detectedRegions = "detected_regions"
        case candidateProposals = "candidate_proposals"
        case warnings
        case elapsedMs = "elapsed_ms"
    }
}

public struct OptimizeFileReport: Equatable, Sendable, Codable {
    public let status: OptimizationStatus
    public let contentAware: Bool
    public let inputPath: String
    public let outputPath: String?
    public let originalBytes: Int
    public let originalFormattedSize: String
    public let selected: OptimizationCandidateSummary?
    public let paretoFront: [OptimizationCandidateSummary]
    public let evaluatedCount: Int
    public let violations: [ConstraintViolation]
    public let compromiseSuggestions: [CompromiseSuggestion]
    public let importanceSummary: ImportanceMapSummary?
    public let provenanceWarnings: [String]
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case status
        case contentAware = "content_aware"
        case inputPath = "input_path"
        case outputPath = "output_path"
        case originalBytes = "original_bytes"
        case originalFormattedSize = "original_formatted_size"
        case selected
        case paretoFront = "pareto_front"
        case evaluatedCount = "evaluated_count"
        case violations
        case compromiseSuggestions = "compromise_suggestions"
        case importanceSummary = "importance_summary"
        case provenanceWarnings = "provenance_warnings"
        case elapsedMs = "elapsed_ms"
    }
}

public struct QualityAuditFileReport: Equatable, Sendable, Codable {
    public let referencePath: String
    public let candidatePath: String
    public let heatmapPath: String?
    public let comparison: QualityComparisonReport

    enum CodingKeys: String, CodingKey {
        case referencePath = "reference_path"
        case candidatePath = "candidate_path"
        case heatmapPath = "heatmap_path"
        case comparison
    }
}

public struct ForensicsFileReport: Equatable, Sendable, Codable {
    public let path: String
    public let audit: ForensicsAuditReport
}

public struct AnimationFramesExportReport: Equatable, Sendable, Codable {
    public let inputPath: String
    public let outputDir: String
    public let totalSourceFrames: Int
    public let exportedCount: Int
    public let exportedFrames: [RecipeArtifactOutput]
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case inputPath = "input_path"
        case outputDir = "output_dir"
        case totalSourceFrames = "total_source_frames"
        case exportedCount = "exported_count"
        case exportedFrames = "exported_frames"
        case elapsedMs = "elapsed_ms"
    }
}

public struct ContactSheetFileReport: Equatable, Sendable, Codable {
    public let inputPath: String
    public let outputPath: String
    public let format: String
    public let width: Int
    public let height: Int
    public let bytes: Int
    public let columns: Int
    public let rows: Int
    public let includedFrameIndices: [Int]
    public let totalSourceFrames: Int

    enum CodingKeys: String, CodingKey {
        case inputPath = "input_path"
        case outputPath = "output_path"
        case format, width, height, bytes, columns, rows
        case includedFrameIndices = "included_frame_indices"
        case totalSourceFrames = "total_source_frames"
    }
}

public struct AnimationEditFileReport: Equatable, Sendable, Codable {
    public let inputPath: String
    public let outputPath: String
    public let outputFormat: String
    public let originalFrameCount: Int
    public let outputFrameCount: Int
    public let totalDurationSeconds: Double
    public let outputBytes: Int

    enum CodingKeys: String, CodingKey {
        case inputPath = "input_path"
        case outputPath = "output_path"
        case outputFormat = "output_format"
        case originalFrameCount = "original_frame_count"
        case outputFrameCount = "output_frame_count"
        case totalDurationSeconds = "total_duration_seconds"
        case outputBytes = "output_bytes"
    }
}

public struct BatchRecipeReport: Equatable, Sendable, Codable {
    public let recipeName: String
    public let totalFiles: Int
    public let succeededCount: Int
    public let failedCount: Int
    public let results: [RecipeExecutionReport]
    public let failures: [BatchFileFailure]
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case recipeName = "recipe_name"
        case totalFiles = "total_files"
        case succeededCount = "succeeded_count"
        case failedCount = "failed_count"
        case results, failures
        case elapsedMs = "elapsed_ms"
    }
}

// MARK: - Unified Workstation Service

/// Single shared disk-level orchestration layer for all v2.0.0 Cobaltype workstation engines.
/// Used identically by CLI (`cobaltype`), MCP (`cobaltype-mcp`), and GUI (`CobaltypeApp`).
public struct WorkstationService: Sendable {
    private let redactEngine = PrivacyRedactEngine()
    private let cutoutEngine = SubjectCutoutEngine()
    private let studioEngine = EditorialStudioEngine()
    private let smartCropEngine = SmartCropEngine()
    private let packEngine = PlatformPackEngine()
    private let optimizer = SmartOptimizer()
    private let cacEngine = ContentAwareCompressor()
    private let forensicsEngine = AIForensicsEngine()
    private let frameEngine = FrameInspectorEngine()
    private let recipeEngine = RecipeEngine()
    private let baseService = ImageProcessingService()

    public init() {}

    // MARK: - 1. Privacy Redact

    public func redactFile(
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil,
        suffix: String = "_redacted",
        inPlace: Bool = false,
        scanOnly: Bool = false,
        autoDetect: Bool = true,
        manualRegions: [PixelCropRect] = [],
        scanOptions: PrivacyScanOptions = PrivacyScanOptions(),
        redactOptions: PrivacyRedactOptions = PrivacyRedactOptions()
    ) throws -> RedactFileReport {
        let start = CFAbsoluteTimeGetCurrent()
        let (inputURL, loaded) = try loadFromDisk(inputPath)

        var regions: [SensitiveRegion] = []
        if autoDetect {
            let scan = try redactEngine.scan(loaded: loaded, options: scanOptions)
            regions.append(contentsOf: scan.regions)
        }
        for (idx, mr) in manualRegions.enumerated() {
            regions.append(SensitiveRegion(
                id: "manual_\(idx + 1)",
                category: .manual,
                rect: mr,
                confidence: 1.0,
                maskedPreview: L("手动区域 {0}×{1}", mr.width, mr.height),
                selected: true,
                detectorSource: "manual"
            ))
        }

        if scanOnly {
            return RedactFileReport(
                mode: "scan",
                inputPath: inputURL.path,
                outputPath: nil,
                outputFormat: nil,
                width: loaded.info.width,
                height: loaded.info.height,
                detectedRegions: regions,
                appliedRegionCount: 0,
                metadataAudit: loaded.metadataAudit,
                verification: nil,
                provenanceAdvisory: nil,
                warnings: [],
                disclaimer: PrivacyRedactEngine.safetyDisclaimer,
                elapsedMs: elapsedMs(since: start)
            )
        }

        let res = try redactEngine.redact(
            loaded: loaded,
            regions: regions,
            options: redactOptions,
            scanOptionsForVerification: scanOptions
        )
        let destURL = try resolveOutputURL(inputURL: inputURL, outputPath: outputPath, outputDir: outputDir, suffix: suffix, inPlace: inPlace, format: res.outputFormat)
        try writeAtomic(res.outputData, to: destURL)

        return RedactFileReport(
            mode: "redact",
            inputPath: inputURL.path,
            outputPath: destURL.path,
            outputFormat: res.outputFormat.rawValue,
            width: res.width,
            height: res.height,
            detectedRegions: regions,
            appliedRegionCount: res.appliedRegions.count,
            metadataAudit: loaded.metadataAudit,
            verification: res.verification,
            provenanceAdvisory: res.provenanceAdvisory,
            warnings: res.warnings,
            disclaimer: PrivacyRedactEngine.safetyDisclaimer,
            elapsedMs: elapsedMs(since: start)
        )
    }

    // MARK: - 2. Subject Cutout

    public func cutoutFile(
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil,
        suffix: String = "_cutout",
        inPlace: Bool = false,
        detectOnly: Bool = false,
        options: SubjectCutoutOptions = SubjectCutoutOptions()
    ) throws -> CutoutFileReport {
        let start = CFAbsoluteTimeGetCurrent()
        let (inputURL, loaded) = try loadFromDisk(inputPath)
        let detection = try cutoutEngine.detectSubjects(loaded: loaded)

        if detectOnly {
            return CutoutFileReport(
                mode: "detect",
                supported: detection.supported,
                inputPath: inputURL.path,
                outputPath: nil,
                outputFormat: nil,
                width: loaded.info.width,
                height: loaded.info.height,
                outputBytes: nil,
                detectedInstances: detection.instances,
                selectedInstances: [],
                trimmedRect: nil,
                provenanceAdvisory: nil,
                elapsedMs: elapsedMs(since: start)
            )
        }

        let res = try cutoutEngine.cutout(loaded: loaded, options: options)
        let destURL = try resolveOutputURL(inputURL: inputURL, outputPath: outputPath, outputDir: outputDir, suffix: suffix, inPlace: inPlace, format: res.outputFormat)
        try writeAtomic(res.outputData, to: destURL)

        return CutoutFileReport(
            mode: "cutout",
            supported: true,
            inputPath: inputURL.path,
            outputPath: destURL.path,
            outputFormat: res.outputFormat.rawValue,
            width: res.width,
            height: res.height,
            outputBytes: res.outputData.count,
            detectedInstances: detection.instances,
            selectedInstances: res.selectedInstances,
            trimmedRect: res.trimmedRect,
            provenanceAdvisory: res.provenanceAdvisory,
            elapsedMs: elapsedMs(since: start)
        )
    }

    // MARK: - 3. Editorial Studio

    public func renderStudioFile(
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil,
        suffix: String = "_studio",
        inPlace: Bool = false,
        template: StudioTemplate
    ) throws -> StudioAssetReport {
        let start = CFAbsoluteTimeGetCurrent()
        let (inputURL, loaded) = try loadFromDisk(inputPath)
        let res = try studioEngine.render(loaded: loaded, template: template)
        let destURL = try resolveOutputURL(inputURL: inputURL, outputPath: outputPath, outputDir: outputDir, suffix: suffix, inPlace: inPlace, format: res.outputFormat)
        try writeAtomic(res.outputData, to: destURL)

        return StudioAssetReport(
            inputPath: inputURL.path,
            outputPath: destURL.path,
            outputFormat: res.outputFormat.rawValue,
            templateName: res.templateName,
            width: res.width,
            height: res.height,
            outputBytes: res.outputData.count,
            formattedSize: ByteSizeParser.format(res.outputData.count),
            provenanceAdvisory: res.provenanceAdvisory,
            elapsedMs: elapsedMs(since: start)
        )
    }

    // MARK: - 4. Smart Crop & Platform Pack

    public func smartCropFile(
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil,
        suffix: String = "_smartcrop",
        inPlace: Bool = false,
        detectOnly: Bool = false,
        options: SmartCropOptions = SmartCropOptions()
    ) throws -> SmartCropFileReport {
        let start = CFAbsoluteTimeGetCurrent()
        let (inputURL, loaded) = try loadFromDisk(inputPath)

        if detectOnly {
            let det = try smartCropEngine.detectSubjectRegions(loaded: loaded, priority: options.priority, includeText: options.protectText)
            return SmartCropFileReport(
                mode: "detect",
                inputPath: inputURL.path,
                outputPath: nil,
                outputFormat: nil,
                originalWidth: loaded.info.width,
                originalHeight: loaded.info.height,
                outputWidth: loaded.info.width,
                outputHeight: loaded.info.height,
                outputBytes: nil,
                appliedStrategy: nil,
                chosenCropRect: nil,
                subjectCoverageRatio: nil,
                faceIntegrityRatio: nil,
                subjectTruncationRisk: false,
                detectedRegions: det.regions,
                candidateProposals: [],
                warnings: [],
                elapsedMs: elapsedMs(since: start)
            )
        }

        let res = try smartCropEngine.smartCrop(loaded: loaded, options: options)
        let destURL = try resolveOutputURL(inputURL: inputURL, outputPath: outputPath, outputDir: outputDir, suffix: suffix, inPlace: inPlace, format: res.outputFormat)
        try writeAtomic(res.outputData, to: destURL)

        return SmartCropFileReport(
            mode: "crop",
            inputPath: inputURL.path,
            outputPath: destURL.path,
            outputFormat: res.outputFormat.rawValue,
            originalWidth: loaded.info.width,
            originalHeight: loaded.info.height,
            outputWidth: res.width,
            outputHeight: res.height,
            outputBytes: res.outputData.count,
            appliedStrategy: res.appliedStrategy,
            chosenCropRect: res.chosenCropRect,
            subjectCoverageRatio: res.subjectCoverageRatio,
            faceIntegrityRatio: res.faceIntegrityRatio,
            subjectTruncationRisk: res.subjectTruncationRisk,
            detectedRegions: res.detectedRegions,
            candidateProposals: res.candidateProposals,
            warnings: res.warnings,
            elapsedMs: elapsedMs(since: start)
        )
    }

    public func exportPlatformPack(
        inputPath: String,
        presetIds: [String],
        outputDir: String,
        customConfigPath: String? = nil,
        metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance
    ) async throws -> PlatformPackReport {
        let (inputURL, loaded) = try await CobaltypeBlockingExecutor.run { try self.loadFromDisk(inputPath) }
        let stem = inputURL.deletingPathExtension().lastPathComponent
        let dirURL = resolvePath(outputDir)
        return try await packEngine.exportPack(
            loaded: loaded,
            stemName: stem,
            presetIds: presetIds,
            outputDir: dirURL,
            customConfigPath: customConfigPath,
            metadataPolicy: metadataPolicy
        )
    }

    public func generateAppIcons(
        inputPath: String,
        outputDir: String,
        includeWebIcons: Bool = true,
        buildICNS: Bool = true
    ) throws -> AppIconPackReport {
        let (_, loaded) = try loadFromDisk(inputPath)
        return try packEngine.generateAppIcons(
            loaded: loaded,
            outputDir: resolvePath(outputDir),
            includeWebIcons: includeWebIcons,
            buildICNS: buildICNS
        )
    }

    // MARK: - 5. Smart Optimizer & Content-aware Compression

    public func optimizeFile(
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil,
        suffix: String = "_optimized",
        inPlace: Bool = false,
        contentAware: Bool = false,
        constraints: OptimizationConstraints
    ) throws -> OptimizeFileReport {
        let start = CFAbsoluteTimeGetCurrent()
        let (inputURL, loaded) = try loadFromDisk(inputPath)

        var spatialWeights: [Double]? = nil
        var importanceSummary: ImportanceMapSummary? = nil
        if contentAware {
            let map = cacEngine.buildImportanceMap(loaded: loaded)
            spatialWeights = map.weights
            importanceSummary = map.summary
        }

        var effConstraints = constraints
        if contentAware && effConstraints.priority == .balanced {
            effConstraints.priority = .textAndEdges
        }

        let res = try optimizer.optimize(
            loaded: loaded,
            constraints: effConstraints,
            spatialWeights: spatialWeights
        )

        var writtenPath: String? = nil
        if res.status == .feasible, let winner = res.selected {
            let destURL = try resolveOutputURL(inputURL: inputURL, outputPath: outputPath, outputDir: outputDir, suffix: suffix, inPlace: inPlace, format: winner.format)
            try writeAtomic(winner.data, to: destURL)
            writtenPath = destURL.path
        }

        return OptimizeFileReport(
            status: res.status,
            contentAware: contentAware,
            inputPath: inputURL.path,
            outputPath: writtenPath,
            originalBytes: loaded.info.byteCount,
            originalFormattedSize: ByteSizeParser.format(loaded.info.byteCount),
            selected: res.selected?.summary,
            paretoFront: res.paretoFront.map(\.summary),
            evaluatedCount: res.allCandidates.count,
            violations: res.violations,
            compromiseSuggestions: res.compromiseSuggestions,
            importanceSummary: importanceSummary,
            provenanceWarnings: res.provenanceWarnings,
            elapsedMs: elapsedMs(since: start)
        )
    }

    // MARK: - 6. Quality Lab

    public func auditQualityFiles(
        referencePath: String,
        candidatePath: String,
        alignment: ResolutionAlignmentMode = .strictExactOnly,
        thresholds: QualityAuditThresholds? = nil,
        evaluateOCR: Bool = false,
        heatmapOutputPath: String? = nil,
        heatmapGain: Double = 6.0
    ) throws -> QualityAuditFileReport {
        let (refURL, refLoaded) = try loadFromDisk(referencePath)
        let (candURL, candLoaded) = try loadFromDisk(candidatePath)

        let report = try QualityLab.compare(
            reference: refLoaded,
            candidate: candLoaded,
            alignment: alignment,
            thresholds: thresholds,
            evaluateOCR: evaluateOCR
        )

        var writtenHeatmap: String? = nil
        if let hmPath = heatmapOutputPath {
            let hm = try QualityLab.generateDifferenceHeatmap(
                reference: refLoaded,
                candidate: candLoaded,
                alignment: alignment == .strictExactOnly ? .upscaleCandidateToReference : alignment,
                gain: heatmapGain
            )
            let hmURL = resolvePath(hmPath)
            try writeAtomic(hm.pngData, to: hmURL)
            writtenHeatmap = hmURL.path
        }

        return QualityAuditFileReport(
            referencePath: refURL.path,
            candidatePath: candURL.path,
            heatmapPath: writtenHeatmap,
            comparison: report
        )
    }

    // MARK: - 7. AI Forensics & Provenance Audit

    public func auditProvenanceFile(
        path: String,
        options: ForensicsAuditOptions = ForensicsAuditOptions()
    ) throws -> ForensicsFileReport {
        let (url, loaded) = try loadFromDisk(path)
        let report = forensicsEngine.audit(loaded: loaded, options: options)
        return ForensicsFileReport(path: url.path, audit: report)
    }

    // MARK: - 8. Frame Inspector & Animation Editor

    public func inspectAnimationFile(path: String) throws -> AnimationInspectReport {
        let url = resolvePath(path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImageServiceError.fileNotFound(url.path)
        }
        return try frameEngine.inspect(data: try Data(contentsOf: url))
    }

    public func extractAnimationFrames(
        inputPath: String,
        outputDir: String,
        selection: FrameSelectionMode,
        format: ImageFormat = .png,
        quality: Double = 0.94
    ) throws -> AnimationFramesExportReport {
        let start = CFAbsoluteTimeGetCurrent()
        let url = resolvePath(inputPath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImageServiceError.fileNotFound(url.path)
        }
        let data = try Data(contentsOf: url)
        let session = try frameEngine.openSession(data: data)
        let indices = try frameEngine.resolveIndices(for: session.report, selection: selection)
        let dirURL = resolvePath(outputDir)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let stem = url.deletingPathExtension().lastPathComponent
        var exported: [RecipeArtifactOutput] = []
        for idx in indices {
            let f = try frameEngine.extractFrame(from: session, index: idx, format: format, quality: quality)
            let outURL = dirURL.appendingPathComponent(String(format: "%@_frame_%04d.%@", stem, idx, f.outputFormat.fileExtension))
            try writeAtomic(f.outputData, to: outURL)
            exported.append(RecipeArtifactOutput(
                label: "frame_\(idx)",
                path: outURL.path,
                format: f.outputFormat.rawValue,
                bytes: f.outputData.count,
                width: f.width,
                height: f.height
            ))
        }

        return AnimationFramesExportReport(
            inputPath: url.path,
            outputDir: dirURL.path,
            totalSourceFrames: session.report.frameCount,
            exportedCount: exported.count,
            exportedFrames: exported,
            elapsedMs: elapsedMs(since: start)
        )
    }

    public func generateContactSheetFile(
        inputPath: String,
        outputPath: String? = nil,
        options: ContactSheetOptions = ContactSheetOptions(),
        explicitIndices: [Int]? = nil
    ) throws -> ContactSheetFileReport {
        let url = resolvePath(inputPath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImageServiceError.fileNotFound(url.path)
        }
        let data = try Data(contentsOf: url)
        let sheet = try frameEngine.generateContactSheet(data: data, options: options, explicitIndices: explicitIndices)
        let destURL = try resolveOutputURL(inputURL: url, outputPath: outputPath, outputDir: nil, suffix: "_contact_sheet", inPlace: false, format: sheet.outputFormat)
        try writeAtomic(sheet.outputData, to: destURL)

        return ContactSheetFileReport(
            inputPath: url.path,
            outputPath: destURL.path,
            format: sheet.outputFormat.rawValue,
            width: sheet.width,
            height: sheet.height,
            bytes: sheet.outputData.count,
            columns: sheet.columns,
            rows: sheet.rows,
            includedFrameIndices: sheet.includedFrameIndices,
            totalSourceFrames: sheet.totalSourceFrames
        )
    }

    public func editAnimationFile(
        inputPath: String,
        outputPath: String? = nil,
        options: AnimationEditOptions
    ) throws -> AnimationEditFileReport {
        let url = resolvePath(inputPath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImageServiceError.fileNotFound(url.path)
        }
        let data = try Data(contentsOf: url)
        let orig = try frameEngine.inspect(data: data)
        let res = try frameEngine.editAnimation(data: data, options: options)
        let destURL = try resolveOutputURL(inputURL: url, outputPath: outputPath, outputDir: nil, suffix: "_edited_anim", inPlace: false, format: res.format)
        try writeAtomic(res.data, to: destURL)

        return AnimationEditFileReport(
            inputPath: url.path,
            outputPath: destURL.path,
            outputFormat: res.format == .png ? "apng" : res.format.rawValue,
            originalFrameCount: orig.frameCount,
            outputFrameCount: res.frameCount,
            totalDurationSeconds: res.totalDurationSeconds,
            outputBytes: res.data.count
        )
    }

    // MARK: - 9. Recipe Engine (Validate / Dry-Run / Single / Parallel Batch)

    public func validateRecipe(_ recipe: Recipe, inputPath: String? = nil) throws -> RecipeValidationReport {
        let loaded = try inputPath.map { try loadFromDisk($0).1 }
        return recipeEngine.validate(recipe: recipe, input: loaded)
    }

    public func dryRunRecipe(_ recipe: Recipe, inputPath: String? = nil) throws -> RecipeDryRunPlan {
        let loaded = try inputPath.map { try loadFromDisk($0).1 }
        return recipeEngine.dryRun(recipe: recipe, input: loaded)
    }

    public func runRecipeFile(
        recipe: Recipe,
        inputPath: String,
        outputPath: String? = nil,
        outputDir: String? = nil
    ) throws -> RecipeExecutionReport {
        let (inputURL, loaded) = try loadFromDisk(inputPath)
        let dirURL = outputDir.map { resolvePath($0) }
        let res = try recipeEngine.execute(
            recipe: recipe,
            loaded: loaded,
            inputPath: inputURL.path,
            outputPath: outputPath.map { resolvePath($0).path },
            outputDir: dirURL ?? (outputPath == nil ? inputURL.deletingLastPathComponent() : nil)
        )
        return res.report
    }

    public func runRecipeBatch(
        recipe: Recipe,
        inputPaths: [String],
        outputDir: String?,
        recursive: Bool = false,
        maxConcurrency: Int = ProcessInfo.processInfo.activeProcessorCount
    ) async throws -> BatchRecipeReport {
        let start = CFAbsoluteTimeGetCurrent()
        let urls = try baseService.expandInputPaths(inputPaths, recursive: recursive)
        guard !urls.isEmpty else { throw ImageServiceError.noImagesFound }

        let limit = max(1, min(maxConcurrency, urls.count))
        let service = self

        enum Out: Sendable {
            case ok(Int, RecipeExecutionReport)
            case fail(Int, BatchFileFailure)
        }

        var outcomes: [Out] = []
        await withTaskGroup(of: Out.self) { group in
            var next = 0
            func enqueue(_ idx: Int) {
                let u = urls[idx]
                group.addTask {
                    do {
                        let rep = try await CobaltypeBlockingExecutor.run {
                            try service.runRecipeFile(recipe: recipe, inputPath: u.path, outputDir: outputDir)
                        }
                        return .ok(idx, rep)
                    } catch {
                        return .fail(idx, BatchFileFailure(inputPath: u.path, error: error.localizedDescription))
                    }
                }
            }
            while next < limit { enqueue(next); next += 1 }
            while let done = await group.next() {
                outcomes.append(done)
                if next < urls.count { enqueue(next); next += 1 }
            }
        }

        let results = outcomes.compactMap { o -> (Int, RecipeExecutionReport)? in
            if case .ok(let i, let r) = o { return (i, r) }
            return nil
        }.sorted { $0.0 < $1.0 }.map(\.1)

        let failures = outcomes.compactMap { o -> (Int, BatchFileFailure)? in
            if case .fail(let i, let f) = o { return (i, f) }
            return nil
        }.sorted { $0.0 < $1.0 }.map(\.1)

        return BatchRecipeReport(
            recipeName: recipe.name,
            totalFiles: urls.count,
            succeededCount: results.filter { $0.status != "failed" }.count,
            failedCount: failures.count + results.filter { $0.status == "failed" }.count,
            results: results,
            failures: failures,
            elapsedMs: elapsedMs(since: start)
        )
    }

    // MARK: - Private Disk Helpers

    private func loadFromDisk(_ path: String) throws -> (URL, LoadedImage) {
        let url = resolvePath(path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImageServiceError.fileNotFound(url.path)
        }
        let data = try Data(contentsOf: url)
        return (url, try ImageLoader.load(data: data))
    }

    private func resolvePath(_ path: String) -> URL {
        let expanded = (path as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") {
            return URL(fileURLWithPath: expanded).standardizedFileURL
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
            .appendingPathComponent(expanded)
            .standardizedFileURL
    }

    private func resolveOutputURL(
        inputURL: URL,
        outputPath: String?,
        outputDir: String?,
        suffix: String,
        inPlace: Bool,
        format: ImageFormat
    ) throws -> URL {
        if let explicit = outputPath {
            return resolvePath(explicit)
        }
        let ext = format.fileExtension
        let stem = inputURL.deletingPathExtension().lastPathComponent
        if inPlace {
            return inputURL.deletingLastPathComponent().appendingPathComponent("\(stem).\(ext)")
        }
        let dir = outputDir.map { resolvePath($0) } ?? inputURL.deletingLastPathComponent()
        return dir.appendingPathComponent("\(stem)\(suffix).\(ext)")
    }

    private func writeAtomic(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw ImageServiceError.writeFailed(url.path, error.localizedDescription)
        }
    }

    private func elapsedMs(since start: CFAbsoluteTime) -> Int {
        Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
    }
}
