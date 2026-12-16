import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
@testable import CobaltypeCore

@Suite("Phase 3 & 4 Engines Tests (SmartCrop, PlatformPack, ContentAware, Full Recipe Pipelines)", .serialized)
struct Phase3And4Tests {

    private func makeTechDiagramScreenshot(width: Int = 1280, height: Int = 800) -> Data {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        // Clean editorial background + subtle photographic lower gradient + crisp technical grid + dense text
        ctx.setFillColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Crisp 1px CAD/diagram lines & boxes
        ctx.setStrokeColor(red: 0.12, green: 0.34, blue: 0.77, alpha: 0.85)
        ctx.setLineWidth(1.5)
        for i in 0..<8 {
            let y = 80.0 + Double(i) * 42.0
            ctx.move(to: CGPoint(x: 60, y: y))
            ctx.addLine(to: CGPoint(x: Double(width - 60), y: y))
        }
        ctx.strokePath()

        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 60, y: 420, width: 1160, height: 320))
        ctx.setStrokeColor(red: 0.07, green: 0.13, blue: 0.24, alpha: 0.3)
        ctx.stroke(CGRect(x: 60, y: 420, width: 1160, height: 320))

        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 28, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.06, green: 0.11, blue: 0.22, alpha: 1)
        ]
        let lines = [
            "ARCHITECTURE SPECIFICATION · COBALTYPE 2.0",
            "API_KEY = sk-proj-TestDemoKeyForPipeline123456",
            "Pipeline: Straight RGBA8 -> Vision -> SmartOptimizer",
            "Target Budget: <= 80 KB · Crisp Text & Diagram Lines"
        ]
        var ty = 685.0
        for line in lines {
            let ct = CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attrs))
            ctx.textPosition = CGPoint(x: 92, y: ty)
            CTLineDraw(ct, ctx)
            ty -= 62.0
        }

        let cg = ctx.makeImage()!
        return ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: false)!
    }

    @Test("SmartCropEngine detects regions, honors manual anchor, and offers safe non-truncating fallback on extreme aspect ratios")
    func testSmartCropAndExtremeAspectSafety() throws {
        let data = makeTechDiagramScreenshot(width: 1280, height: 800)
        let loaded = try ImageLoader.load(data: data)
        let engine = SmartCropEngine()

        let regions = try engine.detectSubjectRegions(loaded: loaded, priority: .textFirst, includeText: true)
        #expect(!regions.regions.isEmpty)

        // Normal 4:3 crop
        let normal = try engine.smartCrop(
            loaded: loaded,
            options: SmartCropOptions(targetAspectRatio: 4.0 / 3.0, priority: .textFirst, fallbackStrategy: .forceCrop)
        )
        #expect(normal.appliedStrategy == "crop")
        let aspect = Double(normal.width) / Double(normal.height)
        #expect(abs(aspect - (4.0 / 3.0)) < 0.03)

        // Extreme tall 9:20 aspect ratio on wide text banner -> autoSafe must protect subjects via extend_backdrop or propose alternatives!
        let extreme = try engine.smartCrop(
            loaded: loaded,
            options: SmartCropOptions(targetAspectRatio: 9.0 / 20.0, priority: .textFirst, fallbackStrategy: .autoSafe)
        )
        #expect(extreme.candidateProposals.contains { $0.strategy == "pad_canvas" })
        #expect(extreme.subjectCoverageRatio > 0.9)

        // Manual anchor override
        let anchored = try engine.smartCrop(
            loaded: loaded,
            options: SmartCropOptions(targetAspectRatio: 1.0, manualAnchorX: 0.2, manualAnchorY: 0.2, fallbackStrategy: .forceCrop)
        )
        #expect(anchored.chosenCropRect != nil)
        #expect(anchored.chosenCropRect!.x < 100)
    }

    @Test("PlatformPackEngine exports multi-spec platform packs in parallel, loads custom JSON presets, and builds macOS AppIcon.icns")
    func testPlatformPackAndAppIcons() async throws {
        let data = makeTechDiagramScreenshot(width: 1200, height: 900)
        let loaded = try ImageLoader.load(data: data)
        let engine = PlatformPackEngine()

        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("CobaltypePackTest_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // 1. Parallel multi-spec export
        let packDir = tmpDir.appendingPathComponent("social", isDirectory: true)
        let report = try await engine.exportPack(
            loaded: loaded,
            stemName: "launch",
            presetIds: ["xiaohongshu_3x4", "og_image", "x_post_16x9"],
            outputDir: packDir
        )
        #expect(report.totalPresets == 3)
        #expect(report.succeededCount == 3 && report.failedCount == 0)
        for item in report.items {
            #expect(FileManager.default.fileExists(atPath: item.outputPath))
        }
        let og = report.items.first { $0.presetId == "og_image" }!
        #expect(og.width == 1200 && og.height == 630)
        #expect(og.reachedMaxBytes)

        // 2. External JSON preset override
        let customJSON = tmpDir.appendingPathComponent("custom_presets.json")
        let customCatalog = PlatformPresetCatalog(
            schemaVersion: "1.0",
            lastReviewedNote: "Custom test preset",
            presets: [
                PlatformPresetSpec(
                    id: "custom_banner", name: "Custom 600x200", platform: "Custom",
                    width: 600, height: 200, format: .png, maxBytes: 200_000
                )
            ]
        )
        try JSONEncoder().encode(customCatalog).write(to: customJSON)
        let loadedCat = try PlatformPresetCatalog.loadEffective(customConfigPath: customJSON.path)
        #expect(loadedCat.presets.contains { $0.id == "custom_banner" })

        // 3. macOS AppIcon (.iconset + AppIcon.icns) + Web Favicons
        let iconDir = tmpDir.appendingPathComponent("icons", isDirectory: true)
        let iconReport = try engine.generateAppIcons(loaded: loaded, outputDir: iconDir, includeWebIcons: true, buildICNS: true)
        #expect(iconReport.icnsPath != nil)
        #expect(FileManager.default.fileExists(atPath: iconReport.icnsPath!))
        #expect(iconReport.generatedFiles.count >= 15) // 10 iconset PNGs + 1 icns + 5 web icons
    }

    @Test("ContentAwareCompressor protects text & technical edges and beats standard lossy JPEG on weighted fidelity")
    func testContentAwareCompression() throws {
        let data = makeTechDiagramScreenshot(width: 1280, height: 800)
        let loaded = try ImageLoader.load(data: data)

        let target = 75 * 1024 // 75 KB
        let cac = ContentAwareCompressor()
        let cacRes = try cac.compress(
            loaded: loaded,
            options: ContentAwareCompressionOptions(targetBytes: target, allowResizing: true)
        )

        #expect(cacRes.reachedTarget)
        #expect(cacRes.compressedBytes <= target)
        #expect(cacRes.importanceSummary.textRegionCount >= 2)
        #expect(cacRes.weightedSSIM >= 0.95)
        #expect(cacRes.edgeSharpnessRetention >= 0.90)

        // Compare against plain fixed-JPEG standard compression at the same byte budget
        let plainRes = try CompressionEngine().compress(
            loaded: loaded,
            options: CompressionOptions(mode: .targetSize, targetBytes: target, formatPolicy: .fixed(.jpeg), allowResizing: false)
        )
        let (weights, _, _, _) = cac.buildImportanceMap(loaded: loaded)
        let plainEval = QualityLab.evaluateWeightedSSIM(reference: loaded, candidateData: plainRes.outputData, spatialWeights: weights)
        // Content-aware codec/parameter search should equal or beat plain JPEG on text-weighted SSIM!
        #expect(cacRes.weightedSSIM >= plainEval.weightedSSIM - 0.005)
    }

    @Test("Full RecipeEngine executes built-in Software Screenshot Delivery & Multi-Platform Publish recipes in memory")
    func testFullRecipeEngineBuiltInPipelines() throws {
        let data = makeTechDiagramScreenshot(width: 1000, height: 640)
        let loaded = try ImageLoader.load(data: data)
        let engine = RecipeEngine()

        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("CobaltypeRecipeTest_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // 1. Software Screenshot Delivery: redact -> studio_frame -> compress -> audit_quality
        let screenshotRecipe = Recipe.builtInTemplates[0]
        let out1 = try engine.execute(recipe: screenshotRecipe, loaded: loaded, outputDir: tmpDir)
        #expect(out1.report.status == "succeeded")
        #expect(out1.report.steps.count == 4)
        #expect(out1.report.steps.allSatisfy { $0.status == "succeeded" })
        #expect(out1.primaryData != nil)
        #expect(out1.primaryData!.count <= 500 * 1024)
        #expect(out1.report.outputPath != nil && FileManager.default.fileExists(atPath: out1.report.outputPath!))

        // 2. Multi-Platform Publish: audit_provenance -> platform_pack
        let publishRecipe = Recipe.builtInTemplates[2]
        let packOutDir = tmpDir.appendingPathComponent("publish", isDirectory: true)
        let out2 = try engine.execute(recipe: publishRecipe, loaded: loaded, outputDir: packOutDir)
        #expect(out2.report.status == "succeeded")
        #expect(out2.report.additionalOutputs.count == 3)
    }
}
