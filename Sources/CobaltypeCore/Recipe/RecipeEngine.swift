import CoreGraphics
import Foundation

public enum RecipeEngineError: Error, LocalizedError, Sendable {
    case invalidRecipe([String])
    case unsupportedStep(String)
    case stepFailed(stepId: String, reason: String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .invalidRecipe(let issues):
            return L("配方校验失败：{0}", issues.joined(separator: "；"))
        case .unsupportedStep(let kind):
            return L("暂不支持的配方步骤类型：{0}", kind)
        case .stepFailed(let id, let reason):
            return L("配方步骤 '{0}' 执行失败：{1}", id, reason)
        case .cancelled:
            return L("配方流水线已取消。")
        }
    }
}

/// Output of executing a recipe in memory (before or alongside disk persistence).
public struct RecipeExecutionOutput: Sendable {
    public let report: RecipeExecutionReport
    public let primaryData: Data?
    public let primaryFormat: ImageFormat?
    public let branchData: [(suffix: String, format: ImageFormat, data: Data, width: Int, height: Int)]
}

/// Hook allowing higher-phase engines (`redact`, `cutout`, `studioFrame`, `smartCrop`, `platformPack`,
/// `auditProvenance`, `contentAwareCompress`, `extractFrames`) to execute directly on the shared `ImageWorkSurface`.
public protocol RecipeExtendedStepDelegate: Sendable {
    func executeExtendedStep(
        step: RecipeStep,
        surface: inout ImageWorkSurface,
        originalLoaded: LoadedImage,
        outputDirectory: URL?,
        stemName: String
    ) throws -> (summary: String, encodedData: Data?, encodedFormat: ImageFormat?, artifacts: [RecipeArtifactOutput], warnings: [String])
}

/// Unified in-memory image processing pipeline engine.
/// Chains pixel operations on `ImageWorkSurface` and defers encoding until the final sink/branch
/// to avoid generational loss from repeated intermediate JPEG/lossy encodings.
public struct RecipeEngine: Sendable {
    private let opsEngine = ImageOperationsEngine()
    private let compressionEngine = CompressionEngine()
    private let optimizer = SmartOptimizer()
    public let extendedDelegate: (any RecipeExtendedStepDelegate)?

    public init(extendedDelegate: (any RecipeExtendedStepDelegate)? = DefaultRecipeStepDelegate()) {
        self.extendedDelegate = extendedDelegate
    }

    // MARK: - 1. Pre-flight Validation

    public func validate(recipe: Recipe, input: LoadedImage? = nil) -> RecipeValidationReport {
        var issues: [RecipeValidationIssue] = []

        if recipe.schemaVersion != Recipe.currentSchemaVersion {
            issues.append(RecipeValidationIssue(
                severity: "warning",
                stepId: nil,
                message: L("配方 schema_version 为 '{0}'，当前引擎推荐版本为 '{1}'。", recipe.schemaVersion, Recipe.currentSchemaVersion)
            ))
        }
        if recipe.steps.isEmpty && (recipe.branches?.isEmpty ?? true) {
            issues.append(RecipeValidationIssue(
                severity: "error",
                stepId: nil,
                message: L("配方至少需要包含一个处理步骤或分支。")
            ))
        }

        var seenIDs = Set<String>()
        var hasEarlierLossyEncode = false

        for step in recipe.steps {
            if !seenIDs.insert(step.id).inserted {
                issues.append(RecipeValidationIssue(
                    severity: "error",
                    stepId: step.id,
                    message: L("步骤 ID '{0}' 重复。", step.id)
                ))
            }

            if hasEarlierLossyEncode && step.type.modifiesPixels {
                issues.append(RecipeValidationIssue(
                    severity: "warning",
                    stepId: step.id,
                    message: L("在编码/压缩步骤之后执行像素修改步骤（{0}）会触发二次重编码，建议将像素修改前置。", step.type.displayName)
                ))
            }

            validateStepParams(step: step, input: input, issues: &issues)

            if step.type == .compress || step.type == .optimize || step.type == .convert {
                hasEarlierLossyEncode = true
            }
        }

        if let branches = recipe.branches {
            var branchIDs = Set<String>()
            for br in branches {
                if !branchIDs.insert(br.id).inserted {
                    issues.append(RecipeValidationIssue(severity: "error", stepId: nil, message: L("分支 ID '{0}' 重复。", br.id)))
                }
                if br.steps.isEmpty {
                    issues.append(RecipeValidationIssue(severity: "warning", stepId: nil, message: L("分支 '{0}' 不包含任何步骤。", br.name)))
                }
                for step in br.steps {
                    validateStepParams(step: step, input: input, issues: &issues)
                }
            }
        }

        let hasError = issues.contains { $0.severity == "error" }
        return RecipeValidationReport(
            valid: !hasError,
            schemaVersion: recipe.schemaVersion,
            stepCount: recipe.steps.count,
            branchCount: recipe.branches?.count ?? 0,
            issues: issues
        )
    }

