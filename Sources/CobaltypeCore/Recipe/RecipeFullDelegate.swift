import Foundation

/// Default full-capability delegate connecting ALL CobaltypeCore engines
/// (Privacy Redact, Subject Cutout, Editorial Studio, Smart Crop, Platform Pack,
/// AI Forensics, Content-aware Compression, Frame Inspector) to `RecipeEngine`.
public struct DefaultRecipeStepDelegate: RecipeExtendedStepDelegate {
    private let redactEngine = PrivacyRedactEngine()
    private let cutoutEngine = SubjectCutoutEngine()
    private let studioEngine = EditorialStudioEngine()
    private let smartCropEngine = SmartCropEngine()
    private let packEngine = PlatformPackEngine()
    private let forensicsEngine = AIForensicsEngine()
    private let cacEngine = ContentAwareCompressor()
    private let frameEngine = FrameInspectorEngine()

    public init() {}

    public func executeExtendedStep(
        step: RecipeStep,
        surface: inout ImageWorkSurface,
        originalLoaded: LoadedImage,
        outputDirectory: URL?,
        stemName: String
    ) throws -> (summary: String, encodedData: Data?, encodedFormat: ImageFormat?, artifacts: [RecipeArtifactOutput], warnings: [String]) {
        switch step.type {
        case .redact:
            let loaded = surface.asLoadedImage()
            let scanOpts = PrivacyScanOptions(
                detectCredentials: step.params["detect_credentials"]?.boolValue ?? true,
                detectPII: step.params["detect_pii"]?.boolValue ?? true,
                detectNetworkIds: step.params["detect_network"]?.boolValue ?? true,
                detectFaces: step.params["detect_faces"]?.boolValue ?? true,
                detectBarcodes: step.params["detect_barcodes"]?.boolValue ?? true,
                detectLicensePlates: step.params["detect_license_plates"]?.boolValue ?? true,
                customKeywords: step.params["custom_keywords"]?.stringArray ?? []
            )
            var regions: [SensitiveRegion] = []
            if step.params["auto_detect"]?.boolValue ?? true {
                let scan = try redactEngine.scan(loaded: loaded, options: scanOpts)
                regions.append(contentsOf: scan.regions)
            }
            if let manualArr = step.params["regions"]?.stringArray {
                for raw in manualArr {
                    if let r = PixelCropRect.parse(raw) {
                        regions.append(SensitiveRegion(category: .manual, rect: r, confidence: 1.0, maskedPreview: L("手动区域")))
                    }
                }
            }
            let style = step.params["style"]?.stringValue.flatMap(RedactionStyle.parse) ?? .solidColor
            let fill = step.params["fill_color"]?.stringValue.flatMap(RGB8Color.parse) ?? RGB8Color(r: 17, g: 34, b: 62)
            let res = try redactEngine.redact(
                loaded: loaded,
                regions: regions,
                options: PrivacyRedactOptions(
                    defaultStyle: style,
                    fillColor: fill,
                    forceSolidForCredentials: step.params["force_solid_credentials"]?.boolValue ?? true,
                    metadataPolicy: .stripAllExceptColorAndProvenance,
                    runPostExportVerification: step.params["verify"]?.boolValue ?? true,
                    outputFormat: .png
                ),
                scanOptionsForVerification: scanOpts
            )
            try surface.updatePixels(res.redactedRGBA, width: res.width, height: res.height)
            let verStr = res.verification.map { L(" · 复核:{0}", $0.status.rawValue) } ?? ""
            return (L("隐私脱敏处理 {0} 处区域{1}", res.appliedRegions.count, verStr), nil, nil, [], res.warnings)

        case .cutout:
            let loaded = surface.asLoadedImage()
            let bg: CutoutBackground
            if let bgStr = step.params["background"]?.stringValue {
                if bgStr.lowercased() == "transparent" {
                    bg = .transparent
                } else if let c = RGB8Color.parse(bgStr) {
                    bg = .solidColor(c)
                } else {
                    bg = .customImagePath(bgStr)
                }
            } else {
                bg = .transparent
            }
            let opts = SubjectCutoutOptions(
                instanceIndices: step.params["instances"]?.intArray,
                background: bg,
                edgeShift: step.params["edge_shift"]?.doubleValue ?? 0,
                edgeFeather: step.params["edge_feather"]?.doubleValue ?? 0,
                trimTransparentBounds: step.params["trim_transparent"]?.boolValue ?? false,
                exportMaskOnly: step.params["mask_only"]?.boolValue ?? false,
                outputFormat: .png
            )
            let res = try cutoutEngine.cutout(loaded: loaded, options: opts)
            try surface.updatePixels(res.rgbaPixels, width: res.width, height: res.height)
            return (L("主体抠图（选中 {0}/{1} 个实例，输出 {2}×{3}）", res.selectedInstances.count, res.detectedInstanceCount, res.width, res.height), nil, nil, [], res.provenanceAdvisory.warnings)

        case .studioFrame:
            let loaded = surface.asLoadedImage()
            let preset = step.params["preset"]?.stringValue.flatMap(StudioBackdropPreset.parse) ?? .editorialBlueWhite
            let chrome = step.params["chrome"]?.stringValue.flatMap(StudioChromeStyle.parse) ?? .macOSWindow
            let tpl = StudioTemplate(
                name: step.label ?? "Recipe Editorial Studio",
                backdrop: preset,
                customBackgroundColor: step.params["background_color"]?.stringValue.flatMap(RGB8Color.parse),
                chromeStyle: chrome,
                windowTitle: step.params["window_title"]?.stringValue,
                canvasWidth: step.params["canvas_width"]?.intValue,
                canvasHeight: step.params["canvas_height"]?.intValue,
                aspectRatio: step.params["aspect_ratio"]?.stringValue.flatMap(AspectRatioPreset.parseRatio),
                padding: step.params["padding"]?.intValue ?? 72,
                cornerRadius: step.params["corner_radius"]?.doubleValue ?? 14,
                shadowIntensity: step.params["shadow_intensity"]?.doubleValue ?? 0.22,
                issueBadge: step.params["badge"]?.stringValue,
                title: step.params["title"]?.stringValue,
                subtitle: step.params["subtitle"]?.stringValue,
                brandName: step.params["brand"]?.stringValue,
                caption: step.params["caption"]?.stringValue,
                outputFormat: .png
            )
            let res = try studioEngine.render(loaded: loaded, template: tpl)
            try surface.updatePixels(res.rgbaPixels, width: res.width, height: res.height)
            return (L("杂志风精装渲染（{0} · {1}×{2}）", preset.displayName, res.width, res.height), nil, nil, [], res.provenanceAdvisory.warnings)

        case .smartCrop:
            let loaded = surface.asLoadedImage()
            let ratio = step.params["aspect_ratio"]?.stringValue.flatMap(AspectRatioPreset.parseRatio)
                ?? step.params["ratio"]?.doubleValue
                ?? 1.0
            let opts = SmartCropOptions(
                targetAspectRatio: ratio,
                targetWidth: step.params["width"]?.intValue,
                targetHeight: step.params["height"]?.intValue,
                priority: step.params["priority"]?.stringValue.flatMap(SmartCropPriority.parse) ?? .balanced,
                manualAnchorX: step.params["anchor_x"]?.doubleValue,
                manualAnchorY: step.params["anchor_y"]?.doubleValue,
                protectText: step.params["protect_text"]?.boolValue ?? true,
                fallbackStrategy: step.params["fallback"]?.stringValue.flatMap(ExtremeAspectFallbackStrategy.parse) ?? .autoSafe,
                outputFormat: .png
            )
            let res = try smartCropEngine.smartCrop(loaded: loaded, options: opts)
            try surface.updatePixels(res.rgbaPixels, width: res.width, height: res.height)
            return (L("智能裁剪（策略:{0} · 主体完整度 {1}% · {2}×{3}）", res.appliedStrategy, Int(res.subjectCoverageRatio * 100), res.width, res.height), nil, nil, [], res.warnings)

        case .platformPack:
            let loaded = surface.asLoadedImage()
            let presetIds = step.params["presets"]?.stringArray ?? ["xiaohongshu_3x4", "x_post_16x9", "og_image"]
            let outDir = outputDirectory ?? FileManager.default.temporaryDirectory.appendingPathComponent("CobaltypePack_\(UUID().uuidString)", isDirectory: true)
            let rep = try packEngine.exportPackSync(loaded: loaded, stemName: stemName, presetIds: presetIds, outputDir: outDir)
            let artifacts = rep.items.map { item in
                RecipeArtifactOutput(label: item.presetId, path: item.outputPath, format: item.format, bytes: item.bytes, width: item.width, height: item.height)
            }
            return (L("多平台资产包导出完成（成功 {0}/{1} 规格）", rep.succeededCount, rep.totalPresets), nil, nil, artifacts, rep.failures.map(\.error))

        case .auditProvenance:
            let audit = forensicsEngine.audit(
                loaded: originalLoaded,
                options: ForensicsAuditOptions(
                    allowOnlineC2PACertChecks: step.params["allow_online"]?.boolValue ?? false,
                    runVisibleWatermarkOCR: step.params["watermark_ocr"]?.boolValue ?? true,
                    runStatisticalClues: step.params["statistical_clues"]?.boolValue ?? true
                )
            )
            let summary = L("来源审核：{0}（C2PA: {1}）", audit.conclusionLabels.joined(separator: "；"), audit.c2paLayer.statusLabel)
            return (summary, nil, nil, [], audit.c2paLayer.status == .invalidTampered ? [L("检测到 C2PA 签名或哈希篡改！")] : [])

        case .contentAwareCompress:
            let loaded = surface.asLoadedImage()
            let targetBytes: Int
            if let tb = step.params["target_bytes"]?.intValue {
                targetBytes = tb
            } else if let ts = step.params["target_size"]?.stringValue {
                targetBytes = try ByteSizeParser.parse(ts)
            } else {
                targetBytes = 350 * 1024
            }
            var allowed: [ImageFormat]? = nil
            if let fmts = step.params["allowed_formats"]?.stringArray, !fmts.isEmpty {
                allowed = try fmts.map { try ImageProcessingService.parseOutputFormat($0) }
            } else if let single = step.params["format"]?.stringValue, single.lowercased() != "auto" {
                allowed = [try ImageProcessingService.parseOutputFormat(single)]
            }
            let res = try cacEngine.compress(
                loaded: loaded,
                options: ContentAwareCompressionOptions(
                    targetBytes: targetBytes,
                    allowedFormats: allowed,
                    allowResizing: step.params["allow_resizing"]?.boolValue ?? true,
                    metadataPolicy: step.params["metadata_policy"]?.stringValue.flatMap(MetadataPolicy.parse) ?? .stripAllExceptColorAndProvenance
                )
            )
            let summary = String(format: L("%@ · %@ · 加权SSIM %.4f · 边缘保留 %.3f"), res.strategy, ByteSizeParser.format(res.compressedBytes), res.weightedSSIM, res.edgeSharpnessRetention)
            return (summary, res.outputData, res.outputFormat, [], res.provenanceWarnings)

        case .extractFrames:
            let outDir = outputDirectory ?? FileManager.default.temporaryDirectory.appendingPathComponent("CobaltypeFrames_\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
            let makeSheet = step.params["contact_sheet"]?.boolValue ?? true
            var artifacts: [RecipeArtifactOutput] = []
            if makeSheet {
                let sheet = try frameEngine.generateContactSheet(
                    data: originalLoaded.originalData,
                    options: ContactSheetOptions(
                        columns: step.params["columns"]?.intValue ?? 4,
                        maxFrames: step.params["max_frames"]?.intValue ?? 24,
                        maxSheetWidth: step.params["max_width"]?.intValue ?? 1600
                    )
                )
                let sheetURL = outDir.appendingPathComponent("\(stemName)_contact_sheet.\(sheet.outputFormat.fileExtension)")
                try sheet.outputData.write(to: sheetURL, options: .atomic)
                artifacts.append(RecipeArtifactOutput(label: "contact_sheet", path: sheetURL.path, format: sheet.outputFormat.rawValue, bytes: sheet.outputData.count, width: sheet.width, height: sheet.height))
            }
            if let indices = step.params["indices"]?.intArray {
                let session = try frameEngine.openSession(data: originalLoaded.originalData)
                for idx in indices {
                    let frame = try frameEngine.extractFrame(from: session, index: idx, format: .png)
                    let fURL = outDir.appendingPathComponent(String(format: "%@_frame_%04d.png", stemName, idx))
                    try frame.outputData.write(to: fURL, options: .atomic)
                    artifacts.append(RecipeArtifactOutput(label: "frame_\(idx)", path: fURL.path, format: "png", bytes: frame.outputData.count, width: frame.width, height: frame.height))
                }
            }
            return (L("动态帧提取完成（导出 {0} 个文件）", artifacts.count), nil, nil, artifacts, [])

        default:
            throw RecipeEngineError.unsupportedStep(step.type.rawValue)
        }
    }
}

private final class LockedResultBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<T, Error>?

    func set(_ res: Result<T, Error>) {
        lock.lock()
        result = res
        lock.unlock()
    }

    func get() throws -> T {
        lock.lock()
        defer { lock.unlock() }
        guard let result else {
            throw ImageOperationError.processingFailed(L("异步步骤未返回结果。"))
        }
        return try result.get()
    }
}
