import AppKit
import Foundation
import Observation
import CobaltypeCore
import SwiftUI
import UniformTypeIdentifiers

/// Editorial sidebar navigation groups.
enum ToolModuleGroup: String, CaseIterable, Identifiable {
    case core = "CORE · 基础"
    case studio = "STUDIO · 智能创作"
    case auditFlow = "AUDIT · 审核与流水线"

    var id: String { rawValue }

    var modules: [AppToolModule] {
        AppToolModule.allCases.filter { $0.group == self }
    }
}

/// Available workspace modules in Cobaltype v2.0.
enum AppToolModule: String, CaseIterable, Identifiable {
    case compress = "图片压缩"
    case resize = "尺寸调整"
    case convert = "格式转换"
    case transform = "裁剪与旋转"
    case privacyRedact = "隐私脱敏"
    case subjectCutout = "智能抠图"
    case editorialStudio = "杂志精装"
    case platformPack = "多规格资产包"
    case frameInspector = "动态图逐帧"
    case qualityLab = "质量实验室"
    case aiForensics = "AI 来源审核"
    case recipeEngine = "配方流水线"

    var id: String { rawValue }

    var group: ToolModuleGroup {
        switch self {
        case .compress, .resize, .convert, .transform:
            return .core
        case .privacyRedact, .subjectCutout, .editorialStudio, .platformPack:
            return .studio
        case .frameInspector, .qualityLab, .aiForensics, .recipeEngine:
            return .auditFlow
        }
    }

    var systemImage: String {
        switch self {
        case .compress: return "arrow.down.right.and.arrow.up.left"
        case .resize: return "arrow.up.left.and.arrow.down.right"
        case .convert: return "arrow.triangle.2.circlepath"
        case .transform: return "crop.rotate"
        case .privacyRedact: return "eye.slash"
        case .subjectCutout: return "person.crop.rectangle"
        case .editorialStudio: return "macwindow.on.rectangle"
        case .platformPack: return "square.grid.2x2"
        case .frameInspector: return "film.stack"
        case .qualityLab: return "waveform.path.ecg.rectangle"
        case .aiForensics: return "checkmark.shield"
        case .recipeEngine: return "point.3.connected.trianglepath.dotted"
        }
    }

    var subtitle: String {
        switch self {
        case .compress: return L("目标大小 · 约束优化 · 内容感知")
        case .resize: return L("Lanczos 高质量缩放")
        case .convert: return "PNG / JPEG / HEIC / AVIF / TIFF / BMP"
        case .transform: return L("精确旋转 · 翻转 · 智能主体裁剪")
        case .privacyRedact: return L("本地 Vision OCR · 不可逆脱敏 · 二次复核")
        case .subjectCutout: return L("Apple 原生前景实例抠图与背景替换")
        case .editorialStudio: return L("蓝白杂志风截图精装与可复用模板")
        case .platformPack: return L("小红书 / 公众号 / X / OG / macOS AppIcon")
        case .frameInspector: return L("GIF / APNG / WebP 逐帧合帧、提取与总览图")
        case .qualityLab: return L("SSIM / PSNR / 差异热力图 / OCR 保留率")
        case .aiForensics: return L("AIGC 声明 / C2PA 验签 / 水印 / 统计")
        case .recipeEngine: return L("内存级多步自动化流水线与批量执行")
        }
    }

    var defaultSuffix: String {
        switch self {
        case .compress: return "_compressed"
        case .resize: return "_resized"
        case .convert: return "_converted"
        case .transform: return "_edited"
        case .privacyRedact: return "_redacted"
        case .subjectCutout: return "_cutout"
        case .editorialStudio: return "_studio"
        case .platformPack: return "_pack"
        case .frameInspector: return "_frame"
        case .qualityLab: return "_audit"
        case .aiForensics: return "_forensics"
        case .recipeEngine: return "_pipeline"
        }
    }
}

enum CutoutCanvasViewMode: String, CaseIterable, Identifiable {
    case result = "抠图结果"
    case mask = "Alpha 蒙版"
    case original = "原图"
    var id: String { rawValue }
}

enum CutoutBackgroundPreset: String, CaseIterable, Identifiable {
    case transparent = "透明"
    case pureWhite = "纯白"
    case porcelain = "瓷灰"
    case editorialGradient = "蓝白渐变"
    var id: String { rawValue }
}

enum CutoutBrushTool: String, CaseIterable, Identifiable {
    case none = "浏览"
    case add = "补充主体"
    case erase = "擦除背景"
    var id: String { rawValue }
}

enum QualityCanvasViewMode: String, CaseIterable, Identifiable {
    case heatmap = "差异热力图"
    case split = "滑动对比"
    case sideBySide = "并排对比"
    var id: String { rawValue }
}

/// Resize input UI tab.
enum ResizeInputKind: String, CaseIterable, Identifiable {
    case dimensions = "指定宽高"
    case percentage = "百分比"
    case maxEdge = "最长边"

    var id: String { rawValue }
}

/// Preview canvas display mode.
enum CanvasCompareMode: String, CaseIterable, Identifiable {
    case splitSlider = "对比"
    case compressed = "处理后"
    case original = "原图"

    var id: String { rawValue }
}

/// Processing status for an image item in the workspace queue.
enum ItemCompressionState: Equatable {
    case idle
    case compressing(progress: Double, stage: String)
    case completed
    case failed(String)