    // MARK: - 2. Dry Run Plan Preview

    public func dryRun(recipe: Recipe, input: LoadedImage? = nil) -> RecipeDryRunPlan {
        let validation = validate(recipe: recipe, input: input)
        var planSteps: [RecipeDryRunStep] = []
        var warnings = validation.issues.map(\.message)

        if let input, input.info.hasC2PA, recipe.steps.contains(where: { $0.enabled && ($0.type.modifiesPixels || $0.type.encodesOutput) }) {
            warnings.append(L("输入图像包含 C2PA 内容凭证；流水线修改或重编码后旧签名将失效。"))
        }

        for step in recipe.steps {
            if !step.enabled {
                planSteps.append(RecipeDryRunStep(
                    stepId: step.id,
                    type: step.type.rawValue,
                    willExecute: false,
                    skipReason: L("步骤已禁用"),
                    summary: L("{0}（禁用）", step.type.displayName),
                    expectedSurfaceMode: "passthrough"
                ))
                continue
            }

            if let cond = step.when, let input {
                if let reason = evaluateConditionMismatch(cond, info: input.info) {
                    planSteps.append(RecipeDryRunStep(
                        stepId: step.id,
                        type: step.type.rawValue,
                        willExecute: false,
                        skipReason: reason,
                        summary: L("{0}（条件不满足跳过）", step.type.displayName),
                        expectedSurfaceMode: "passthrough"
                    ))
                    continue
                }
            }

            let surfaceMode = step.type.modifiesPixels ? "in_memory_rgba8" : (step.type.encodesOutput ? "encode_sink" : "readonly_audit")
            planSteps.append(RecipeDryRunStep(
                stepId: step.id,
                type: step.type.rawValue,
                willExecute: true,
                skipReason: nil,
                summary: step.label ?? step.type.displayName,
                expectedSurfaceMode: surfaceMode
            ))
        }

        return RecipeDryRunPlan(
            recipeName: recipe.name,
            valid: validation.valid,
            inputFormat: input?.info.format.rawValue,
            inputDimensions: input.map { "\($0.info.width)×\($0.info.height)" },
            steps: planSteps,
            branchNames: recipe.branches?.map(\.name) ?? [],
            warnings: warnings
        )
    }

    // MARK: - 3. Execute Single Image In-Memory

