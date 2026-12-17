import AppKit
import Foundation
import CobaltypeCore
import UniformTypeIdentifiers

extension WorkspaceViewModel {

    // MARK: - Module & Selection Lifecycle

    func onActiveModuleChanged(from old: AppToolModule, to next: AppToolModule) {
        if old == .aiForensics { clearForensics() }
        if old == .privacyRedact {
            privacyScanTask?.cancel()
            redactIsScanning = false
        }
        if old == .subjectCutout {
            cutoutDetectionTask?.cancel()
            cutoutIsProcessing = false
        }
        if old == .frameInspector {
            stopAnimationPlayback()
        }
        if next == .resize {
            syncResizeDimensionsToSelectedIfNeeded()
        }
        if next == .transform {
            refreshTransformPreviewForSelected()
        }
        switch next {
        case .compress, .resize, .convert, .transform, .editorialStudio:
            recompressAllNow()
        case .privacyRedact:
            redactRegions = []
            if let item = selectedItem { scanPrivacyForSelected(item: item) }
        case .subjectCutout:
            if let item = selectedItem { detectAndRunCutout(item: item) }
        case .platformPack:
            break
        case .frameInspector:
            if let item = selectedItem { loadAnimationSession(for: item) }
        case .qualityLab:
            if let item = selectedItem { runQualityLabForSelected(item: item) }
        case .aiForensics:
            if let item = selectedItem { runForensicsForSelected(item: item) }
        case .recipeEngine:
            refreshRecipeDryRun()
        }
    }

    func onSelectedItemChanged() {
        if activeModule == .aiForensics { clearForensics() }
        stopAnimationPlayback()
        guard let item = selectedItem else { return }
        switch activeModule {
        case .transform:
            refreshTransformPreviewForSelected()
        case .privacyRedact:
            redactRegions = []
            lastRedactVerification = nil
            redactShowRedactedPreview = false
            scanPrivacyForSelected(item: item)
        case .subjectCutout:
            cutoutBrushStrokes = []
            detectAndRunCutout(item: item)
        case .frameInspector:
            loadAnimationSession(for: item)
        case .qualityLab:
            runQualityLabForSelected(item: item)
        case .aiForensics:
            runForensicsForSelected(item: item)
        case .recipeEngine:
            refreshRecipeDryRun()
        default:
            break
        }
    }

    // MARK: - Smart Optimizer & Content-Aware Compression (Module 1 Enhancement)