    var isCompressing: Bool {
        if case .compressing = self { return true }
        return false
    }
}

/// Represents a single imported image and its latest processed output for the active module.
@Observable
@MainActor
final class WorkspaceImageItem: Identifiable {
    let id: UUID
    let sourceURL: URL?
    let fileName: String
    let loaded: LoadedImage
    let thumbnail: NSImage
    let originalPreview: NSImage

    var state: ItemCompressionState = .idle
    var manualRegions: [SensitiveRegion] = []
    var result: CompressionResult?
    var operationResult: ImageOperationResult?
    var compressedPreview: NSImage?
    /// Rotated/flipped uncropped preview used by the interactive Crop canvas.
    var transformBasePreview: NSImage?

    init(
        id: UUID = UUID(),
        sourceURL: URL?,
        fileName: String,
        loaded: LoadedImage,
        thumbnail: NSImage,
        originalPreview: NSImage
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.fileName = fileName
        self.loaded = loaded
        self.thumbnail = thumbnail
        self.originalPreview = originalPreview
        self.transformBasePreview = originalPreview
    }

    var baseFileName: String {
        (fileName as NSString).deletingPathExtension
    }

    var activeOutputData: Data? {
        result?.outputData ?? operationResult?.outputData
    }

    var activeOutputFormat: ImageFormat? {
        result?.outputFormat ?? operationResult?.outputFormat
    }

    var activeOutputBytes: Int? {
        result?.compressedBytes ?? operationResult?.outputBytes
    }

    var activeOutputWidth: Int? {
        result?.outputWidth ?? operationResult?.outputWidth
    }

    var activeOutputHeight: Int? {
        result?.outputHeight ?? operationResult?.outputHeight
    }

    var activeSavingsRatio: Double {
        if let r = result { return r.savingsRatio }
        if let op = operationResult { return op.sizeDeltaRatio }
        return 0
    }

    /// Audit tools may inspect the last result, but an export must match its processing module.
    func exportData(for module: AppToolModule) -> Data? {
        guard case .completed = state else { return nil }
        if module == .compress { return result?.outputData }
        guard let output = operationResult else { return nil }
        switch (module, output.operation) {
        case (.resize, "resize"), (.convert, "convert"), (.transform, "transform"),
             (.transform, "smart_crop"), (.privacyRedact, "redact"), (.subjectCutout, "cutout"),
             (.editorialStudio, "editorial_studio"), (.recipeEngine, "recipe"):
            return output.outputData
        default: return nil
        }
    }

    func suggestedOutputFileName(for module: AppToolModule) -> String {
        let ext = activeOutputFormat?.fileExtension ?? loaded.info.format.fileExtension
        if module == .convert {
            let srcExt = (fileName as NSString).pathExtension.lowercased()
            let same = srcExt == ext.lowercased() || (srcExt == "jpeg" && ext == "jpg") || (srcExt == "jpg" && ext == "jpeg")
            return same ? "\(baseFileName)_converted.\(ext)" : "\(baseFileName).\(ext)"
        }
        return "\(baseFileName)\(module.defaultSuffix).\(ext)"
    }
}

/// Toast notification shown briefly after save / copy / batch export.
struct ToastBanner: Equatable, Identifiable {
    let id = UUID()
    let message: String
    let systemImage: String
    let revealURL: URL?
}

/// Target size quick preset item.
struct SizePreset: Identifiable, Hashable {
    let id: String
    let label: String
    let value: Double
    let unit: SizeUnit

    var bytes: Int { Int((value * unit.bytesMultiplier).rounded()) }

    static let defaults: [SizePreset] = [
        SizePreset(id: "100kb", label: "100 KB", value: 100, unit: .kb),
        SizePreset(id: "200kb", label: "200 KB", value: 200, unit: .kb),
        SizePreset(id: "500kb", label: "500 KB", value: 500, unit: .kb),
        SizePreset(id: "1mb", label: "1 MB", value: 1, unit: .mb),
        SizePreset(id: "2mb", label: "2 MB", value: 2, unit: .mb),
        SizePreset(id: "5mb", label: "5 MB", value: 5, unit: .mb)
    ]
}

/// Common social/device dimension presets for Resize tool.
struct DimensionPreset: Identifiable, Hashable {
    let id: String
    let title: String
    let width: Int
    let height: Int
    let fit: ResizeFitMode

    static var defaults: [DimensionPreset] { [
        DimensionPreset(id: "1080p", title: "1080p (1920×1080)", width: 1920, height: 1080, fit: .fit),
        DimensionPreset(id: "4k", title: "4K (3840×2160)", width: 3840, height: 2160, fit: .fit),
        DimensionPreset(id: "square", title: L("正方形 (1080×1080)"), width: 1080, height: 1080, fit: .fill),
        DimensionPreset(id: "xhs", title: L("小红书 (1242×1660)"), width: 1242, height: 1660, fit: .fill),
        DimensionPreset(id: "wx", title: L("公众号封面 (900×383)"), width: 900, height: 383, fit: .fill),
        DimensionPreset(id: "icon", title: L("图标 (1024×1024)"), width: 1024, height: 1024, fit: .fill)
    ] }
}

@Observable
@MainActor
final class WorkspaceViewModel {
    // MARK: - Navigation & Selection
    var activeModule: AppToolModule = .compress {
        didSet {
            if activeModule != oldValue {
                onActiveModuleChanged(from: oldValue, to: activeModule)
            }
        }
    }
    var items: [WorkspaceImageItem] = []
    var selectedItemID: UUID? {
        didSet {
            if selectedItemID != oldValue {
                onSelectedItemChanged()
            }
        }
    }