    public func execute(
        recipe: Recipe,
        loaded: LoadedImage,
        inputPath: String? = nil,
        outputPath: String? = nil,
        outputDir: URL? = nil,
        onProgress: (@Sendable (Double, String) -> Void)? = nil
    ) throws -> RecipeExecutionOutput {
        let start = CFAbsoluteTimeGetCurrent()
        let validation = validate(recipe: recipe, input: loaded)
        if !validation.valid {
            let errs = validation.issues.filter { $0.severity == "error" }.map(\.message)
            throw RecipeEngineError.invalidRecipe(errs)
        }

        var surface = ImageWorkSurface(from: loaded)
        var encodedData: Data? = nil
        var encodedFormat: ImageFormat? = nil
        var telemetry: [RecipeStepTelemetry] = []
        var additionalOutputs: [RecipeArtifactOutput] = []
        var qualityAudit: QualityComparisonReport? = nil
        var warnings: [String] = []

        let stemName: String = {
            if let inputPath {
                return URL(fileURLWithPath: inputPath).deletingPathExtension().lastPathComponent
            }
            return "asset"
        }()

        let totalSteps = max(1, recipe.steps.count)

        for (idx, step) in recipe.steps.enumerated() {
            if Task.isCancelled {
                throw RecipeEngineError.cancelled
            }
            onProgress?(Double(idx) / Double(totalSteps), L("正在执行步骤：{0}…", step.label ?? step.type.displayName))

            let inW = surface.width
            let inH = surface.height
            let inBytes = encodedData?.count ?? surface.originalData?.count

            if !step.enabled {
                telemetry.append(RecipeStepTelemetry(
                    stepId: step.id, type: step.type.rawValue, status: "skipped",
                    elapsedMs: 0, inputWidth: inW, inputHeight: inH, outputWidth: inW, outputHeight: inH,
                    inputBytes: inBytes, outputBytes: inBytes, summary: L("步骤已禁用"), warnings: [], error: nil
                ))
                continue
            }

            if let cond = step.when {
                let currentInfo = surface.asLoadedImage(byteCountOverride: inBytes).info
                if let mismatch = evaluateConditionMismatch(cond, info: currentInfo) {
                    telemetry.append(RecipeStepTelemetry(
                        stepId: step.id, type: step.type.rawValue, status: "skipped",
                        elapsedMs: 0, inputWidth: inW, inputHeight: inH, outputWidth: inW, outputHeight: inH,
                        inputBytes: inBytes, outputBytes: inBytes, summary: L("条件未满足：{0}", mismatch), warnings: [], error: nil
                    ))
                    continue
                }
            }

            let stepStart = CFAbsoluteTimeGetCurrent()
            do {
                let stepResult = try runSingleStep(
                    step: step,
                    surface: &surface,
                    encodedData: &encodedData,
                    encodedFormat: &encodedFormat,
                    originalLoaded: loaded,
                    outputDir: outputDir,
                    stemName: stemName
                )
                if let qa = stepResult.qualityAudit {
                    qualityAudit = qa
                }
                additionalOutputs.append(contentsOf: stepResult.artifacts)
                warnings.append(contentsOf: stepResult.warnings)

                let stepMs = Int(((CFAbsoluteTimeGetCurrent() - stepStart) * 1000.0).rounded())
                telemetry.append(RecipeStepTelemetry(
                    stepId: step.id,
                    type: step.type.rawValue,
                    status: "succeeded",
                    elapsedMs: stepMs,
                    inputWidth: inW,
                    inputHeight: inH,
                    outputWidth: surface.width,
                    outputHeight: surface.height,
                    inputBytes: inBytes,
                    outputBytes: encodedData?.count,
                    summary: stepResult.summary,
                    warnings: stepResult.warnings,
                    error: nil
                ))
            } catch {
                let stepMs = Int(((CFAbsoluteTimeGetCurrent() - stepStart) * 1000.0).rounded())
                telemetry.append(RecipeStepTelemetry(
                    stepId: step.id,
                    type: step.type.rawValue,
                    status: "failed",
                    elapsedMs: stepMs,
                    inputWidth: inW,
                    inputHeight: inH,
                    outputWidth: surface.width,
                    outputHeight: surface.height,
                    inputBytes: inBytes,
                    outputBytes: encodedData?.count,
                    summary: L("失败"),
                    warnings: [],
                    error: error.localizedDescription
                ))
                if recipe.onFailure == .stop {
                    let elapsedMs = Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
                    let failedReport = RecipeExecutionReport(
                        recipeId: recipe.id,
                        recipeName: recipe.name,
                        status: "failed",
                        inputPath: inputPath,
                        outputPath: nil,
                        outputFormat: nil,
                        originalBytes: loaded.info.byteCount,
                        finalBytes: nil,
                        originalWidth: loaded.info.width,
                        originalHeight: loaded.info.height,
                        finalWidth: surface.width,
                        finalHeight: surface.height,
                        steps: telemetry,
                        additionalOutputs: additionalOutputs,
                        qualityAudit: qualityAudit,
                        warnings: Array(Set(warnings + surface.provenanceWarnings)),
                        error: error.localizedDescription,
                        elapsedMs: elapsedMs
                    )
                    return RecipeExecutionOutput(report: failedReport, primaryData: nil, primaryFormat: nil, branchData: [])
                } else {
                    warnings.append(L("步骤 '{0}' 失败已按策略跳过：{1}", step.id, error.localizedDescription))
                }
            }
        }

        // Execute optional parallel output branches from the shared in-memory `surface`
        var branchResults: [(suffix: String, format: ImageFormat, data: Data, width: Int, height: Int)] = []
        if let branches = recipe.branches {
            for branch in branches {
                if Task.isCancelled { throw RecipeEngineError.cancelled }
                var brSurface = surface
                var brData: Data? = nil
                var brFmt: ImageFormat? = nil
                for bStep in branch.steps where bStep.enabled {
                    let bRes = try runSingleStep(
                        step: bStep,
                        surface: &brSurface,
                        encodedData: &brData,
                        encodedFormat: &brFmt,
                        originalLoaded: loaded,
                        outputDir: outputDir,
                        stemName: "\(stemName)\(branch.suffix)"
                    )
                    additionalOutputs.append(contentsOf: bRes.artifacts)
                    warnings.append(contentsOf: bRes.warnings)
                }
                if brData == nil {
                    let fallback = try encodeFinalSurface(brSurface, format: nil, quality: 0.92, policy: .stripAllExceptColorAndProvenance)
                    brData = fallback.data
                    brFmt = fallback.format
                }
                if let d = brData, let f = brFmt {
                    branchResults.append((branch.suffix, f, d, brSurface.width, brSurface.height))
                }
            }
        }

        // If no encoding sink ran yet (e.g., pure pixel steps like resize/redact/studioFrame), encode once cleanly now!
        let onlyReadOnlySteps = !recipe.steps.contains(where: { $0.enabled && ($0.type.modifiesPixels || $0.type.encodesOutput) })
        if encodedData == nil && !onlyReadOnlySteps {
            let finalEnc = try encodeFinalSurface(surface, format: nil, quality: 0.92, policy: .stripAllExceptColorAndProvenance)
            encodedData = finalEnc.data
            encodedFormat = finalEnc.format
        }

        // Persist primary & branch files if outputPath / outputDir was supplied
        var writtenPrimaryPath: String? = nil
        if let data = encodedData, let fmt = encodedFormat {
            if let explicitPath = outputPath {
                let url = URL(fileURLWithPath: (explicitPath as NSString).expandingTildeInPath)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
                writtenPrimaryPath = url.path
            } else if let dir = outputDir {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let outURL = dir.appendingPathComponent("\(stemName)_pipeline.\(fmt.fileExtension)")
                writtenPrimaryPath = try OutputWriter.write(data, to: outURL).path
            }
        }

        if let dir = outputDir, !branchResults.isEmpty {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            for br in branchResults {
                let url = dir.appendingPathComponent("\(stemName)\(br.suffix).\(br.format.fileExtension)")
                let written = try OutputWriter.write(br.data, to: url)
                additionalOutputs.append(RecipeArtifactOutput(
                    label: br.suffix,
                    path: written.path,
                    format: br.format.rawValue,
                    bytes: br.data.count,
                    width: br.width,
                    height: br.height
                ))
            }
        }

        onProgress?(1.0, L("配方流水线执行完成"))
        let elapsedMs = Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
        let anyFailed = telemetry.contains { $0.status == "failed" }
        let report = RecipeExecutionReport(
            recipeId: recipe.id,
            recipeName: recipe.name,
            status: anyFailed ? "partial" : "succeeded",
            inputPath: inputPath,
            outputPath: writtenPrimaryPath,
            outputFormat: encodedFormat?.rawValue,
            originalBytes: loaded.info.byteCount,
            finalBytes: encodedData?.count,
            originalWidth: loaded.info.width,
            originalHeight: loaded.info.height,
            finalWidth: surface.width,
            finalHeight: surface.height,
            steps: telemetry,
            additionalOutputs: additionalOutputs,
            qualityAudit: qualityAudit,
            warnings: Array(Set(warnings + surface.provenanceWarnings)),
            error: nil,
            elapsedMs: elapsedMs
        )

        return RecipeExecutionOutput(
            report: report,
            primaryData: encodedData,
            primaryFormat: encodedFormat,
            branchData: branchResults
        )
    }

