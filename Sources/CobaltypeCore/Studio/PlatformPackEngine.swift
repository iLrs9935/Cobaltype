import CoreGraphics
import Foundation

public enum PlatformPackError: Error, LocalizedError, Sendable {
    case unknownPresetIds([String])
    case invalidPresetConfig(String)
    case icnsGenerationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unknownPresetIds(let ids):
            return L("未知平台预设 ID：{0}。", ids.joined(separator: ", "))
        case .invalidPresetConfig(let msg):
            return L("平台预设配置文件无效：{0}", msg)
        case .icnsGenerationFailed(let msg):
            return L("生成 macOS AppIcon.icns 失败：{0}", msg)
        }
    }
}

/// Independent platform asset specification (managed via versioned JSON config rather than rigid hardcoded rules).
public struct PlatformPresetSpec: Equatable, Hashable, Sendable, Codable, Identifiable {
    public var id: String
    public var name: String
    public var platform: String
    public var width: Int
    public var height: Int
    public var format: ImageFormat
    /// Optional recommended max file size in bytes (may vary as platforms evolve; overrideable in user config).
    public var maxBytes: Int?
    public var requireAlpha: Bool
    public var cropPriority: SmartCropPriority
    public var cropFallback: ExtremeAspectFallbackStrategy
    public var notes: String

    public var aspectRatio: Double {
        Double(width) / Double(max(1, height))
    }

    public init(
        id: String,
        name: String,
        platform: String,
        width: Int,
        height: Int,
        format: ImageFormat,
        maxBytes: Int? = nil,
        requireAlpha: Bool = false,
        cropPriority: SmartCropPriority = .balanced,
        cropFallback: ExtremeAspectFallbackStrategy = .autoSafe,
        notes: String = ""
    ) {
        self.id = id
        self.name = name
        self.platform = platform
        self.width = width
        self.height = height
        self.format = format
        self.maxBytes = maxBytes
        self.requireAlpha = requireAlpha
        self.cropPriority = cropPriority
        self.cropFallback = cropFallback
        self.notes = notes
    }

    enum CodingKeys: String, CodingKey {
        case id, name, platform, width, height, format
        case maxBytes = "max_bytes"
        case requireAlpha = "require_alpha"
        case cropPriority = "crop_priority"
        case cropFallback = "crop_fallback"
        case notes
    }
}