    // MARK: - Canvas Controls
    var compareMode: CanvasCompareMode = .splitSlider
    var splitPosition: Double = 0.5
    var zoomScale: Double = 1.0
    var isFitToWindow: Bool = true
    var showOriginalHold: Bool = false
    var previewTransformOutput: Bool = false

    // MARK: - Module 1: Compression Settings
    var mode: CompressionMode = .targetSize {
        didSet { if activeModule == .compress { scheduleRecompressAll() } }
    }
    var targetSizeValue: Double = 500 {
        didSet {
            let clamped = max(1, min(100_000, targetSizeValue))
            if clamped != targetSizeValue {
                targetSizeValue = clamped
                return
            }
            if activeModule == .compress { scheduleRecompressAll() }
        }
    }
    var targetSizeUnit: SizeUnit = .kb {
        didSet { if activeModule == .compress { scheduleRecompressAll() } }
    }
    var formatPolicy: OutputFormatPolicy = .keepOriginal {
        didSet { if activeModule == .compress { scheduleRecompressAll() } }
    }
    var stripMetadata: Bool = true {
        didSet { scheduleRecompressAll() }
    }
    var allowResizing: Bool = true {
        didSet { if activeModule == .compress { scheduleRecompressAll() } }
    }
    var enableMaxLongEdge: Bool = false {
        didSet { if activeModule == .compress { scheduleRecompressAll() } }
    }
    var maxLongEdgePixels: Int = 2560 {
        didSet {
            if activeModule == .compress && enableMaxLongEdge { scheduleRecompressAll() }
        }
    }

    // MARK: - Module 2: Resize Settings
    var resizeKind: ResizeInputKind = .dimensions {
        didSet { if activeModule == .resize { scheduleRecompressAll() } }
    }
    var resizeWidth: Int = 1920 {
        didSet { if activeModule == .resize && resizeKind == .dimensions { scheduleRecompressAll() } }
    }
    var resizeHeight: Int = 1080 {
        didSet { if activeModule == .resize && resizeKind == .dimensions { scheduleRecompressAll() } }
    }
    var resizeLockAspect: Bool = true
    var resizeFitMode: ResizeFitMode = .fit {
        didSet { if activeModule == .resize && resizeKind == .dimensions { scheduleRecompressAll() } }
    }
    var resizePercent: Double = 50 {
        didSet { if activeModule == .resize && resizeKind == .percentage { scheduleRecompressAll() } }
    }
    var resizeMaxEdge: Int = 1920 {
        didSet { if activeModule == .resize && resizeKind == .maxEdge { scheduleRecompressAll() } }
    }
    var resizePreventUpscaling: Bool = true {
        didSet { if activeModule == .resize { scheduleRecompressAll() } }
    }
    var resizeOutputFormat: ImageFormat? = nil {
        didSet { if activeModule == .resize { scheduleRecompressAll() } }
    }
    var resizeQuality: Double = 0.92 {
        didSet { if activeModule == .resize { scheduleRecompressAll() } }
    }

    // MARK: - Module 3: Format Conversion Settings
    var convertTargetFormat: ImageFormat = .heic {
        didSet { if activeModule == .convert { scheduleRecompressAll() } }
    }
    var convertQuality: Double = 0.90 {
        didSet { if activeModule == .convert { scheduleRecompressAll() } }
    }
    var convertBackgroundColor: RGB8Color = .white {
        didSet { if activeModule == .convert { scheduleRecompressAll() } }
    }

    // MARK: - Module 4: Crop & Rotate Settings
    var transformRotation: RotationAngle = .deg0 {
        didSet {
            if activeModule == .transform {
                refreshTransformPreviewForSelected()
                if transformAspectPreset != .free {
                    applyAspectPresetToCropBox(transformAspectPreset)
                }
                scheduleRecompressAll()
            }
        }
    }
    var transformFlipH: Bool = false {
        didSet {
            if activeModule == .transform {
                refreshTransformPreviewForSelected()
                scheduleRecompressAll()
            }
        }
    }
    var transformFlipV: Bool = false {
        didSet {
            if activeModule == .transform {
                refreshTransformPreviewForSelected()
                scheduleRecompressAll()
            }
        }
    }
    var transformAspectPreset: AspectRatioPreset = .free
    var normalizedCrop: NormalizedCropRect = .full {
        didSet {
            if activeModule == .transform { scheduleRecompressAll() }
        }
    }
    var transformOutputFormat: ImageFormat? = nil {
        didSet { if activeModule == .transform { scheduleRecompressAll() } }
    }
    var transformQuality: Double = 0.92 {
        didSet { if activeModule == .transform { scheduleRecompressAll() } }
    }

    // MARK: - Module 1 Enhancement: Smart Optimizer & Content-Aware Compression
    var useSmartOptimizer: Bool = false {
        didSet { if activeModule == .compress { scheduleRecompressAll() } }
    }
    var useContentAwareCompression: Bool = false {
        didSet { if activeModule == .compress { scheduleRecompressAll() } }
    }
    var optimizerMinSSIM: Double = 0.95 {
        didSet { if activeModule == .compress && useSmartOptimizer { scheduleRecompressAll() } }
    }
    var optimizerPriority: OptimizationPriority = .balanced {
        didSet { if activeModule == .compress && useSmartOptimizer { scheduleRecompressAll() } }
    }
    var metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance {
        didSet { scheduleRecompressAll() }
    }
    var lastOptimizationResult: OptimizationResult?
    var lastImportanceSummary: ImportanceMapSummary?