    // MARK: - Step Dispatcher

    private struct StepOutcome {
        let summary: String
        let qualityAudit: QualityComparisonReport?
        let artifacts: [RecipeArtifactOutput]
        let warnings: [String]
    }

    private func runSingleStep(
        step: RecipeStep,
        surface: inout ImageWorkSurface,
        encodedData: inout Data?,
        encodedFormat: inout ImageFormat?,
        originalLoaded: LoadedImage,
        outputDir: URL?,
        stemName: String
    ) throws -> StepOutcome {
        switch step.type {
        case .resize:
            let opts = try parseResizeOptions(step.params)
            let tempLoaded = surface.asLoadedImage()
            // Perform pure in-memory Lanczos resize without lossy intermediate encoding!
            let planRes = try opsEngine.resize(loaded: tempLoaded, options: ResizeOptions(
                mode: opts.mode,
                preventUpscaling: opts.preventUpscaling,
                outputFormat: .png,
                quality: 1.0,
                stripMetadata: false
            ))
            let decoded = try ImageLoader.load(data: planRes.outputData)
            try surface.updatePixels(decoded.rgbaPixels, width: decoded.info.width, height: decoded.info.height)
            encodedData = nil
            encodedFormat = nil
            return StepOutcome(summary: planRes.summary, qualityAudit: nil, artifacts: [], warnings: [])

        case .transform:
            let opts = try parseTransformOptions(step.params)
            let tempLoaded = surface.asLoadedImage()
            let res = try opsEngine.transform(loaded: tempLoaded, options: TransformOptions(
                rotation: opts.rotation,
                flipHorizontal: opts.flipHorizontal,
                flipVertical: opts.flipVertical,
                cropRect: opts.cropRect,
                centeredAspectRatio: opts.centeredAspectRatio,
                outputFormat: .png,
                quality: 1.0,
                stripMetadata: false
            ))
            let decoded = try ImageLoader.load(data: res.outputData)
            try surface.updatePixels(decoded.rgbaPixels, width: decoded.info.width, height: decoded.info.height)
            encodedData = nil
            encodedFormat = nil
            return StepOutcome(summary: res.summary, qualityAudit: nil, artifacts: [], warnings: [])

        case .convert:
            let fmtStr = step.params["target_format"]?.stringValue ?? step.params["format"]?.stringValue ?? "png"
            let fmt = try ImageProcessingService.parseOutputFormat(fmtStr)
            let q = step.params["quality"]?.doubleValue ?? 0.90
            let bg = step.params["background_color"]?.stringValue.flatMap(RGB8Color.parse) ?? .white
            let policy = step.params["metadata_policy"]?.stringValue.flatMap(MetadataPolicy.parse) ?? .stripAllExceptColorAndProvenance
            let enc = try encodeFinalSurface(surface, format: fmt, quality: q, backgroundColor: bg, policy: policy)
            encodedData = enc.data
            encodedFormat = enc.format
            return StepOutcome(summary: L("格式转换为 {0}（{1}）", fmt.displayName, ByteSizeParser.format(enc.data.count)), qualityAudit: nil, artifacts: [], warnings: [])

        case .compress:
            let opts = try parseCompressionOptions(step.params)
            let loadedSurface = surface.asLoadedImage()
            let res = try compressionEngine.compress(loaded: loadedSurface, options: opts)
            encodedData = res.outputData
            encodedFormat = res.outputFormat
            if res.isResized {
                if let dec = try? ImageLoader.load(data: res.outputData) {
                    surface.width = dec.info.width
                    surface.height = dec.info.height
                }
            }
            var warns: [String] = []
            if let note = res.note { warns.append(note) }
            return StepOutcome(
                summary: "\(res.strategy.summary) · \(ByteSizeParser.format(res.compressedBytes))",
                qualityAudit: nil,
                artifacts: [],
                warnings: warns
            )

        case .optimize:
            let constraints = try parseOptimizationConstraints(step.params)
            let loadedSurface = surface.asLoadedImage()
            let optRes = try optimizer.optimize(loaded: loadedSurface, constraints: constraints)
            if optRes.status == .feasible, let winner = optRes.selected {
                encodedData = winner.data
                encodedFormat = winner.format
                return StepOutcome(
                    summary: L("多目标优化达成：{0} · {1} · SSIM {2}", winner.format.displayName, winner.summary.formattedSize, String(format: "%.4f", winner.summary.ssim)),
                    qualityAudit: nil,
                    artifacts: [],
                    warnings: optRes.provenanceWarnings
                )
            } else {
                let reasons = optRes.violations.map(\.explanation).joined(separator: "；")
                throw RecipeEngineError.stepFailed(stepId: step.id, reason: L("约束无法同时满足：{0}", reasons))
            }

        case .auditQuality:
            let candData: Data
            if let existing = encodedData {
                candData = existing
            } else {
                candData = try encodeFinalSurface(surface, format: .png, quality: 1.0, policy: .stripAll).data
            }
            let candLoaded = try ImageLoader.load(data: candData)
            let compareToOrig = step.params["compare_to_original"]?.boolValue ?? false
            let referenceLoaded = (surface.pixelsModified && !compareToOrig) ? surface.asLoadedImage() : originalLoaded
            let align = step.params["alignment"]?.stringValue.flatMap(ResolutionAlignmentMode.parse) ?? .upscaleCandidateToReference
            let evalOCR = step.params["evaluate_ocr"]?.boolValue ?? false
            let thresholds = QualityAuditThresholds(
                minSSIM: step.params["min_ssim"]?.doubleValue,
                minPSNR: step.params["min_psnr"]?.doubleValue,
                maxMSE: step.params["max_mse"]?.doubleValue,
                maxBytes: step.params["max_bytes"]?.intValue,
                minEdgeRetention: step.params["min_edge_retention"]?.doubleValue,
                minOCRRetention: step.params["min_ocr_retention"]?.doubleValue,
                requireSameResolution: step.params["require_same_resolution"]?.boolValue ?? false,
                requirePreserveAlpha: step.params["require_preserve_alpha"]?.boolValue ?? false
            )
            let report = try QualityLab.compare(
                reference: referenceLoaded,
                candidate: candLoaded,
                alignment: align,
                thresholds: thresholds,
                evaluateOCR: evalOCR
            )
            let failOnReject = step.params["fail_on_audit_failure"]?.boolValue ?? false
            if failOnReject && report.auditPassed == false {
                throw RecipeEngineError.stepFailed(stepId: step.id, reason: L("画质审核未通过：{0}", report.failedChecks.joined(separator: "；")))
            }
            return StepOutcome(
                summary: L("画质审核：{0} · SSIM {1}", report.fidelityLabel, String(format: "%.4f", report.ssim)) + (report.auditPassed == false ? L("（未达阈值）") : ""),
                qualityAudit: report,
                artifacts: [],
                warnings: report.failedChecks
            )

        case .redact, .cutout, .studioFrame, .smartCrop, .platformPack, .auditProvenance, .contentAwareCompress, .extractFrames:
            guard let delegate = extendedDelegate else {
                throw RecipeEngineError.unsupportedStep(step.type.rawValue)
            }
            let extRes = try delegate.executeExtendedStep(
                step: step,
                surface: &surface,
                originalLoaded: originalLoaded,
                outputDirectory: outputDir,
                stemName: stemName
            )
            if let d = extRes.encodedData, let f = extRes.encodedFormat {
                encodedData = d
                encodedFormat = f
            }
            return StepOutcome(summary: extRes.summary, qualityAudit: nil, artifacts: extRes.artifacts, warnings: extRes.warnings)
        }
    }