/// Versioned, externally overridable catalog of platform asset presets.
public struct PlatformPresetCatalog: Equatable, Sendable, Codable {
    public var schemaVersion: String
    public var lastReviewedNote: String
    public var presets: [PlatformPresetSpec]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case lastReviewedNote = "last_reviewed_note"
        case presets
    }

    public static let defaultUserConfigURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/cobaltype/platform_presets.json")

    /// Default curated catalog (configurable & overridable by user JSON file).
    public static var builtIn: PlatformPresetCatalog { PlatformPresetCatalog(
        schemaVersion: "1.0",
        lastReviewedNote: L("各平台推荐尺寸与体积上限可能随平台政策更新；可通过 ~/.config/cobaltype/platform_presets.json 或自定义 JSON 覆盖与扩展。"),
        presets: [
            // 小红书
            PlatformPresetSpec(
                id: "xiaohongshu_3x4", name: L("小红书竖版封面 (3:4)"), platform: L("小红书"),
                width: 1242, height: 1660, format: .jpeg, maxBytes: 2 * 1024 * 1024,
                cropPriority: .balanced, cropFallback: .autoSafe,
                notes: L("小红书推荐 3:4 竖版图文规格")
            ),
            PlatformPresetSpec(
                id: "xiaohongshu_square", name: L("小红书方图 (1:1)"), platform: L("小红书"),
                width: 1080, height: 1080, format: .jpeg, maxBytes: 2 * 1024 * 1024,
                cropPriority: .balanced, cropFallback: .autoSafe,
                notes: L("小红书 1:1 方形卡片规格")
            ),
            // 微信公众号
            PlatformPresetSpec(
                id: "wechat_cover", name: L("公众号头条封面 (2.35:1)"), platform: L("微信公众号"),
                width: 900, height: 383, format: .jpeg, maxBytes: 1 * 1024 * 1024,
                cropPriority: .facesFirst, cropFallback: .autoSafe,
                notes: L("微信公众号推文首图推荐比例 2.35:1")
            ),
            PlatformPresetSpec(
                id: "wechat_secondary", name: L("公众号次条封面 (1:1)"), platform: L("微信公众号"),
                width: 500, height: 500, format: .jpeg, maxBytes: 500 * 1024,
                cropPriority: .facesFirst, cropFallback: .autoSafe,
                notes: L("微信公众号次条 1:1 缩略图")
            ),
            // X (Twitter)
            PlatformPresetSpec(
                id: "x_post_16x9", name: L("X / Twitter 配图 (16:9)"), platform: "X",
                width: 1600, height: 900, format: .jpeg, maxBytes: 2 * 1024 * 1024,
                cropPriority: .balanced, cropFallback: .autoSafe,
                notes: L("X 信息流 16:9 高清展示图")
            ),
            PlatformPresetSpec(
                id: "x_banner", name: L("X 主页横幅 (3:1)"), platform: "X",
                width: 1500, height: 500, format: .jpeg, maxBytes: 2 * 1024 * 1024,
                cropPriority: .balanced, cropFallback: .autoSafe,
                notes: L("X 个人主页顶部横幅")
            ),
            PlatformPresetSpec(
                id: "x_avatar", name: L("X 头像 (1:1)"), platform: "X",
                width: 400, height: 400, format: .png, maxBytes: 500 * 1024,
                cropPriority: .facesFirst, cropFallback: .forceCrop,
                notes: L("社交平台头像")
            ),
            // GitHub & Web OG
            PlatformPresetSpec(
                id: "github_social", name: L("GitHub 仓库社交卡片 (2:1)"), platform: "GitHub",
                width: 1280, height: 640, format: .png, maxBytes: 1 * 1024 * 1024,
                cropPriority: .textFirst, cropFallback: .padCanvas,
                notes: L("GitHub Social Preview 推荐 1280×640")
            ),
            PlatformPresetSpec(
                id: "og_image", name: L("网站 OG 分享图 (1200×630)"), platform: "Web",
                width: 1200, height: 630, format: .jpeg, maxBytes: 500 * 1024,
                cropPriority: .textFirst, cropFallback: .autoSafe,
                notes: L("Open Graph 通用链接卡片规格")
            ),
            PlatformPresetSpec(
                id: "website_hero", name: L("官网首屏横幅 (16:9)"), platform: "Web",
                width: 1920, height: 1080, format: .jpeg, maxBytes: 800 * 1024,
                cropPriority: .balanced, cropFallback: .autoSafe,
                notes: L("网页 Hero Banner 1080p")
            ),
            // 通用资产
            PlatformPresetSpec(
                id: "avatar_1024", name: L("高清通用头像 (1024×1024)"), platform: L("通用"),
                width: 1024, height: 1024, format: .png, maxBytes: 1 * 1024 * 1024,
                requireAlpha: true, cropPriority: .facesFirst, cropFallback: .autoSafe,
                notes: L("高分 1:1 头像/品牌图标")
            ),
            PlatformPresetSpec(
                id: "ecommerce_square", name: L("电商主图 (1200×1200)"), platform: L("电商"),
                width: 1200, height: 1200, format: .jpeg, maxBytes: 600 * 1024,
                cropPriority: .foregroundSubject, cropFallback: .padCanvas,
                notes: L("电商商品方形主图")
            ),
            PlatformPresetSpec(
                id: "wallpaper_4k", name: L("4K 桌面壁纸 (3840×2160)"), platform: L("通用"),
                width: 3840, height: 2160, format: .jpeg, maxBytes: 5 * 1024 * 1024,
                cropPriority: .saliency, cropFallback: .autoSafe,
                notes: L("4K 16:9 显示器壁纸")
            )
        ]
    ) }

    /// Load default built-in catalog merged with optional user JSON overrides.
    public static func loadEffective(customConfigPath: String? = nil) throws -> PlatformPresetCatalog {
        var catalog = builtIn
        let candidateURL: URL?
        if let customPath = customConfigPath {
            candidateURL = URL(fileURLWithPath: (customPath as NSString).expandingTildeInPath)
        } else if FileManager.default.fileExists(atPath: defaultUserConfigURL.path) {
            candidateURL = defaultUserConfigURL
        } else {
            candidateURL = nil
        }

        if let url = candidateURL {
            do {
                let data = try Data(contentsOf: url)
                let userCat = try JSONDecoder().decode(PlatformPresetCatalog.self, from: data)
                guard Set(userCat.presets.map(\.id)).count == userCat.presets.count else {
                    throw PlatformPackError.invalidPresetConfig(L("预设 ID 不得重复。"))
                }
                var byId = Dictionary(uniqueKeysWithValues: catalog.presets.map { ($0.id, $0) })
                for spec in userCat.presets {
                    byId[spec.id] = spec
                }
                let ordered = catalog.presets.map { byId[$0.id]! }
                    + userCat.presets.filter { userSpec in !catalog.presets.contains(where: { $0.id == userSpec.id }) }
                catalog = PlatformPresetCatalog(
                    schemaVersion: userCat.schemaVersion,
                    lastReviewedNote: userCat.lastReviewedNote,
                    presets: ordered
                )
            } catch {
                throw PlatformPackError.invalidPresetConfig(error.localizedDescription)
            }
        }
        return catalog
    }
}