    // MARK: - Module 4 Enhancement: Smart Crop
    var smartCropPriority: SmartCropPriority = .balanced
    var smartCropFallback: ExtremeAspectFallbackStrategy = .autoSafe
    var detectedCropRegions: [SubjectFocusRegion] = []
    var lastSmartCropNote: String?

    // MARK: - Module 5: Privacy Redact
    var redactRegions: [SensitiveRegion] = []
    var redactStyle: RedactionStyle = .solidColor
    var redactFillColor: RGB8Color = RGB8Color(r: 17, g: 34, b: 62)
    var redactForceSolidCredentials: Bool = true
    var redactCustomKeywordsText: String = ""
    var redactShowRedactedPreview: Bool = false
    var redactIsScanning: Bool = false
    var privacyScanTask: Task<Void, Never>?
    var cutoutDetectionTask: Task<Void, Never>?
    var lastRedactVerification: RedactionVerificationReport?
    var lastRedactWarnings: [String] = []

    // MARK: - Module 6: Subject Cutout
    var cutoutInstances: [DetectedSubjectInstance] = []
    var cutoutSelectedInstanceIDs: Set<Int> = []
    var cutoutBackgroundPreset: CutoutBackgroundPreset = .transparent {
        didSet { if activeModule == .subjectCutout { runCutoutForSelected() } }
    }
    var cutoutEdgeShift: Double = 0.0
    var cutoutEdgeFeather: Double = 0.5
    var cutoutTrimTransparent: Bool = false {
        didSet { if activeModule == .subjectCutout { runCutoutForSelected() } }
    }
    var cutoutViewMode: CutoutCanvasViewMode = .result
    var cutoutBrushTool: CutoutBrushTool = .none
    var cutoutBrushRadius: Double = 0.04
    var cutoutBrushStrokes: [CutoutBrushStroke] = []
    var cutoutMaskPreview: NSImage?
    var cutoutIsProcessing: Bool = false
    var cutoutErrorMessage: String?

    // MARK: - Module 7: Editorial Studio
    var studioTemplate: StudioTemplate = StudioTemplate.builtInPresets[0] {
        didSet { if activeModule == .editorialStudio { scheduleRecompressAll() } }
    }

    // MARK: - Module 8: Platform Pack
    var platformCatalog: PlatformPresetCatalog = (try? PlatformPresetCatalog.loadEffective()) ?? PlatformPresetCatalog.builtIn
    var selectedPlatformPresetIDs: Set<String> = ["xiaohongshu_3x4", "wechat_cover", "x_post_16x9", "og_image"]
    var lastPlatformPackReport: PlatformPackReport?
    var lastAppIconReport: AppIconPackReport?
    var isExportingPack: Bool = false

    // MARK: - Module 9: Frame Inspector
    var animSession: AnimatedImageSession?
    var animReport: AnimationInspectReport?
    var animCurrentFrame: Int = 0
    var animFramePreview: NSImage?
    var animIsPlaying: Bool = false
    var animLoop: Bool = true
    var animPlaybackSpeed: Double = 1.0
    var animDeletedFrames: Set<Int> = []
    var animPlaybackTask: Task<Void, Never>?

    // MARK: - Module 10: Quality Lab
    var qualityReport: QualityComparisonReport?
    var qualityHeatmapImage: NSImage?
    var qualityHeatmapGain: Double = 6.0
    var qualityEvaluateOCR: Bool = false
    var qualityViewMode: QualityCanvasViewMode = .heatmap
    var qualityIsAnalyzing: Bool = false

    // MARK: - Module 11: AI Forensics
    var forensicsTask: Task<Void, Never>?
    var forensicsReport: ForensicsAuditReport?
    var forensicsAllowOnline: Bool = false
    var forensicsRunWatermarkOCR: Bool = true
    var forensicsRunStats: Bool = true
    var forensicsIsAuditing: Bool = false

    // MARK: - Module 12: Recipe Engine
    var activeRecipe: Recipe = Recipe.builtInTemplates[0]
    var recipeDryRunPlan: RecipeDryRunPlan?
    var recipeExecutionReport: RecipeExecutionReport?
    var isRunningRecipe: Bool = false

    // MARK: - UI Feedback
    var isImporting: Bool = false
    var toast: ToastBanner?
    var errorAlertMessage: String?

    internal let engine = CompressionEngine()
    internal let opsEngine = ImageOperationsEngine()
    internal let optimizerEngine = SmartOptimizer()
    internal let cacEngine = ContentAwareCompressor()
    internal let redactEngine = PrivacyRedactEngine()
    internal let cutoutEngine = SubjectCutoutEngine()
    internal let studioEngine = EditorialStudioEngine()
    internal let smartCropEngine = SmartCropEngine()
    internal let packEngine = PlatformPackEngine()
    internal let forensicsEngine = AIForensicsEngine()
    internal let frameEngine = FrameInspectorEngine()
    internal let recipeEngine = RecipeEngine()
    internal var processingTasks: [UUID: Task<Void, Never>] = [:]
    private var debounceTask: Task<Void, Never>?
    private var toastDismissTask: Task<Void, Never>?