    // MARK: - Helpers

    private func encodeFinalSurface(
        _ surface: ImageWorkSurface,
        format: ImageFormat?,
        quality: Double,
        backgroundColor: RGB8Color = .white,
        policy: MetadataPolicy
    ) throws -> (data: Data, format: ImageFormat) {
        let targetFmt: ImageFormat
        if let format, format.canEncodeNatively {
            targetFmt = format
        } else if surface.sourceFormat.canEncodeNatively {
            targetFmt = surface.sourceFormat
        } else {
            targetFmt = surface.hasEffectiveAlpha ? .png : .jpeg
        }

        if targetFmt == .png {
            let chunks = MetadataProcessor.filterPNGTextChunks(surface.pngTextChunks, policy: policy)
            if let png = PNGEncoder.encodeLossless(
                rgbaPixels: surface.rgbaPixels,
                width: surface.width,
                height: surface.height,
                hasEffectiveAlpha: surface.hasEffectiveAlpha,
                isGrayscale: surface.isGrayscale,
                exactPalette: surface.exactPalette,
                iccProfileData: surface.iccProfileData,
                isSRGB: surface.isSRGB,
                preservedTextChunks: chunks
            ) {
                return (png, .png)
            }
        }

        guard let encoded = ImageIOEncoder.encode(
            cgImage: surface.cgImage,
            format: targetFmt,
            quality: quality,
            hasEffectiveAlpha: surface.hasEffectiveAlpha,
            backgroundColor: backgroundColor,
            preservedProperties: surface.originalProperties,
            metadataPolicy: policy
        ) else {
            throw CompressionError.encodingFailed
        }
        return (encoded, targetFmt)
    }