    func processItemWithSmartOptimizer(_ item: WorkspaceImageItem) {
        let itemID = item.id
        let loaded = item.loaded
        let contentAware = useContentAwareCompression
        let targetB = currentTargetBytes
        let minS = useSmartOptimizer ? optimizerMinSSIM : nil
        let allowResize = allowResizing
        let metaPolicy = metadataPolicy
        let priority: OptimizationPriority = contentAware ? .textAndEdges : optimizerPriority

        let allowedFmts: [ImageFormat]?
        switch formatPolicy {
        case .fixed(let f): allowedFmts = [f]
        case .keepOriginal: allowedFmts = loaded.info.format.canCompressNatively ? [loaded.info.format] : nil
        case .smartAuto: allowedFmts = nil
        }

        let constraints = OptimizationConstraints(
            maxBytes: mode == .targetSize ? targetB : nil,
            minSSIM: minS,
            allowedFormats: allowedFmts,
            preserveAlpha: true,
            allowResizing: allowResize,
            metadataPolicy: metaPolicy,
            priority: priority
        )
        let opt = optimizerEngine
        let cac = cacEngine

        item.state = .compressing(progress: 0.1, stage: contentAware ? L("正在执行内容感知权重分析…") : L("正在执行多目标约束求解…"))

        let task = Task { [weak self] in
            do {
                let res: (OptimizationResult, ImportanceMapSummary?, NSImage?) = try await CobaltypeBlockingExecutor.run {
                    var weights: [Double]? = nil
                    var impSummary: ImportanceMapSummary? = nil
                    if contentAware {
                        let map = cac.buildImportanceMap(loaded: loaded)
                        weights = map.weights
                        impSummary = map.summary
                    }
                    let optRes = try opt.optimize(loaded: loaded, constraints: constraints, spatialWeights: weights)
                    try Task.checkCancellation()
                    let previewData = (optRes.selected ?? optRes.bestCompromise)?.data
                    let preview = previewData.flatMap { FormatHelpers.makePreviewNSImage(from: $0) }
                    return (optRes, impSummary, preview)
                }

                guard !Task.isCancelled,
                      let vm = self,
                      let target = vm.items.first(where: { $0.id == itemID }) else { return }

                vm.lastOptimizationResult = res.0
                vm.lastImportanceSummary = res.1

                if res.0.status == .feasible, let winner = res.0.selected {
                    target.result = CompressionResult(
                        outputData: winner.data,
                        outputFormat: winner.format,
                        originalBytes: loaded.info.byteCount,
                        compressedBytes: winner.summary.bytes,
                        targetBytes: vm.mode == .targetSize ? targetB : nil,
                        originalWidth: loaded.info.width,
                        originalHeight: loaded.info.height,
                        outputWidth: winner.summary.width,
                        outputHeight: winner.summary.height,
                        strategy: winner.summary.isMathematicalLossless ? .originalKept : .qualitySearch(quality: winner.summary.ssim),
                        qualityReport: QualityReport(
                            isPixelLossless: winner.summary.isMathematicalLossless,
                            ssim: winner.summary.weightedSSIM ?? winner.summary.ssim,
                            psnr: winner.summary.psnrDb ?? .infinity
                        ),
                        reachedTarget: true,
                        elapsedSeconds: res.0.elapsedSeconds,
                        note: contentAware
                            ? L("内容感知优化（{0} · Pareto 前沿 {1} 个）", winner.summary.strategy, res.0.paretoFront.count)
                            : L("多目标约束达成（{0} · Pareto 前沿 {1} 个）", winner.summary.strategy, res.0.paretoFront.count)
                    )
                    target.operationResult = nil
                    target.compressedPreview = res.2
                    target.state = .completed
                } else {
                    target.result = nil
                    target.operationResult = nil
                    target.compressedPreview = res.2
                    let msg = res.0.violations.first?.explanation ?? L("硬约束无法同时满足，请调整体积或 SSIM 阈值。")
                    target.state = .failed(msg)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let target = self?.items.first(where: { $0.id == itemID }) else { return }
                target.state = .failed(error.localizedDescription)
            }
        }
        processingTasks[itemID] = task
    }

    // MARK: - Dispatch New Workstation Modules

    func processWorkstationModuleItem(_ item: WorkspaceImageItem, module: AppToolModule) {
        switch module {
        case .editorialStudio:
            renderEditorialStudio(item: item)
        case .privacyRedact:
            if item.id == selectedItem?.id {
                scanPrivacyForSelected(item: item)
            }
        case .subjectCutout:
            if item.id == selectedItem?.id {
                detectAndRunCutout(item: item)
            }
        case .frameInspector:
            if item.id == selectedItem?.id {
                loadAnimationSession(for: item)
            }
        case .qualityLab:
            if item.id == selectedItem?.id {
                runQualityLabForSelected(item: item)
            }
        case .aiForensics:
            if item.id == selectedItem?.id {
                runForensicsForSelected(item: item)
            }
        case .platformPack, .recipeEngine:
            item.state = .completed
        default:
            break
        }
    }

    // MARK: - Smart Crop Integration (Module 4)

    func applySmartCropToSelected() {
        guard let item = selectedItem else { return }
        let ratio = transformAspectPreset.ratio ?? 1.0
        let loaded = item.loaded
        let priority = smartCropPriority
        let fallback = smartCropFallback
        let sc = smartCropEngine

        item.state = .compressing(progress: 0.25, stage: L("正在通过 Vision 检测主体构图…"))
        Task { [weak self] in
            do {
                let res = try await CobaltypeBlockingExecutor.run {
                    try sc.smartCrop(
                        loaded: loaded,
                        options: SmartCropOptions(
                            targetAspectRatio: ratio,
                            priority: priority,
                            protectText: true,
                            fallbackStrategy: fallback
                        )
                    )
                }
                guard let vm = self else { return }
                vm.detectedCropRegions = res.detectedRegions
                vm.lastSmartCropNote = res.warnings.first ?? L("智能构图策略：{0}（主体完整度 {1}%）", res.appliedStrategy, Int(res.subjectCoverageRatio * 100))
                if let rect = res.chosenCropRect {
                    vm.transformRotation = .deg0
                    vm.transformFlipH = false
                    vm.transformFlipV = false
                    vm.normalizedCrop = NormalizedCropRect(
                        x: Double(rect.x) / Double(max(1, loaded.info.width)),
                        y: Double(rect.y) / Double(max(1, loaded.info.height)),
                        width: Double(rect.width) / Double(max(1, loaded.info.width)),
                        height: Double(rect.height) / Double(max(1, loaded.info.height))
                    )
                } else {
                    // Pad / extend backdrop result directly applied as output preview
                    let preview = FormatHelpers.makePreviewNSImage(from: res.outputData)
                    item.operationResult = ImageOperationResult(
                        operation: "smart_crop",
                        outputData: res.outputData,
                        outputFormat: res.outputFormat,
                        originalBytes: loaded.info.byteCount,
                        outputBytes: res.outputData.count,
                        originalWidth: loaded.info.width,
                        originalHeight: loaded.info.height,
                        outputWidth: res.width,
                        outputHeight: res.height,
                        summary: L("智能构图（{0} · 零主体截断）", res.appliedStrategy),
                        elapsedSeconds: res.elapsedSeconds
                    )
                    item.result = nil
                    item.compressedPreview = preview
                    item.state = .completed
                    vm.previewTransformOutput = true
                }
                vm.showToast(vm.lastSmartCropNote ?? L("已完成主体感知智能构图"), systemImage: "viewfinder")
            } catch {
                self?.errorAlertMessage = error.localizedDescription
                item.state = .failed(error.localizedDescription)
            }
        }
    }

    // MARK: - Module 5: Privacy Redact

    func scanPrivacyForSelected(item: WorkspaceImageItem? = nil) {
        guard let target = item ?? selectedItem else { return }
        privacyScanTask?.cancel()
        processingTasks[target.id]?.cancel()
        target.state = .idle
        target.operationResult = nil
        target.result = nil
        target.compressedPreview = nil
        redactIsScanning = true
        redactShowRedactedPreview = false
        redactRegions = target.manualRegions
        lastRedactVerification = nil
        lastRedactWarnings = []
        let loaded = target.loaded
        let keywords = redactCustomKeywordsText
            .split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let opts = PrivacyScanOptions(customKeywords: keywords)
        let eng = redactEngine

        privacyScanTask = Task { [weak self] in
            do {
                let report = try await CobaltypeBlockingExecutor.run {
                    try eng.scan(loaded: loaded, options: opts)
                }
                guard !Task.isCancelled, let vm = self,
                      vm.activeModule == .privacyRedact, vm.selectedItemID == target.id else { return }
                vm.redactIsScanning = false
                vm.redactRegions = report.regions + vm.redactRegions.filter { $0.category == .manual }
                vm.lastRedactVerification = nil
                vm.lastRedactWarnings = []
                // Even with no regions, export through the metadata privacy policy.
                vm.applyRedactionForSelected()
            } catch {
                guard !Task.isCancelled, self?.selectedItemID == target.id else { return }
                self?.redactIsScanning = false
                target.state = .failed(error.localizedDescription)
                self?.errorAlertMessage = error.localizedDescription
            }
        }
    }

    func toggleRedactRegion(id: String) {
        guard let idx = redactRegions.firstIndex(where: { $0.id == id }) else { return }
        redactRegions[idx].selected.toggle()
        applyRedactionForSelected()
    }

    func addManualRedactRegion(_ rect: PixelCropRect) {
        let region = SensitiveRegion(
            category: .manual,
            rect: rect,
            confidence: 1.0,
            maskedPreview: L("手动区域 {0}×{1}", rect.width, rect.height),
            selected: true,
            styleOverride: redactStyle,
            detectorSource: "manual"
        )
        redactRegions.append(region)
        applyRedactionForSelected()
    }

    func removeRedactRegion(id: String) {
        redactRegions.removeAll { $0.id == id }
        applyRedactionForSelected()
    }

    func applyRedactionForSelected() {
        guard activeModule == .privacyRedact, let target = selectedItem else { return }
        target.manualRegions = redactRegions.filter { $0.category == .manual }
        guard !redactIsScanning else { return }
        let itemID = target.id
        processingTasks[itemID]?.cancel()
        lastRedactVerification = nil
        let loaded = target.loaded
        let regions = redactRegions
        let style = redactStyle
        let fill = redactFillColor
        let forceSolid = redactForceSolidCredentials
        let keywords = redactCustomKeywordsText
            .split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let scanOpts = PrivacyScanOptions(customKeywords: keywords)
        let redactOpts = PrivacyRedactOptions(
            defaultStyle: style,
            fillColor: fill,
            forceSolidForCredentials: forceSolid,
            metadataPolicy: metadataPolicy == .keepAll ? .stripPrivacyOnly : metadataPolicy,
            runPostExportVerification: true
        )
        let eng = redactEngine

        target.state = .compressing(progress: 0.3, stage: L("正在执行不可逆像素脱敏与二次复核…"))
        let task = Task { [weak self] in
            do {
                let output: (PrivacyRedactResult, NSImage?) = try await CobaltypeBlockingExecutor.run {
                    let res = try eng.redact(loaded: loaded, regions: regions, options: redactOpts, scanOptionsForVerification: scanOpts)
                    let prev = FormatHelpers.makePreviewNSImage(from: res.outputData)
                    return (res, prev)
                }
                guard !Task.isCancelled,
                      let vm = self,
                      let item = vm.items.first(where: { $0.id == itemID }) else { return }
                if vm.activeModule == .privacyRedact && vm.selectedItemID == itemID {
                    vm.lastRedactVerification = output.0.verification
                    vm.lastRedactWarnings = output.0.warnings
                }
                item.result = nil
                item.operationResult = ImageOperationResult(
                    operation: "redact",
                    outputData: output.0.outputData,
                    outputFormat: output.0.outputFormat,
                    originalBytes: loaded.info.byteCount,
                    outputBytes: output.0.outputData.count,
                    originalWidth: loaded.info.width,
                    originalHeight: loaded.info.height,
                    outputWidth: output.0.width,
                    outputHeight: output.0.height,
                    summary: L("已不可逆脱敏 {0} 处区域", output.0.appliedRegions.count),
                    elapsedSeconds: output.0.elapsedSeconds
                )
                item.compressedPreview = output.1
                item.state = .completed
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let item = self?.items.first(where: { $0.id == itemID }) else { return }
                item.state = .failed(error.localizedDescription)
            }
        }
        processingTasks[itemID] = task
    }

    // MARK: - Module 6: Subject Cutout

    func detectAndRunCutout(item: WorkspaceImageItem? = nil) {
        guard let target = item ?? selectedItem else { return }
        cutoutDetectionTask?.cancel()
        processingTasks[target.id]?.cancel()
        target.state = .idle
        target.operationResult = nil
        target.result = nil
        target.compressedPreview = nil
        cutoutMaskPreview = nil
        cutoutInstances = []
        cutoutSelectedInstanceIDs = []
        cutoutIsProcessing = true
        cutoutErrorMessage = nil
        let loaded = target.loaded
        let eng = cutoutEngine

        cutoutDetectionTask = Task { [weak self] in
            do {
                let det = try await CobaltypeBlockingExecutor.run {
                    try eng.detectSubjects(loaded: loaded)
                }
                guard !Task.isCancelled, let vm = self,
                      vm.activeModule == .subjectCutout, vm.selectedItemID == target.id else { return }
                vm.cutoutInstances = det.instances
                vm.cutoutSelectedInstanceIDs = Set(det.instances.map(\.index))
                if det.instances.isEmpty {
                    vm.cutoutIsProcessing = false
                    vm.cutoutErrorMessage = L("未检测到明显前景主体，请更换主体更清晰的图片。")
                    target.state = .completed
                } else {
                    vm.runCutoutForSelected()
                }
            } catch {
                guard !Task.isCancelled, self?.selectedItemID == target.id else { return }
                self?.cutoutIsProcessing = false
                self?.cutoutErrorMessage = error.localizedDescription
            }
        }
    }

    func toggleCutoutInstance(_ index: Int) {
        if cutoutSelectedInstanceIDs.contains(index) {
            if cutoutSelectedInstanceIDs.count > 1 {
                cutoutSelectedInstanceIDs.remove(index)
            }
        } else {
            cutoutSelectedInstanceIDs.insert(index)
        }
        runCutoutForSelected()
    }

    func appendCutoutBrushStroke(x: Double, y: Double) {
        guard cutoutBrushTool != .none else { return }
        let mode: CutoutBrushStroke.Mode = (cutoutBrushTool == .add) ? .add : .erase
        cutoutBrushStrokes.append(CutoutBrushStroke(mode: mode, x: x, y: y, radius: cutoutBrushRadius, softness: 0.30))
        runCutoutForSelected()
    }

    func clearCutoutBrushStrokes() {
        cutoutBrushStrokes.removeAll()
        runCutoutForSelected()
    }

    func runCutoutForSelected() {
        guard activeModule == .subjectCutout, !cutoutInstances.isEmpty, let target = selectedItem else { return }
        processingTasks[target.id]?.cancel()
        let itemID = target.id
        let loaded = target.loaded
        let chosen: [Int]? = cutoutSelectedInstanceIDs.isEmpty ? nil : Array(cutoutSelectedInstanceIDs).sorted()
        let bg: CutoutBackground
        switch cutoutBackgroundPreset {
        case .transparent: bg = .transparent
        case .pureWhite: bg = .solidColor(.white)
        case .porcelain: bg = .solidColor(RGB8Color(r: 237, g: 242, b: 248))
        case .editorialGradient: bg = .linearGradient(start: RGB8Color(r: 235, g: 242, b: 254), end: RGB8Color(r: 30, g: 86, b: 197), angleDegrees: 135)
        }
        let opts = SubjectCutoutOptions(
            instanceIndices: chosen,
            background: bg,
            edgeShift: cutoutEdgeShift,
            edgeFeather: cutoutEdgeFeather,
            brushStrokes: cutoutBrushStrokes,
            trimTransparentBounds: cutoutTrimTransparent,
            metadataPolicy: metadataPolicy
        )
        let eng = cutoutEngine
        cutoutIsProcessing = true
        cutoutErrorMessage = nil
        target.state = .compressing(progress: 0.3, stage: L("正在通过 Vision 分割前景主体…"))

        let task = Task { [weak self] in
            do {
                let output: (SubjectCutoutResult, NSImage?, NSImage?) = try await CobaltypeBlockingExecutor.run {
                    let res = try eng.cutout(loaded: loaded, options: opts)
                    let prev = FormatHelpers.makePreviewNSImage(from: res.outputData)
                    // Build grayscale mask preview CGImage
                    var maskRGBA = [UInt8](repeating: 255, count: loaded.info.width * loaded.info.height * 4)
                    for p in 0..<min(res.maskAlpha.count, loaded.info.width * loaded.info.height) {
                        let v = res.maskAlpha[p]
                        maskRGBA[p * 4] = v; maskRGBA[p * 4 + 1] = v; maskRGBA[p * 4 + 2] = v; maskRGBA[p * 4 + 3] = 255
                    }
                    let maskNS = ImageLoader.makeCGImage(
                        rgbaPixels: maskRGBA, width: loaded.info.width, height: loaded.info.height,
                        colorSpace: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), hasAlpha: false
                    ).map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
                    return (res, prev, maskNS)
                }

                guard !Task.isCancelled,
                      let vm = self,
                      let item = vm.items.first(where: { $0.id == itemID }) else { return }
                if vm.activeModule == .subjectCutout && vm.selectedItemID == itemID {
                    vm.cutoutIsProcessing = false
                    vm.cutoutMaskPreview = output.2
                }
                item.result = nil
                item.operationResult = ImageOperationResult(
                    operation: "cutout",
                    outputData: output.0.outputData,
                    outputFormat: output.0.outputFormat,
                    originalBytes: loaded.info.byteCount,
                    outputBytes: output.0.outputData.count,
                    originalWidth: loaded.info.width,
                    originalHeight: loaded.info.height,
                    outputWidth: output.0.width,
                    outputHeight: output.0.height,
                    summary: L("智能抠图（{0}/{1} 个主体）", output.0.selectedInstances.count, output.0.detectedInstanceCount),
                    elapsedSeconds: output.0.elapsedSeconds
                )
                item.compressedPreview = output.1
                item.state = .completed
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let vm = self, let item = vm.items.first(where: { $0.id == itemID }) else { return }
                if vm.activeModule == .subjectCutout && vm.selectedItemID == itemID {
                    vm.cutoutIsProcessing = false
                    vm.cutoutErrorMessage = error.localizedDescription
                }
                item.state = .failed(error.localizedDescription)
            }
        }
        processingTasks[itemID] = task
    }