    // MARK: - Computed Properties

    var selectedItem: WorkspaceImageItem? {
        guard let id = selectedItemID else { return items.first }
        return items.first(where: { $0.id == id }) ?? items.first
    }

    var currentTargetBytes: Int {
        max(1024, Int((targetSizeValue * targetSizeUnit.bytesMultiplier).rounded()))
    }

    var currentCompressionOptions: CompressionOptions {
        CompressionOptions(
            mode: mode,
            targetBytes: currentTargetBytes,
            formatPolicy: formatPolicy,
            stripMetadata: metadataPolicy != .keepAll,
            metadataPolicy: metadataPolicy,
            allowResizing: allowResizing,
            maxLongEdge: mode == .targetSize && enableMaxLongEdge ? max(64, maxLongEdgePixels) : nil
        )
    }

    var currentResizeOptions: ResizeOptions {
        let rMode: ResizeMode
        switch resizeKind {
        case .dimensions:
            if resizeLockAspect {
                rMode = .dimensions(width: max(1, resizeWidth), height: max(1, resizeHeight), fit: resizeFitMode)
            } else {
                rMode = .dimensions(width: max(1, resizeWidth), height: max(1, resizeHeight), fit: .stretch)
            }
        case .percentage:
            rMode = .percentage(max(0.05, min(4.0, resizePercent / 100.0)))
        case .maxEdge:
            rMode = .maxLongEdge(max(32, resizeMaxEdge))
        }
        return ResizeOptions(
            mode: rMode,
            preventUpscaling: resizePreventUpscaling,
            outputFormat: resizeOutputFormat,
            quality: resizeQuality,
            stripMetadata: stripMetadata
        )
    }

    var currentConvertOptions: ConvertOptions {
        ConvertOptions(
            targetFormat: convertTargetFormat,
            quality: convertQuality,
            backgroundColor: convertBackgroundColor,
            stripMetadata: stripMetadata
        )
    }

    func currentTransformOptions(for loaded: LoadedImage) -> TransformOptions {
        let dims = ImageOperationsEngine.postRotateDimensions(
            width: loaded.info.width,
            height: loaded.info.height,
            rotation: transformRotation
        )
        let cropRect: PixelCropRect? = normalizedCrop.isFullImage
            ? nil
            : normalizedCrop.toPixelRect(imageWidth: dims.width, imageHeight: dims.height)

        return TransformOptions(
            rotation: transformRotation,
            flipHorizontal: transformFlipH,
            flipVertical: transformFlipV,
            cropRect: cropRect,
            centeredAspectRatio: nil,
            outputFormat: transformOutputFormat,
            quality: transformQuality,
            stripMetadata: stripMetadata
        )
    }

    var totalOriginalBytes: Int {
        items.reduce(0) { $0 + $1.loaded.info.byteCount }
    }

    var totalCompressedBytes: Int {
        items.reduce(0) { $0 + ($1.activeOutputBytes ?? $1.loaded.info.byteCount) }
    }

    var anyCompressing: Bool {
        items.contains(where: { $0.state.isCompressing })
    }

    var completedCount: Int {
        items.filter { $0.exportData(for: activeModule) != nil }.count
    }

    // MARK: - Module-Specific Helpers

    func applyPreset(_ preset: SizePreset) {
        mode = .targetSize
        targetSizeUnit = preset.unit
        targetSizeValue = preset.value
    }

    func stepTargetSize(delta: Double) {
        mode = .targetSize
        let step: Double
        if targetSizeUnit == .mb {
            step = targetSizeValue < 2.0 ? 0.25 : 0.5
        } else {
            step = targetSizeValue < 200 ? 25 : (targetSizeValue < 1000 ? 50 : 100)
        }
        let next = max(targetSizeUnit == .mb ? 0.1 : 10, targetSizeValue + delta * step)
        targetSizeValue = (next * 100).rounded() / 100
    }

    func applyDimensionPreset(_ preset: DimensionPreset) {
        resizeKind = .dimensions
        resizeLockAspect = true
        resizeFitMode = preset.fit
        resizeWidth = preset.width
        resizeHeight = preset.height
    }

    func updateResizeWidth(_ newW: Int) {
        let w = max(1, min(20000, newW))
        resizeWidth = w
        if resizeLockAspect, let item = selectedItem, item.loaded.info.width > 0 {
            let aspect = Double(item.loaded.info.height) / Double(item.loaded.info.width)
            resizeHeight = max(1, Int((Double(w) * aspect).rounded()))
        }
    }

    func updateResizeHeight(_ newH: Int) {
        let h = max(1, min(20000, newH))
        resizeHeight = h
        if resizeLockAspect, let item = selectedItem, item.loaded.info.height > 0 {
            let aspect = Double(item.loaded.info.width) / Double(item.loaded.info.height)
            resizeWidth = max(1, Int((Double(h) * aspect).rounded()))
        }
    }

    internal func syncResizeDimensionsToSelectedIfNeeded() {
        guard let item = selectedItem else { return }
        if resizeWidth == 1920 && resizeHeight == 1080 {
            resizeWidth = item.loaded.info.width
            resizeHeight = item.loaded.info.height
        }
    }

    func rotateLeft() {
        transformRotation = transformRotation.rotatedCounterClockwise()
    }

    func rotateRight() {
        transformRotation = transformRotation.rotatedClockwise()
    }