    private func validateStepParams(step: RecipeStep, input: LoadedImage?, issues: inout [RecipeValidationIssue]) {
        switch step.type {
        case .resize:
            let hasSpec = step.params["width"] != nil || step.params["height"] != nil || step.params["scale"] != nil || step.params["max_long_edge"] != nil
            if !hasSpec {
                issues.append(RecipeValidationIssue(severity: "error", stepId: step.id, message: L("resize 步骤至少需要 width、height、scale 或 max_long_edge 之一。")))
            }
        case .convert:
            let fmtStr = step.params["target_format"]?.stringValue ?? step.params["format"]?.stringValue
            if fmtStr == nil {
                issues.append(RecipeValidationIssue(severity: "error", stepId: step.id, message: L("convert 步骤缺少 target_format 参数。")))
            } else if let s = fmtStr, (try? ImageProcessingService.parseOutputFormat(s)) == nil {
                issues.append(RecipeValidationIssue(severity: "error", stepId: step.id, message: L("convert 步骤包含不支持的格式 '{0}'。", s)))
            }
        case .compress:
            if let ts = step.params["target_size"]?.stringValue, (try? ByteSizeParser.parse(ts)) == nil {
                issues.append(RecipeValidationIssue(severity: "error", stepId: step.id, message: L("compress 步骤 target_size 格式无效：'{0}'。", ts)))
            }
        case .optimize:
            if let minW = step.params["min_width"]?.intValue, let exW = step.params["exact_width"]?.intValue, exW < minW {
                issues.append(RecipeValidationIssue(severity: "error", stepId: step.id, message: L("optimize 步骤 exact_width < min_width，约束冲突。")))
            }
            if let input, input.info.hasEffectiveAlpha,
               (step.params["preserve_alpha"]?.boolValue ?? true),
               let fmts = step.params["allowed_formats"]?.stringArray,
               !fmts.isEmpty,
               fmts.allSatisfy({ (try? ImageProcessingService.parseOutputFormat($0))?.supportsAlpha == false }) {
                issues.append(RecipeValidationIssue(severity: "error", stepId: step.id, message: L("输入图包含透明通道且要求保留透明，但 allowed_formats 均不支持 Alpha。")))
            }
        default:
            break
        }
    }