    // MARK: - Module 7: Editorial Studio

    func renderEditorialStudio(item: WorkspaceImageItem) {
        let itemID = item.id
        let loaded = item.loaded
        let tpl = studioTemplate
        let eng = studioEngine
        item.state = .compressing(progress: 0.3, stage: L("正在渲染蓝白杂志精装画布…"))

        let task = Task { [weak self] in
            do {
                let output: (EditorialStudioResult, NSImage?) = try await CobaltypeBlockingExecutor.run {
                    let res = try eng.render(loaded: loaded, template: tpl)
                    let prev = FormatHelpers.makePreviewNSImage(from: res.outputData)
                    return (res, prev)
                }
                guard !Task.isCancelled,
                      let target = self?.items.first(where: { $0.id == itemID }) else { return }
                target.result = nil
                target.operationResult = ImageOperationResult(
                    operation: "editorial_studio",
                    outputData: output.0.outputData,
                    outputFormat: output.0.outputFormat,
                    originalBytes: loaded.info.byteCount,
                    outputBytes: output.0.outputData.count,
                    originalWidth: loaded.info.width,
                    originalHeight: loaded.info.height,
                    outputWidth: output.0.width,
                    outputHeight: output.0.height,
                    summary: L("杂志精装 · {0} · {1}", tpl.backdrop.displayName, tpl.chromeStyle.displayName),
                    elapsedSeconds: output.0.elapsedSeconds
                )
                target.compressedPreview = output.1
                target.state = .completed
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let target = self?.items.first(where: { $0.id == itemID }) else { return }
                target.state = .failed(error.localizedDescription)
            }
        }
        processingTasks[itemID] = task
    }