/// Output entry for a single exported platform specification.
public struct PlatformPackItemReport: Equatable, Sendable, Codable, Identifiable {
    public let presetId: String
    public let presetName: String
    public let platform: String
    public let outputPath: String
    public let format: String
    public let width: Int
    public let height: Int
    public let bytes: Int
    public let formattedSize: String
    public let reachedMaxBytes: Bool
    public let appliedCropStrategy: String
    public let subjectCoverageRatio: Double
    public let warnings: [String]

    public var id: String { presetId }

    enum CodingKeys: String, CodingKey {
        case presetId = "preset_id"
        case presetName = "preset_name"
        case platform
        case outputPath = "output_path"
        case format, width, height, bytes
        case formattedSize = "formatted_size"
        case reachedMaxBytes = "reached_max_bytes"
        case appliedCropStrategy = "applied_crop_strategy"
        case subjectCoverageRatio = "subject_coverage_ratio"
        case warnings
    }
}

/// Complete report for a multi-spec Platform Pack export.
public struct PlatformPackReport: Equatable, Sendable, Codable {
    public let outputDir: String
    public let totalPresets: Int
    public let succeededCount: Int
    public let failedCount: Int
    public let items: [PlatformPackItemReport]
    public let failures: [BatchFileFailure]
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case outputDir = "output_dir"
        case totalPresets = "total_presets"
        case succeededCount = "succeeded_count"
        case failedCount = "failed_count"
        case items, failures
        case elapsedMs = "elapsed_ms"
    }
}

/// Report returned by macOS AppIcon + Web Favicon generator.
public struct AppIconPackReport: Equatable, Sendable, Codable {
    public let outputDir: String
    public let icnsPath: String?
    public let iconsetDir: String
    public let generatedFiles: [String]
    public let warnings: [String]
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case outputDir = "output_dir"
        case icnsPath = "icns_path"
        case iconsetDir = "iconset_dir"
        case generatedFiles = "generated_files"
        case warnings
        case elapsedMs = "elapsed_ms"
    }
}

/// Parallel multi-spec Platform Pack & macOS AppIcon/Favicon asset generator.
public struct PlatformPackEngine: Sendable {
    private let smartCropEngine = SmartCropEngine()
    private let compressionEngine = CompressionEngine()

    public init() {}