    private func evaluateConditionMismatch(_ cond: RecipeCondition, info: SourceImageInfo) -> String? {
        if let wantAlpha = cond.hasAlpha, info.hasEffectiveAlpha != wantAlpha {
            return "has_alpha=\(info.hasEffectiveAlpha) != \(wantAlpha)"
        }
        if let minW = cond.minWidth, info.width < minW {
            return "width \(info.width) < \(minW)"
        }
        if let maxW = cond.maxWidth, info.width > maxW {
            return "width \(info.width) > \(maxW)"
        }
        if let minH = cond.minHeight, info.height < minH {
            return "height \(info.height) < \(minH)"
        }
        if let maxH = cond.maxHeight, info.height > maxH {
            return "height \(info.height) > \(maxH)"
        }
        if let minB = cond.minBytes, info.byteCount < minB {
            return "bytes \(info.byteCount) < \(minB)"
        }
        if let fmts = cond.formats, !fmts.isEmpty,
           !fmts.map({ $0.lowercased() }).contains(info.format.rawValue.lowercased()) {
            return "format \(info.format.rawValue) not in \(fmts)"
        }
        if let wantPriv = cond.hasPrivacyMetadata, info.hasPrivacyMetadata != wantPriv {
            return "has_privacy_metadata=\(info.hasPrivacyMetadata) != \(wantPriv)"
        }
        if let wantC2PA = cond.hasC2PA, info.hasC2PA != wantC2PA {
            return "has_c2pa=\(info.hasC2PA) != \(wantC2PA)"
        }
        return nil
    }

    private func parseResizeOptions(_ params: [String: RecipeParam]) throws -> ResizeOptions {
        let mode: ResizeMode
        if let scale = params["scale"]?.doubleValue {
            mode = .percentage(scale)
        } else if let maxEdge = params["max_long_edge"]?.intValue {
            mode = .maxLongEdge(maxEdge)
        } else {
            let w = params["width"]?.intValue
            let h = params["height"]?.intValue
            let fitStr = params["fit"]?.stringValue ?? "fit"
            let fit = ResizeFitMode(rawValue: fitStr.lowercased()) ?? .fit
            mode = .dimensions(width: w, height: h, fit: fit)
        }
        return ResizeOptions(
            mode: mode,
            preventUpscaling: params["prevent_upscaling"]?.boolValue ?? false,
            outputFormat: nil,
            quality: params["quality"]?.doubleValue ?? 0.92,
            stripMetadata: true
        )
    }