    func exportStudioTemplateJSON() {
        let panel = NSSavePanel()
        panel.title = L("导出杂志精装模板 (JSON)")
        panel.nameFieldStringValue = "cobaltype_studio_template.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try studioTemplate.toJSONString().write(to: url, atomically: true, encoding: .utf8)
            showToast(L("已导出精装模板 {0}", url.lastPathComponent), systemImage: "doc.badge.arrow.up", revealURL: url)
        } catch {
            errorAlertMessage = error.localizedDescription
        }
    }

    func importStudioTemplateJSON() {
        let panel = NSOpenPanel()
        panel.title = L("导入杂志精装模板 (JSON)")
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            studioTemplate = try StudioTemplate.fromJSON(try Data(contentsOf: url))
            showToast(L("已载入模板：{0}", studioTemplate.name), systemImage: "checkmark.circle.fill")
        } catch {
            errorAlertMessage = L("无法解析模板 JSON：{0}", error.localizedDescription)
        }
    }

    // MARK: - Module 8: Platform Pack & AppIcons

    func togglePlatformPreset(_ id: String) {
        if selectedPlatformPresetIDs.contains(id) {
            selectedPlatformPresetIDs.remove(id)
        } else {
            selectedPlatformPresetIDs.insert(id)
        }
    }

    func exportPlatformPackToFolder() {
        guard let item = selectedItem, !selectedPlatformPresetIDs.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.title = L("选择多规格资产包导出目录")
        panel.prompt = L("导出到此处")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let folder = panel.url else { return }

        isExportingPack = true
        let loaded = item.loaded
        let stem = item.baseFileName
        let presetIds = Array(selectedPlatformPresetIDs).sorted()
        let eng = packEngine
        let meta = metadataPolicy

        Task { [weak self] in
            do {
                let rep = try await eng.exportPack(
                    loaded: loaded, stemName: stem, presetIds: presetIds,
                    outputDir: folder, metadataPolicy: meta
                )
                guard let vm = self else { return }
                vm.isExportingPack = false
                vm.lastPlatformPackReport = rep
                vm.showToast(L("已并行导出 {0}/{1} 个平台规格（{2} ms）", rep.succeededCount, rep.totalPresets, rep.elapsedMs), systemImage: "square.grid.2x2.fill", revealURL: folder)
            } catch {
                self?.isExportingPack = false
                self?.errorAlertMessage = error.localizedDescription
            }
        }
    }

    func generateAppIconsToFolder() {
        guard let item = selectedItem else { return }
        let panel = NSOpenPanel()
        panel.title = L("选择 macOS AppIcon 与 Web 图标导出目录")
        panel.prompt = L("生成到此处")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let folder = panel.url else { return }

        isExportingPack = true
        let loaded = item.loaded
        let eng = packEngine
        Task { [weak self] in
            do {
                let rep = try await CobaltypeBlockingExecutor.run {
                    try eng.generateAppIcons(loaded: loaded, outputDir: folder, includeWebIcons: true, buildICNS: true)
                }
                guard let vm = self else { return }
                vm.isExportingPack = false
                vm.lastAppIconReport = rep
                vm.showToast(L("已生成 AppIcon.icns 与 {0} 个图标文件", rep.generatedFiles.count), systemImage: "app.badge.checkmark", revealURL: folder)
            } catch {
                self?.isExportingPack = false
                self?.errorAlertMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Module 9: Frame Inspector

    func loadAnimationSession(for item: WorkspaceImageItem) {
        stopAnimationPlayback()
        animDeletedFrames = []
        let data = item.loaded.originalData
        let eng = frameEngine
        Task { [weak self] in
            do {
                let (session, firstFrame): (AnimatedImageSession, NSImage) = try await CobaltypeBlockingExecutor.run {
                    let s = try eng.openSession(data: data)
                    let cg = try s.renderCompositedCGImage(at: 0)
                    return (s, NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                }
                guard let vm = self else { return }
                vm.animSession = session
                vm.animReport = session.report
                vm.animCurrentFrame = 0
                vm.animFramePreview = firstFrame
                item.state = .completed
            } catch {
                self?.animSession = nil
                self?.animReport = nil
                self?.animFramePreview = item.originalPreview
            }
        }
    }

    func seekAnimationFrame(_ index: Int) {
        guard let session = animSession, session.report.frameCount > 0 else { return }
        let clamped = max(0, min(session.report.frameCount - 1, index))
        animCurrentFrame = clamped
        Task { [weak self] in
            let img: NSImage? = await CobaltypeBlockingExecutor.runNonThrowing {
                guard let cg = try? session.renderCompositedCGImage(at: clamped) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }
            if let img, self?.animCurrentFrame == clamped {
                self?.animFramePreview = img
            }
        }
    }

    func toggleAnimationPlayback() {
        if animIsPlaying {
            stopAnimationPlayback()
        } else {
            startAnimationPlayback()
        }
    }

    func startAnimationPlayback() {
        guard let session = animSession, session.report.frameCount > 1 else { return }
        animPlaybackTask?.cancel()
        animIsPlaying = true
        animPlaybackTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let vm = self, vm.animIsPlaying, let rep = vm.animReport else { break }
                let cur = vm.animCurrentFrame
                let dur = max(0.02, rep.frames[cur].durationSeconds / max(0.1, vm.animPlaybackSpeed))
                try? await Task.sleep(for: .milliseconds(Int((dur * 1000.0).rounded())))
                guard !Task.isCancelled, vm.animIsPlaying else { break }
                let next = cur + 1
                if next < rep.frameCount {
                    vm.seekAnimationFrame(next)
                } else if vm.animLoop {
                    vm.seekAnimationFrame(0)
                } else {
                    vm.animIsPlaying = false
                    break
                }
            }
        }
    }

    func stopAnimationPlayback() {
        animIsPlaying = false
        animPlaybackTask?.cancel()
        animPlaybackTask = nil
    }

    func exportCurrentAnimationFrame() {
        guard let session = animSession, let item = selectedItem else { return }
        let idx = animCurrentFrame
        let panel = NSSavePanel()
        panel.title = L("导出第 #{0} 帧（原分辨率合帧）", idx)
        panel.nameFieldStringValue = String(format: "%@_frame_%04d.png", item.baseFileName, idx)
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let extracted = try frameEngine.extractFrame(from: session, index: idx, format: .png)
            try extracted.outputData.write(to: url, options: .atomic)
            showToast(L("已导出第 #{0} 帧（{1}×{2}）", idx, extracted.width, extracted.height), systemImage: "photo.badge.checkmark", revealURL: url)
        } catch {
            errorAlertMessage = error.localizedDescription
        }
    }

    func copyCurrentAnimationFrame() {
        guard let session = animSession else { return }
        let idx = animCurrentFrame
        do {
            let extracted = try frameEngine.extractFrame(from: session, index: idx, format: .png)
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setData(extracted.outputData, forType: .png)
            showToast(L("已复制第 #{0} 帧原图到剪贴板", idx), systemImage: "doc.on.clipboard.fill")
        } catch {
            errorAlertMessage = error.localizedDescription
        }
    }

    func exportAnimationContactSheet() {
        guard let item = selectedItem else { return }
        let panel = NSSavePanel()
        panel.title = L("导出逐帧总览图 (Contact Sheet)")
        panel.nameFieldStringValue = "\(item.baseFileName)_contact_sheet.png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let data = item.loaded.originalData
        let eng = frameEngine
        Task { [weak self] in
            do {
                let sheet = try await CobaltypeBlockingExecutor.run {
                    try eng.generateContactSheet(data: data, options: ContactSheetOptions(columns: 4, maxFrames: 24, maxSheetWidth: 1600))
                }
                try sheet.outputData.write(to: url, options: .atomic)
                self?.showToast(L("已导出 Contact Sheet（{0} 帧）", sheet.includedFrameIndices.count), systemImage: "square.grid.3x3.fill", revealURL: url)
            } catch {
                self?.errorAlertMessage = error.localizedDescription
            }
        }
    }

    func exportEditedAnimationToDisk(asAPNG: Bool) {
        guard let item = selectedItem else { return }
        let panel = NSSavePanel()
        panel.title = L("导出编辑后的动态图")
        panel.nameFieldStringValue = "\(item.baseFileName)_edited.\(asAPNG ? "png" : "gif")"
        panel.allowedContentTypes = [asAPNG ? .png : .gif]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let data = item.loaded.originalData
        let opts = AnimationEditOptions(
            deleteIndices: Array(animDeletedFrames).sorted(),
            speedMultiplier: animPlaybackSpeed,
            outputFormat: asAPNG ? .png : .gif
        )
        let eng = frameEngine
        Task { [weak self] in
            do {
                let res = try await CobaltypeBlockingExecutor.run {
                    try eng.editAnimation(data: data, options: opts)
                }
                try res.data.write(to: url, options: .atomic)
                self?.showToast(L("已导出动态图（{0} 帧 · {1}s）", res.frameCount, res.totalDurationSeconds), systemImage: "film.stack", revealURL: url)
            } catch {
                self?.errorAlertMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Module 10: Quality Lab

    func runQualityLabForSelected(item: WorkspaceImageItem? = nil) {
        guard let target = item ?? selectedItem else { return }
        qualityIsAnalyzing = true
        let refLoaded = target.loaded
        let candData = target.activeOutputData
        let evalOCR = qualityEvaluateOCR
        let gain = qualityHeatmapGain
        let compEng = engine
        let compOpts = currentCompressionOptions

        Task { [weak self] in
            do {
                let output: (QualityComparisonReport, NSImage?) = try await CobaltypeBlockingExecutor.run {
                    let actualCandData: Data
                    if let existing = candData {
                        actualCandData = existing
                    } else {
                        actualCandData = try compEng.compress(loaded: refLoaded, options: compOpts).outputData
                    }
                    let candLoaded = try ImageLoader.load(data: actualCandData)
                    let align: ResolutionAlignmentMode = (refLoaded.info.width == candLoaded.info.width && refLoaded.info.height == candLoaded.info.height)
                        ? .strictExactOnly : .upscaleCandidateToReference
                    let rep = try QualityLab.compare(reference: refLoaded, candidate: candLoaded, alignment: align, evaluateOCR: evalOCR)
                    let hm = try QualityLab.generateDifferenceHeatmap(reference: refLoaded, candidate: candLoaded, alignment: .upscaleCandidateToReference, gain: gain)
                    let hmNS = NSImage(cgImage: hm.cgImage, size: NSSize(width: hm.width, height: hm.height))
                    return (rep, hmNS)
                }
                guard let vm = self else { return }
                vm.qualityIsAnalyzing = false
                vm.qualityReport = output.0
                vm.qualityHeatmapImage = output.1
                target.state = .completed
            } catch {
                self?.qualityIsAnalyzing = false
                self?.errorAlertMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Module 11: AI Forensics

    private func clearForensics() {
        forensicsTask?.cancel()
        forensicsTask = nil
        forensicsIsAuditing = false
        forensicsReport = nil
    }

    func runForensicsForSelected(item: WorkspaceImageItem? = nil) {
        guard let target = item ?? selectedItem else { return }
        clearForensics()
        forensicsIsAuditing = true
        let loaded = target.loaded
        let opts = ForensicsAuditOptions(
            allowOnlineC2PACertChecks: forensicsAllowOnline,
            runVisibleWatermarkOCR: forensicsRunWatermarkOCR,
            runStatisticalClues: forensicsRunStats
        )
        let eng = forensicsEngine
        forensicsTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let rep = await CobaltypeBlockingExecutor.runNonThrowing {
                eng.audit(loaded: loaded, options: opts)
            }
            guard !Task.isCancelled, let vm = self, vm.activeModule == .aiForensics,
                  vm.selectedItem?.id == target.id else { return }
            vm.forensicsIsAuditing = false
            vm.forensicsReport = rep
            target.state = .completed
        }
    }

    // MARK: - Module 12: Recipe Engine

    func selectBuiltInRecipe(_ recipe: Recipe) {
        activeRecipe = recipe
        recipeExecutionReport = nil
        refreshRecipeDryRun()
    }

    func toggleRecipeStep(id: String) {
        guard let idx = activeRecipe.steps.firstIndex(where: { $0.id == id }) else { return }
        activeRecipe.steps[idx].enabled.toggle()
        refreshRecipeDryRun()
    }

    func moveRecipeStep(index: Int, direction: Int) {
        let target = index + direction
        guard index >= 0, index < activeRecipe.steps.count, target >= 0, target < activeRecipe.steps.count else { return }
        activeRecipe.steps.swapAt(index, target)
        refreshRecipeDryRun()
    }

    func refreshRecipeDryRun() {
        recipeDryRunPlan = recipeEngine.dryRun(recipe: activeRecipe, input: selectedItem?.loaded)
    }

    func runActiveRecipeOnSelected() {
        guard let target = selectedItem else { return }
        isRunningRecipe = true
        let recipe = activeRecipe
        let loaded = target.loaded
        let eng = recipeEngine
        let itemID = target.id
        target.state = .compressing(progress: 0.2, stage: L("正在执行内存级流水线「{0}」…", recipe.name))

        Task { [weak self] in
            do {
                let output: (RecipeExecutionOutput, NSImage?) = try await CobaltypeBlockingExecutor.run {
                    let res = try eng.execute(recipe: recipe, loaded: loaded)
                    let prev = res.primaryData.flatMap { FormatHelpers.makePreviewNSImage(from: $0) }
                    return (res, prev)
                }
                guard let vm = self, let item = vm.items.first(where: { $0.id == itemID }) else { return }
                vm.isRunningRecipe = false
                vm.recipeExecutionReport = output.0.report
                if let d = output.0.primaryData, let f = output.0.primaryFormat {
                    item.result = nil
                    item.operationResult = ImageOperationResult(
                        operation: "recipe",
                        outputData: d,
                        outputFormat: f,
                        originalBytes: loaded.info.byteCount,
                        outputBytes: d.count,
                        originalWidth: loaded.info.width,
                        originalHeight: loaded.info.height,
                        outputWidth: output.0.report.finalWidth,
                        outputHeight: output.0.report.finalHeight,
                        summary: L("配方「{0}」完成（{1} 步）", recipe.name, output.0.report.steps.count),
                        elapsedSeconds: Double(output.0.report.elapsedMs) / 1000.0
                    )
                    item.compressedPreview = output.1
                }
                item.state = output.0.report.status == "failed" ? .failed(output.0.report.error ?? L("配方执行失败")) : .completed
                vm.showToast(L("流水线执行完成（{0} ms）", output.0.report.elapsedMs), systemImage: "checkmark.circle.fill")
            } catch {
                self?.isRunningRecipe = false
                self?.errorAlertMessage = error.localizedDescription
                target.state = .failed(error.localizedDescription)
            }
        }
    }

    func exportRecipeJSON() {
        let panel = NSSavePanel()
        panel.title = L("导出配方 JSON")
        panel.nameFieldStringValue = "\(activeRecipe.id).json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try activeRecipe.toJSONString().write(to: url, atomically: true, encoding: .utf8)
            showToast(L("已导出配方 {0}", url.lastPathComponent), systemImage: "doc.badge.arrow.up", revealURL: url)
        } catch {
            errorAlertMessage = error.localizedDescription
        }
    }

    func importRecipeJSON() {
        let panel = NSOpenPanel()
        panel.title = L("导入配方 JSON")
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            activeRecipe = try Recipe.fromJSON(try Data(contentsOf: url))
            refreshRecipeDryRun()
            showToast(L("已载入配方：{0}", activeRecipe.name), systemImage: "checkmark.circle.fill")
        } catch {
            errorAlertMessage = L("无法解析配方 JSON：{0}", error.localizedDescription)
        }
    }
}