    func resetTransform() {
        transformRotation = .deg0
        transformFlipH = false
        transformFlipV = false
        transformAspectPreset = .free
        normalizedCrop = .full
        previewTransformOutput = false
        refreshTransformPreviewForSelected()
        recompressAllNow()
    }

    func selectAspectPreset(_ preset: AspectRatioPreset) {
        transformAspectPreset = preset
        if preset == .free {
            return
        }
        applyAspectPresetToCropBox(preset)
    }

    func applyAspectPresetToCropBox(_ preset: AspectRatioPreset) {
        guard let targetRatio = preset.ratio, let item = selectedItem else { return }
        let dims = ImageOperationsEngine.postRotateDimensions(
            width: item.loaded.info.width,
            height: item.loaded.info.height,
            rotation: transformRotation
        )
        let rect = ImageOperationsEngine.centeredCropRect(
            imageWidth: dims.width,
            imageHeight: dims.height,
            aspectRatio: targetRatio
        )
        normalizedCrop = NormalizedCropRect(
            x: Double(rect.x) / Double(max(1, dims.width)),
            y: Double(rect.y) / Double(max(1, dims.height)),
            width: Double(rect.width) / Double(max(1, dims.width)),
            height: Double(rect.height) / Double(max(1, dims.height))
        )
    }

    func refreshTransformPreviewForSelected() {
        guard let item = selectedItem else { return }
        let loaded = item.loaded
        let rot = transformRotation
        let fh = transformFlipH
        let fv = transformFlipV
        let ops = opsEngine
        let itemID = item.id

        Task {
            let img: NSImage? = await CobaltypeBlockingExecutor.runNonThrowing {
                guard let cg = ops.makeRotatedFlippedCGImage(
                    loaded: loaded,
                    rotation: rot,
                    flipHorizontal: fh,
                    flipVertical: fv
                ) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }
            if let target = items.first(where: { $0.id == itemID }), let img {
                target.transformBasePreview = img
            }
        }
    }

    // MARK: - Zoom Actions

    func zoomIn() {
        isFitToWindow = false
        zoomScale = min(8.0, zoomScale * 1.25)
    }

    func zoomOut() {
        isFitToWindow = false
        zoomScale = max(0.1, zoomScale / 1.25)
    }

    func zoomFit() {
        isFitToWindow = true
        zoomScale = 1.0
    }

    func zoomActualPixels() {
        isFitToWindow = false
        zoomScale = 1.0
    }

    // MARK: - Import

    func openFilePicker() {
        let panel = NSOpenPanel()
        panel.title = L("选择要处理的图片")
        panel.message = L("支持 PNG、JPEG、HEIC、AVIF、WebP、TIFF、BMP、GIF 等格式，可多选批量处理")
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.image]