    /// Export multiple platform specifications in parallel from a single source image.
    public func exportPack(
        loaded: LoadedImage,
        stemName: String,
        presetIds: [String],
        outputDir: URL,
        customConfigPath: String? = nil,
        metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance,
        maxConcurrency: Int = ProcessInfo.processInfo.activeProcessorCount
    ) async throws -> PlatformPackReport {
        let start = CFAbsoluteTimeGetCurrent()
        let catalog = try PlatformPresetCatalog.loadEffective(customConfigPath: customConfigPath)
        let byId = Dictionary(uniqueKeysWithValues: catalog.presets.map { ($0.id, $0) })

        let targetSpecs: [PlatformPresetSpec]
        if presetIds.isEmpty {
            targetSpecs = Array(catalog.presets.prefix(5))
        } else {
            let missing = presetIds.filter { byId[$0] == nil }
            if !missing.isEmpty {
                throw PlatformPackError.unknownPresetIds(missing)
            }
            targetSpecs = presetIds.compactMap { byId[$0] }
        }

        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        // Detect Vision subject regions ONCE off the Swift cooperative pool and share across all specs!
        let scEngine = smartCropEngine
        let sharedRegions = try await CobaltypeBlockingExecutor.run {
            try scEngine.detectSubjectRegions(
                loaded: loaded,
                priority: .balanced,
                includeText: true
            ).regions
        }

        let limit = max(1, min(maxConcurrency, targetSpecs.count))
        let engine = self

        enum SpecOutcome: Sendable {
            case ok(Int, PlatformPackItemReport)
            case fail(Int, BatchFileFailure)
        }

        var outcomes: [SpecOutcome] = []
        await withTaskGroup(of: SpecOutcome.self) { group in
            var next = 0
            func enqueue(_ idx: Int) {
                let spec = targetSpecs[idx]
                group.addTask {
                    do {
                        let rep = try await CobaltypeBlockingExecutor.run {
                            try engine.renderSinglePreset(
                                loaded: loaded,
                                stemName: stemName,
                                spec: spec,
                                outputDir: outputDir,
                                metadataPolicy: metadataPolicy,
                                precomputedRegions: sharedRegions
                            )
                        }
                        return .ok(idx, rep)
                    } catch {
                        return .fail(idx, BatchFileFailure(inputPath: spec.id, error: error.localizedDescription))
                    }
                }
            }
            while next < limit { enqueue(next); next += 1 }
            while let done = await group.next() {
                outcomes.append(done)
                if next < targetSpecs.count { enqueue(next); next += 1 }
            }
        }

        let items = outcomes.compactMap { o -> (Int, PlatformPackItemReport)? in
            if case .ok(let i, let r) = o { return (i, r) }
            return nil
        }.sorted { $0.0 < $1.0 }.map(\.1)

        let failures = outcomes.compactMap { o -> (Int, BatchFileFailure)? in
            if case .fail(let i, let f) = o { return (i, f) }
            return nil
        }.sorted { $0.0 < $1.0 }.map(\.1)

        return PlatformPackReport(
            outputDir: outputDir.path,
            totalPresets: targetSpecs.count,
            succeededCount: items.count,
            failedCount: failures.count,
            items: items,
            failures: failures,
            elapsedMs: Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
        )
    }

    /// Synchronous multi-spec export using GCD concurrent work (safe to call from synchronous pipelines without blocking Swift cooperative threads).
    public func exportPackSync(
        loaded: LoadedImage,
        stemName: String,
        presetIds: [String],
        outputDir: URL,
        customConfigPath: String? = nil,
        metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance
    ) throws -> PlatformPackReport {
        let start = CFAbsoluteTimeGetCurrent()
        let catalog = try PlatformPresetCatalog.loadEffective(customConfigPath: customConfigPath)
        let byId = Dictionary(uniqueKeysWithValues: catalog.presets.map { ($0.id, $0) })

        let targetSpecs: [PlatformPresetSpec]
        if presetIds.isEmpty {
            targetSpecs = Array(catalog.presets.prefix(5))
        } else {
            let missing = presetIds.filter { byId[$0] == nil }
            if !missing.isEmpty {
                throw PlatformPackError.unknownPresetIds(missing)
            }
            targetSpecs = presetIds.compactMap { byId[$0] }
        }

        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let sharedRegions = try smartCropEngine.detectSubjectRegions(
            loaded: loaded,
            priority: .balanced,
            includeText: true
        ).regions

        var items: [PlatformPackItemReport] = []
        var failures: [BatchFileFailure] = []
        for spec in targetSpecs {
            if Task.isCancelled { throw CompressionError.cancelled }
            do {
                let rep = try renderSinglePreset(
                    loaded: loaded,
                    stemName: stemName,
                    spec: spec,
                    outputDir: outputDir,
                    metadataPolicy: metadataPolicy,
                    precomputedRegions: sharedRegions
                )
                items.append(rep)
            } catch {
                failures.append(BatchFileFailure(inputPath: spec.id, error: error.localizedDescription))
            }
        }

        return PlatformPackReport(
            outputDir: outputDir.path,
            totalPresets: targetSpecs.count,
            succeededCount: items.count,
            failedCount: failures.count,
            items: items,
            failures: failures,
            elapsedMs: Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
        )
    }