    private func parseTransformOptions(_ params: [String: RecipeParam]) throws -> TransformOptions {
        let rot = RotationAngle.fromDegrees(params["rotate"]?.intValue ?? 0) ?? .deg0
        let flipH = params["flip_horizontal"]?.boolValue ?? false
        let flipV = params["flip_vertical"]?.boolValue ?? false
        var crop: PixelCropRect? = nil
        if let s = params["crop"]?.stringValue {
            crop = PixelCropRect.parse(s)
        } else if let obj = params["crop"]?.objectValue,
                  let x = obj["x"]?.intValue, let y = obj["y"]?.intValue,
                  let w = obj["width"]?.intValue, let h = obj["height"]?.intValue {
            crop = PixelCropRect(x: x, y: y, width: w, height: h)
        }
        let aspect = params["aspect_ratio"]?.stringValue.flatMap(AspectRatioPreset.parseRatio)
        return TransformOptions(rotation: rot, flipHorizontal: flipH, flipVertical: flipV, cropRect: crop, centeredAspectRatio: aspect)
    }

    private func parseCompressionOptions(_ params: [String: RecipeParam]) throws -> CompressionOptions {
        let targetBytes: Int?
        if let tb = params["target_bytes"]?.intValue {
            targetBytes = tb
        } else if let ts = params["target_size"]?.stringValue {
            targetBytes = try ByteSizeParser.parse(ts)
        } else {
            targetBytes = nil
        }
        let mode: CompressionMode
        if let m = params["mode"]?.stringValue?.lowercased(), m == "lossless" {
            mode = .losslessOnly
        } else {
            mode = targetBytes != nil ? .targetSize : .losslessOnly
        }
        let policy: OutputFormatPolicy
        if let f = params["format"]?.stringValue {
            policy = try ImageProcessingService.parseFormatPolicy(f)
        } else {
            policy = .keepOriginal
        }
        let metaPolicy = params["metadata_policy"]?.stringValue.flatMap(MetadataPolicy.parse)
        return CompressionOptions(
            mode: mode,
            targetBytes: targetBytes ?? 500 * 1024,
            formatPolicy: policy,
            stripMetadata: params["strip_metadata"]?.boolValue ?? true,
            metadataPolicy: metaPolicy,
            allowResizing: params["allow_resizing"]?.boolValue ?? true,
            maxLongEdge: params["max_long_edge"]?.intValue
        )
    }

    private func parseOptimizationConstraints(_ params: [String: RecipeParam]) throws -> OptimizationConstraints {
        let maxBytes: Int?
        if let mb = params["max_bytes"]?.intValue {
            maxBytes = mb
        } else if let ts = params["max_size"]?.stringValue ?? params["target_size"]?.stringValue {
            maxBytes = try ByteSizeParser.parse(ts)
        } else {
            maxBytes = nil
        }

        var allowedFormats: [ImageFormat]? = nil
        if let arr = params["allowed_formats"]?.stringArray, !arr.isEmpty {
            allowedFormats = try arr.map { try ImageProcessingService.parseOutputFormat($0) }
        } else if let single = params["format"]?.stringValue, single.lowercased() != "auto" {
            allowedFormats = [try ImageProcessingService.parseOutputFormat(single)]
        }

        return OptimizationConstraints(
            maxBytes: maxBytes,
            minWidth: params["min_width"]?.intValue,
            minHeight: params["min_height"]?.intValue,
            exactWidth: params["exact_width"]?.intValue,
            exactHeight: params["exact_height"]?.intValue,
            minSSIM: params["min_ssim"]?.doubleValue,
            minPSNR: params["min_psnr"]?.doubleValue,
            allowedFormats: allowedFormats,
            preserveAlpha: params["preserve_alpha"]?.boolValue ?? true,
            preserveColorSpace: params["preserve_color_space"]?.boolValue ?? true,
            allowResizing: params["allow_resizing"]?.boolValue ?? true,
            metadataPolicy: params["metadata_policy"]?.stringValue.flatMap(MetadataPolicy.parse) ?? .stripAllExceptColorAndProvenance,
            timeBudgetSeconds: params["time_budget_seconds"]?.doubleValue ?? 8.0,
            priority: params["priority"]?.stringValue.flatMap(OptimizationPriority.parse) ?? .balanced
        )
    }
}