        guard panel.runModal() == .OK else { return }
        importURLs(panel.urls)
    }

    func pasteFromClipboard() {
        let pb = NSPasteboard.general
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            importURLs(urls)
            return
        }

        let types: [(NSPasteboard.PasteboardType, String)] = [
            (.png, L("剪贴板图片.png")),
            (NSPasteboard.PasteboardType("public.jpeg"), L("剪贴板图片.jpg")),
            (.tiff, L("剪贴板图片.png"))
        ]
        for (pbType, defaultName) in types {
            if let data = pb.data(forType: pbType), !data.isEmpty {
                importRawData(data, fileName: defaultName)
                return
            }
        }

        showToast(L("剪贴板中没有可用的图片"), systemImage: "exclamationmark.triangle")
    }

    func importURLs(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let expanded = expandImageURLs(from: urls)
        guard !expanded.isEmpty else {
            showToast(L("未找到支持的图片文件"), systemImage: "exclamationmark.triangle")
            return
        }

        isImporting = true
        Task {
            var newItems: [WorkspaceImageItem] = []
            var failedNames: [String] = []

            for url in expanded {
                let name = url.lastPathComponent
                let loadedTuple: (LoadedImage, NSImage, NSImage)? = await CobaltypeBlockingExecutor.runNonThrowing {
                    guard let data = try? Data(contentsOf: url),
                          let loaded = try? ImageLoader.load(data: data) else {
                        return nil
                    }
                    let thumb = FormatHelpers.makeThumbnail(from: loaded.cgImage, maxPixelSize: 120)
                    let preview = FormatHelpers.makePreviewNSImage(from: loaded)
                    return (loaded, thumb, preview)
                }

                if let (loaded, thumb, preview) = loadedTuple {
                    newItems.append(WorkspaceImageItem(
                        sourceURL: url,
                        fileName: name,
                        loaded: loaded,
                        thumbnail: thumb,
                        originalPreview: preview
                    ))
                } else {
                    failedNames.append(name)
                }
            }

            isImporting = false
            guard !newItems.isEmpty else {
                errorAlertMessage = L("无法打开所选图片，请确认文件未损坏且为支持的图片格式。")
                return
            }

            let wasEmpty = items.isEmpty
            items.append(contentsOf: newItems)
            selectedItemID = newItems.first?.id
            if wasEmpty {
                zoomFit()
                if let first = newItems.first {
                    resizeWidth = first.loaded.info.width
                    resizeHeight = first.loaded.info.height
                }
            }
            if activeModule == .transform {
                refreshTransformPreviewForSelected()
            }

            for item in newItems {
                processItem(item)
            }

            if !failedNames.isEmpty {
                showToast(L("已导入 {0} 张图片，{1} 个文件无法解析", newItems.count, failedNames.count), systemImage: "photo.badge.checkmark")
            }
        }
    }

    func importRawData(_ data: Data, fileName: String) {
        isImporting = true
        Task {
            let loadedTuple: (LoadedImage, NSImage, NSImage)? = await CobaltypeBlockingExecutor.runNonThrowing {
                guard let loaded = try? ImageLoader.load(data: data) else { return nil }
                let thumb = FormatHelpers.makeThumbnail(from: loaded.cgImage, maxPixelSize: 120)
                let preview = FormatHelpers.makePreviewNSImage(from: loaded)
                return (loaded, thumb, preview)
            }

            isImporting = false
            guard let (loaded, thumb, preview) = loadedTuple else {
                errorAlertMessage = L("无法解析剪贴板中的图片数据。")
                return
            }

            let item = WorkspaceImageItem(
                sourceURL: nil,
                fileName: fileName,
                loaded: loaded,
                thumbnail: thumb,
                originalPreview: preview
            )
            items.append(item)
            selectedItemID = item.id
            zoomFit()
            if activeModule == .transform {
                refreshTransformPreviewForSelected()
            }
            processItem(item)
        }
    }

    private func expandImageURLs(from urls: [URL]) -> [URL] {
        let fm = FileManager.default
        let supportedExts = ImageProcessingService.supportedInputExtensions
        var result: [URL] = []
        for url in urls {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                if let enumerator = fm.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) {
                    for case let fileURL as URL in enumerator {
                        if supportedExts.contains(fileURL.pathExtension.lowercased()) {
                            result.append(fileURL)
                        }
                    }
                }
            } else {
                result.append(url)
            }
        }
        return result
    }

    // MARK: - Queue Management

    func removeItem(_ item: WorkspaceImageItem) {
        processingTasks[item.id]?.cancel()
        processingTasks[item.id] = nil
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items.remove(at: idx)
        if selectedItemID == item.id {
            selectedItemID = items.isEmpty ? nil : items[min(idx, items.count - 1)].id
        }
    }

    func removeSelectedItem() {
        guard let item = selectedItem else { return }
        removeItem(item)
    }

    func clearAllItems() {
        for task in processingTasks.values { task.cancel() }
        processingTasks.removeAll()
        items.removeAll()
        selectedItemID = nil
    }

    // MARK: - Processing Orchestration (All 4 Modules)

    func scheduleRecompressAll() {
        guard !items.isEmpty else { return }
        debounceTask?.cancel()
        debounceTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            recompressAllNow()
        }
    }

    func recompressAllNow() {
        debounceTask?.cancel()
        if let selected = selectedItem {
            processItem(selected)
        }
        for item in items where item.id != selectedItem?.id {
            processItem(item)
        }
    }

    func compressItem(_ item: WorkspaceImageItem) {
        processItem(item)
    }

    func processItem(_ item: WorkspaceImageItem) {
        processingTasks[item.id]?.cancel()
        let module = activeModule
        let loaded = item.loaded
        let itemID = item.id

        switch module {
        case .compress:
            if mode == .targetSize && (useSmartOptimizer || useContentAwareCompression) {
                processItemWithSmartOptimizer(item)
                return
            }
            let options = currentCompressionOptions
            let engine = self.engine
            item.state = .compressing(progress: 0.05, stage: L("准备压缩…"))

            let reportProgress: @Sendable (Double, String) -> Void = { [weak self] progress, stage in
                let vm = self
                Task { @MainActor in
                    guard let target = vm?.items.first(where: { $0.id == itemID }),
                          case .compressing = target.state else { return }
                    target.state = .compressing(progress: progress, stage: stage)
                }
            }

            let task = Task { [weak self] in
                do {
                    let output: (CompressionResult, NSImage?) = try await CobaltypeBlockingExecutor.run {
                        let result = try engine.compress(loaded: loaded, options: options, onProgress: reportProgress)
                        try Task.checkCancellation()
                        let preview = FormatHelpers.makePreviewNSImage(from: result.outputData)
                        return (result, preview)
                    }

                    guard !Task.isCancelled,
                          let target = self?.items.first(where: { $0.id == itemID }) else { return }
                    target.result = output.0
                    target.operationResult = nil
                    target.compressedPreview = output.1
                    target.state = .completed
                } catch is CancellationError {
                    return
                } catch CompressionError.cancelled {
                    return
                } catch {
                    guard !Task.isCancelled, let target = self?.items.first(where: { $0.id == itemID }) else { return }
                    target.state = .failed(error.localizedDescription)
                }
            }
            processingTasks[itemID] = task

        case .resize:
            let options = currentResizeOptions
            let ops = self.opsEngine
            item.state = .compressing(progress: 0.25, stage: L("正在执行 Lanczos 缩放…"))

            let task = Task { [weak self] in
                do {
                    let output: (ImageOperationResult, NSImage?) = try await CobaltypeBlockingExecutor.run {
                        let res = try ops.resize(loaded: loaded, options: options)
                        try Task.checkCancellation()
                        let preview = FormatHelpers.makePreviewNSImage(from: res.outputData)
                        return (res, preview)
                    }
                    guard !Task.isCancelled,
                          let target = self?.items.first(where: { $0.id == itemID }) else { return }
                    target.result = nil
                    target.operationResult = output.0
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

        case .convert:
            let options = currentConvertOptions
            let ops = self.opsEngine
            item.state = .compressing(progress: 0.25, stage: L("正在转换为 {0}…", options.targetFormat.displayName))

            let task = Task { [weak self] in
                do {
                    let output: (ImageOperationResult, NSImage?) = try await CobaltypeBlockingExecutor.run {
                        let res = try ops.convert(loaded: loaded, options: options)
                        try Task.checkCancellation()
                        let preview = FormatHelpers.makePreviewNSImage(from: res.outputData)
                        return (res, preview)
                    }
                    guard !Task.isCancelled,
                          let target = self?.items.first(where: { $0.id == itemID }) else { return }
                    target.result = nil
                    target.operationResult = output.0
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

        case .transform:
            let options = currentTransformOptions(for: loaded)
            let ops = self.opsEngine
            item.state = .compressing(progress: 0.25, stage: L("正在应用旋转与裁剪…"))

            let task = Task { [weak self] in
                do {
                    let output: (ImageOperationResult, NSImage?) = try await CobaltypeBlockingExecutor.run {
                        let res = try ops.transform(loaded: loaded, options: options)
                        try Task.checkCancellation()
                        let preview = FormatHelpers.makePreviewNSImage(from: res.outputData)
                        return (res, preview)
                    }
                    guard !Task.isCancelled,
                          let target = self?.items.first(where: { $0.id == itemID }) else { return }
                    target.result = nil
                    target.operationResult = output.0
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

        case .privacyRedact, .subjectCutout, .editorialStudio, .platformPack,
             .frameInspector, .qualityLab, .aiForensics, .recipeEngine:
            processWorkstationModuleItem(item, module: module)
        }
    }

    // MARK: - Export & Copy

    func exportSelectedImage() {
        guard let item = selectedItem else { return }
        exportImage(item)
    }

    private func exportImage(_ item: WorkspaceImageItem) {
        guard let data = item.exportData(for: activeModule),
              let format = item.activeOutputFormat else { return }

        let panel = NSSavePanel()
        panel.title = L("导出处理后的图片")
        panel.nameFieldStringValue = item.suggestedOutputFileName(for: activeModule)
        panel.allowedContentTypes = [format.utType]
        panel.canCreateDirectories = true
        if let dir = item.sourceURL?.deletingLastPathComponent() {
            panel.directoryURL = dir
        }

        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try data.write(to: destURL, options: .atomic)
            showToast(
                L("已导出 {0}（{1}）", destURL.lastPathComponent, FormatHelpers.formatBytes(data.count)),
                systemImage: "checkmark.circle.fill",
                revealURL: destURL
            )
        } catch {
            errorAlertMessage = L("保存文件失败：{0}", error.localizedDescription)
        }
    }

    func exportAllImages() {
        let readyItems = items.compactMap { item -> (WorkspaceImageItem, Data)? in
            guard let data = item.exportData(for: activeModule) else { return nil }
            return (item, data)
        }
        guard !readyItems.isEmpty else { return }

        if readyItems.count == 1 {
            exportImage(readyItems[0].0)
            return
        }

        let panel = NSOpenPanel()
        panel.title = L("选择批量导出文件夹")
        panel.prompt = L("导出到此处")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let folderURL = panel.url else { return }

        var exportedCount = 0
        var lastError: Error?

        for (item, data) in readyItems {
            let destURL = uniqueDestinationURL(in: folderURL, suggestedName: item.suggestedOutputFileName(for: activeModule))
            do {
                try data.write(to: destURL, options: .atomic)
                exportedCount += 1
            } catch {
                lastError = error
            }
        }

        if let err = lastError, exportedCount == 0 {
            errorAlertMessage = L("批量导出失败：{0}", err.localizedDescription)
        } else {
            showToast(
                L("已批量导出 {0} 张图片", exportedCount),
                systemImage: "folder.badge.checkmark",
                revealURL: folderURL
            )
        }
    }

    func copyCompressedToClipboard() {
        guard let item = selectedItem,
              let data = item.exportData(for: activeModule),
              let format = item.activeOutputFormat else { return }
        let pb = NSPasteboard.general
        pb.clearContents()

        let pbType = NSPasteboard.PasteboardType(format.uti)
        pb.setData(data, forType: pbType)
        if let preview = item.compressedPreview, let tiff = preview.tiffRepresentation {
            pb.setData(tiff, forType: .tiff)
        }
        showToast(L("已复制处理后图片到剪贴板"), systemImage: "doc.on.clipboard.fill")
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func uniqueDestinationURL(in folder: URL, suggestedName: String) -> URL {
        let fm = FileManager.default
        var candidate = folder.appendingPathComponent(suggestedName)
        if !fm.fileExists(atPath: candidate.path) {
            return candidate
        }
        let stem = (suggestedName as NSString).deletingPathExtension
        let ext = (suggestedName as NSString).pathExtension
        var counter = 2
        while fm.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(stem)_\(counter)" : "\(stem)_\(counter).\(ext)"
            candidate = folder.appendingPathComponent(nextName)
            counter += 1
        }
        return candidate
    }

    func showToast(_ message: String, systemImage: String, revealURL: URL? = nil) {
        toastDismissTask?.cancel()
        toast = ToastBanner(message: message, systemImage: systemImage, revealURL: revealURL)
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(4.0))
            guard !Task.isCancelled else { return }
            toast = nil
        }
    }
}