    private func renderSinglePreset(
        loaded: LoadedImage,
        stemName: String,
        spec: PlatformPresetSpec,
        outputDir: URL,
        metadataPolicy: MetadataPolicy,
        precomputedRegions: [SubjectFocusRegion]? = nil
    ) throws -> PlatformPackItemReport {
        let outFormat: ImageFormat = (spec.requireAlpha && loaded.info.hasEffectiveAlpha && !spec.format.supportsAlpha)
            ? .png
            : spec.format

        let cropRes = try smartCropEngine.smartCrop(
            loaded: loaded,
            options: SmartCropOptions(
                targetAspectRatio: spec.aspectRatio,
                targetWidth: spec.width,
                targetHeight: spec.height,
                priority: spec.cropPriority,
                protectText: true,
                fallbackStrategy: spec.cropFallback,
                outputFormat: outFormat,
                quality: 0.92,
                metadataPolicy: metadataPolicy
            ),
            precomputedRegions: precomputedRegions
        )

        var finalData = cropRes.outputData
        var finalFormat = cropRes.outputFormat
        var reachedMax = true
        var warnings = cropRes.warnings

        // Enforce optional maxBytes budget using CompressionEngine while keeping exact preset dimensions
        if let maxB = spec.maxBytes, finalData.count > maxB {
            let croppedLoaded = try ImageLoader.load(data: finalData)
            let comp = try compressionEngine.compress(
                loaded: croppedLoaded,
                options: CompressionOptions(
                    mode: .targetSize,
                    targetBytes: maxB,
                    formatPolicy: .fixed(outFormat.canCompressNatively ? outFormat : .jpeg),
                    metadataPolicy: metadataPolicy,
                    allowResizing: false
                )
            )
            finalData = comp.outputData
            finalFormat = comp.outputFormat
            reachedMax = comp.reachedTarget
            if !reachedMax {
                warnings.append(L("在保持 {0}×{1} 分辨率下未能压至 {2} 以下。", spec.width, spec.height, ByteSizeParser.format(maxB)))
            }
        }

        let fileName = "\(stemName)_\(spec.id).\(finalFormat.fileExtension)"
        let outURL = try OutputWriter.write(finalData, to: outputDir.appendingPathComponent(fileName))

        return PlatformPackItemReport(
            presetId: spec.id,
            presetName: spec.name,
            platform: spec.platform,
            outputPath: outURL.path,
            format: finalFormat.rawValue,
            width: spec.width,
            height: spec.height,
            bytes: finalData.count,
            formattedSize: ByteSizeParser.format(finalData.count),
            reachedMaxBytes: reachedMax,
            appliedCropStrategy: cropRes.appliedStrategy,
            subjectCoverageRatio: cropRes.subjectCoverageRatio,
            warnings: warnings
        )
    }

    // MARK: - macOS AppIcon (.iconset + .icns) & Web Favicon Pack

    public func generateAppIcons(
        loaded: LoadedImage,
        outputDir: URL,
        includeWebIcons: Bool = true,
        buildICNS: Bool = true
    ) throws -> AppIconPackReport {
        let start = CFAbsoluteTimeGetCurrent()
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let iconsetURL = outputDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
        try? FileManager.default.removeItem(at: iconsetURL)
        try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

        // Ensure square source via SmartCrop (autoSafe -> padCanvas for logos/icons so edges aren't chopped!)
        let squareLoaded: LoadedImage
        if loaded.info.width == loaded.info.height {
            squareLoaded = loaded
        } else {
            let sq = try smartCropEngine.smartCrop(
                loaded: loaded,
                options: SmartCropOptions(
                    targetAspectRatio: 1.0,
                    priority: .foregroundSubject,
                    fallbackStrategy: .padCanvas,
                    padBackgroundColor: .white,
                    outputFormat: .png
                )
            )
            squareLoaded = try ImageLoader.load(data: sq.outputData)
        }

        let macIconSpecs: [(name: String, px: Int)] = [
            ("icon_16x16.png", 16),
            ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32),
            ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128),
            ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256),
            ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512),
            ("icon_512x512@2x.png", 1024)
        ]

        var generated: [String] = []
        var warnings: [String] = []
        let isSRGB = (squareLoaded.colorSpace.name as String?) == (CGColorSpace.sRGB as String)

        func writeSquarePNG(px: Int, to url: URL) throws {
            guard let resized = ImageResizer.resize(
                rgbaPixels: squareLoaded.rgbaPixels,
                srcWidth: squareLoaded.info.width,
                srcHeight: squareLoaded.info.height,
                dstWidth: px,
                dstHeight: px,
                colorSpace: squareLoaded.colorSpace,
                hasAlpha: squareLoaded.info.hasEffectiveAlpha
            ) else {
                throw PlatformPackError.icnsGenerationFailed(L("缩放到 {0}×{1} 失败。", px, px))
            }
            let analysis = ImageLoader.analyzeRGBA(resized.rgbaPixels)
            guard let png = PNGEncoder.encodeLossless(
                rgbaPixels: resized.rgbaPixels,
                width: px,
                height: px,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                isGrayscale: analysis.isGrayscale,
                exactPalette: analysis.exactPalette,
                iccProfileData: squareLoaded.iccProfileData,
                isSRGB: isSRGB
            ) else {
                throw PlatformPackError.icnsGenerationFailed(L("编码 {0} 失败。", url.lastPathComponent))
            }
            try png.write(to: url, options: .atomic)
            generated.append(url.path)
        }

        for spec in macIconSpecs {
            try writeSquarePNG(px: spec.px, to: iconsetURL.appendingPathComponent(spec.name))
        }

        var icnsPath: String? = nil
        if buildICNS {
            let icnsURL = outputDir.appendingPathComponent("AppIcon.icns")
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
            proc.arguments = ["-c", "icns", iconsetURL.path, "-o", icnsURL.path]
            let errPipe = Pipe()
            proc.standardError = errPipe
            do {
                try proc.run()
                proc.waitUntilExit()
                if proc.terminationStatus == 0 && FileManager.default.fileExists(atPath: icnsURL.path) {
                    icnsPath = icnsURL.path
                    generated.append(icnsURL.path)
                } else {
                    let msg = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    warnings.append(L("iconutil 生成 .icns 失败（已保留完整 .iconset）：{0}", msg.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
            } catch {
                warnings.append(L("调用 iconutil 失败（已保留完整 .iconset）：{0}", error.localizedDescription))
            }
        }

        if includeWebIcons {
            let webDir = outputDir.appendingPathComponent("web-icons", isDirectory: true)
            try FileManager.default.createDirectory(at: webDir, withIntermediateDirectories: true)
            let webSpecs: [(String, Int)] = [
                ("favicon-16x16.png", 16),
                ("favicon-32x32.png", 32),
                ("apple-touch-icon.png", 180),
                ("icon-192.png", 192),
                ("icon-512.png", 512)
            ]
            for (name, px) in webSpecs {
                try writeSquarePNG(px: px, to: webDir.appendingPathComponent(name))
            }
        }

        return AppIconPackReport(
            outputDir: outputDir.path,
            icnsPath: icnsPath,
            iconsetDir: iconsetURL.path,
            generatedFiles: generated,
            warnings: warnings,
            elapsedMs: Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
        )
    }
}
