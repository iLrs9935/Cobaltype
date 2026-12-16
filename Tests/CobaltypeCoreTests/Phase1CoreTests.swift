import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
@testable import CobaltypeCore

@Suite("Phase 1 Infrastructure Tests (Metadata, QualityLab, SmartOptimizer, RecipeEngine)")
struct Phase1CoreTests {

    private func makePhoto(width: Int = 640, height: Int = 480, withAlpha: Bool = false) -> Data {
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            let fy = Double(y) / Double(max(1, height - 1))
            for x in 0..<width {
                let fx = Double(x) / Double(max(1, width - 1))
                let wave = sin(fx * 20.0) * cos(fy * 15.0) * 42.0
                let i = (y * width + x) * 4
                let rv = Int((fx * 195.0 + wave + 25.0).rounded())
                let gv = Int((fy * 185.0 - wave * 0.5 + 30.0).rounded())
                let bv = Int(((1.0 - fx * 0.7) * 190.0 + wave * 0.4).rounded())
                rgba[i] = UInt8(max(0, min(255, rv)))
                rgba[i + 1] = UInt8(max(0, min(255, gv)))
                rgba[i + 2] = UInt8(max(0, min(255, bv)))
                rgba[i + 3] = withAlpha && (x < width / 4 && y < height / 4) ? 0 : 255
            }
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let cg = ImageLoader.makeCGImage(rgbaPixels: rgba, width: width, height: height, colorSpace: cs, hasAlpha: withAlpha)!
        return ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: withAlpha)!
    }

    private func makeTextCardPNG(text: String, width: Int = 720, height: Int = 220) -> Data {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 34, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.07, green: 0.13, blue: 0.24, alpha: 1)
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attrStr)
        ctx.textPosition = CGPoint(x: 36, y: 95)
        CTLineDraw(line, ctx)

        let cg = ctx.makeImage()!
        return ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: false)!
    }

    private func makeJPEGWithPrivacyAndProvenance() -> Data {
        let png = makePhoto(width: 320, height: 240)
        let loaded = try! ImageLoader.load(data: png)
        let props: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 31.2304,
                kCGImagePropertyGPSLongitude: 121.4737
            ] as [CFString: Any],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifBodySerialNumber: "SN-99887766",
                kCGImagePropertyExifUserComment: "Secret internal lab shot"
            ] as [CFString: Any],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "TestCam",
                kCGImagePropertyTIFFModel: "X100",
                kCGImagePropertyTIFFCopyright: "© 2026 Cobaltype Studio",
                kCGImagePropertyTIFFSoftware: "Stable Diffusion XL"
            ] as [CFString: Any],
            kCGImagePropertyIPTCDictionary: [
                kCGImagePropertyIPTCCopyrightNotice: "All Rights Reserved 2026",
                kCGImagePropertyIPTCExtDigitalSourceType: "trainedAlgorithmicMedia"
            ] as [CFString: Any],
            kCGImageDestinationLossyCompressionQuality: 0.92
        ]
        let out = NSMutableData()
        let dest = CGImageDestinationCreateWithData(out, ImageFormat.jpeg.uti as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, loaded.cgImage, props as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    // MARK: - 1. MetadataPolicy & Provenance Separation

    @Test("MetadataProcessor distinguishes privacy metadata from copyright/AI provenance and filters per policy")
    func testMetadataPolicyFiltering() throws {
        let raw = makeJPEGWithPrivacyAndProvenance()
        let loaded = try ImageLoader.load(data: raw)

        #expect(loaded.info.hasPrivacyMetadata)
        #expect(loaded.info.hasProvenanceMetadata)
        #expect(loaded.metadataAudit.hasGPS)
        #expect(loaded.metadataAudit.hasDeviceSerial)
        #expect(loaded.metadataAudit.hasCopyright)
        #expect(loaded.metadataAudit.hasDigitalSourceType)
        #expect(loaded.metadataAudit.hasAIDeclarationText)

        // stripPrivacyOnly removes GPS & serial while preserving copyright & DigitalSourceType
        let safeEncoded = ImageIOEncoder.encode(
            cgImage: loaded.cgImage,
            format: .jpeg,
            quality: 0.92,
            hasEffectiveAlpha: false,
            preservedProperties: loaded.originalProperties,
            metadataPolicy: .stripPrivacyOnly
        )!
        let reloaded = try ImageLoader.load(data: safeEncoded)
        #expect(!reloaded.metadataAudit.hasGPS)
        #expect(!reloaded.metadataAudit.hasDeviceSerial)
        #expect(reloaded.metadataAudit.hasCopyright)
        #expect(reloaded.metadataAudit.hasDigitalSourceType)

        // PNG text chunk preservation under preserve_provenance
        let pngWithChunks = PNGEncoder.encodeLossless(
            rgbaPixels: loaded.rgbaPixels,
            width: loaded.info.width,
            height: loaded.info.height,
            hasEffectiveAlpha: false,
            isGrayscale: false,
            exactPalette: nil,
            iccProfileData: loaded.iccProfileData,
            isSRGB: true,
            preservedTextChunks: [
                PNGTextChunk(chunkType: "iTXt", keyword: "parameters", text: "Steps: 20, Sampler: Euler, Model: SDXL"),
                PNGTextChunk(chunkType: "iTXt", keyword: "LocalNote", text: "private scratch")
            ]
        )!
        let pngLoaded = try ImageLoader.load(data: pngWithChunks)
        #expect(pngLoaded.pngTextChunks.count == 2)
        let kept = MetadataProcessor.filterPNGTextChunks(pngLoaded.pngTextChunks, policy: .stripAllExceptColorAndProvenance)
        #expect(kept.count == 1 && kept[0].keyword == "parameters")
    }

    @Test("Compression never reuses a file containing GPS to meet a provenance-preserving budget")
    func testCompressionMetadataPolicy() throws {
        let loaded = try ImageLoader.load(data: makeJPEGWithPrivacyAndProvenance())
        let engine = CompressionEngine()
        let result = try engine.compress(loaded: loaded, options: .init(targetBytes: 500_000, metadataPolicy: .stripPrivacyOnly))
        let audit = try ImageLoader.load(data: result.outputData).metadataAudit
        #expect(!audit.hasGPS)
        #expect(!audit.hasDeviceSerial)
        #expect(audit.hasCopyright)
        #expect(audit.hasDigitalSourceType)
        #expect(throws: CompressionError.metadataConflict) {
            try engine.compress(loaded: loaded, options: .init(mode: .losslessOnly, metadataPolicy: .stripPrivacyOnly))
        }
    }

    // MARK: - 2. QualityLab

    @Test("QualityLab enforces explicit resolution alignment, distinguishes lossless vs lossy, generates heatmap, and evaluates OCR")
    func testQualityLabCoreAndOCR() throws {
        let origData = makePhoto(width: 400, height: 300)
        let orig = try ImageLoader.load(data: origData)

        // Identical comparison -> mathematicalLossless
        let exactReport = try QualityLab.compare(reference: orig, candidate: orig, alignment: .strictExactOnly)
        #expect(exactReport.isMathematicalLossless)
        #expect(exactReport.fidelityClassification == .mathematicalLossless)
        #expect(exactReport.ssim == 1.0 && exactReport.mse == 0.0)

        // Lossy JPEG (even high quality) MUST NOT be labeled mathematicalLossless!
        let jpgData = ImageIOEncoder.encode(cgImage: orig.cgImage, format: .jpeg, quality: 0.94, hasEffectiveAlpha: false)!
        let jpgLoaded = try ImageLoader.load(data: jpgData)
        let lossyReport = try QualityLab.compare(
            reference: orig,
            candidate: jpgLoaded,
            alignment: .strictExactOnly,
            thresholds: QualityAuditThresholds(minSSIM: 0.94, requireSameResolution: true)
        )
        #expect(!lossyReport.isMathematicalLossless)
        #expect(lossyReport.fidelityClassification != .mathematicalLossless)
        #expect(lossyReport.ssim > 0.95)
        #expect(lossyReport.auditPassed == true)

        // Mismatched resolution rejected under strictExactOnly, accepted with explicit alignment
        let ops = ImageOperationsEngine()
        let halfRes = try ops.resize(loaded: orig, options: ResizeOptions(mode: .percentage(0.5)))
        let halfLoaded = try ImageLoader.load(data: halfRes.outputData)

        #expect(throws: QualityLabError.self) {
            _ = try QualityLab.compare(reference: orig, candidate: halfLoaded, alignment: .strictExactOnly)
        }
        let alignedReport = try QualityLab.compare(
            reference: orig,
            candidate: halfLoaded,
            alignment: .upscaleCandidateToReference,
            thresholds: QualityAuditThresholds(requireSameResolution: true)
        )
        #expect(!alignedReport.resolutionMatched)
        #expect(alignedReport.auditPassed == false)
        #expect(!alignedReport.failedChecks.isEmpty)

        // Difference heatmap generation
        let heatmap = try QualityLab.generateDifferenceHeatmap(reference: orig, candidate: jpgLoaded, gain: 8.0)
        #expect(heatmap.width == 400 && heatmap.height == 300)
        #expect(heatmap.maxPixelDelta > 0)
        #expect(heatmap.pngData.count > 100)

        // OCR retention audit on crisp text card
        let textPNG = makeTextCardPNG(text: "COBALTYPE QUALITY AUDIT 2026")
        let textOrig = try ImageLoader.load(data: textPNG)
        let textJPEG = ImageIOEncoder.encode(cgImage: textOrig.cgImage, format: .jpeg, quality: 0.90, hasEffectiveAlpha: false)!
        let textCand = try ImageLoader.load(data: textJPEG)
        let ocrReport = try QualityLab.compare(
            reference: textOrig,
            candidate: textCand,
            alignment: .strictExactOnly,
            evaluateOCR: true
        )
        #expect(ocrReport.ocrMetrics != nil)
        #expect((ocrReport.ocrMetrics?.referenceCharCount ?? 0) >= 10)
        #expect((ocrReport.ocrMetrics?.characterRetentionRatio ?? 0) >= 0.85)
    }

    // MARK: - 3. SmartOptimizer

    @Test("SmartOptimizer solves multi-objective constraints, builds Pareto front, and honestly reports infeasibility")
    func testSmartOptimizerFeasibleAndInfeasible() throws {
        let origData = makePhoto(width: 800, height: 600, withAlpha: false)
        let loaded = try ImageLoader.load(data: origData)
        let solver = SmartOptimizer()

        // Feasible case
        let feasibleRes = try solver.optimize(
            loaded: loaded,
            constraints: OptimizationConstraints(
                maxBytes: 60 * 1024,
                minWidth: 600,
                minSSIM: 0.94,
                allowedFormats: [.jpeg, .heic],
                allowResizing: true,
                priority: .maxQuality
            )
        )
        #expect(feasibleRes.status == .feasible)
        #expect(feasibleRes.selected != nil)
        #expect(feasibleRes.selected!.summary.bytes <= 60 * 1024)
        #expect(feasibleRes.selected!.summary.width >= 600)
        #expect(feasibleRes.selected!.summary.ssim >= 0.94)
        #expect(!feasibleRes.paretoFront.isEmpty)

        // Verify Pareto front is genuinely non-dominated
        for p in feasibleRes.paretoFront {
            #expect(p.summary.isParetoOptimal)
        }

        // Infeasible case: impossible 2 KB limit at full 800px width + SSIM >= 0.99
        let infeasibleRes = try solver.optimize(
            loaded: loaded,
            constraints: OptimizationConstraints(
                maxBytes: 2 * 1024,
                minWidth: 800,
                minSSIM: 0.99,
                allowedFormats: [.jpeg],
                allowResizing: false
            )
        )
        #expect(infeasibleRes.status == .infeasible)
        #expect(infeasibleRes.selected == nil) // Must NEVER silently violate hard constraints!
        #expect(!infeasibleRes.violations.isEmpty)
        #expect(!infeasibleRes.compromiseSuggestions.isEmpty)

        // Static alpha/format contradiction
        let alphaLoaded = try ImageLoader.load(data: makePhoto(width: 240, height: 240, withAlpha: true))
        let alphaConflict = try solver.optimize(
            loaded: alphaLoaded,
            constraints: OptimizationConstraints(
                allowedFormats: [.jpeg],
                preserveAlpha: true
            )
        )
        #expect(alphaConflict.status == .infeasible)
        #expect(alphaConflict.selected == nil)
    }

    // MARK: - 4. RecipeEngine

    @Test("RecipeEngine validates, dry-runs conditional steps, and runs in-memory multi-step pipeline with branches")
    func testRecipeEnginePipelineAndBranches() throws {
        let loaded = try ImageLoader.load(data: makePhoto(width: 800, height: 600))
        let recipe = Recipe(
            id: "test_pipe",
            name: "测试内存流水线",
            steps: [
                RecipeStep(
                    id: "skip_if_tiny",
                    type: .resize,
                    when: RecipeCondition(minWidth: 2000),
                    params: ["width": .int(1000)]
                ),
                RecipeStep(
                    id: "resize_half",
                    type: .resize,
                    params: ["scale": .double(0.5)]
                ),
                RecipeStep(
                    id: "crop_square",
                    type: .transform,
                    params: ["aspect_ratio": .string("1:1")]
                ),
                RecipeStep(
                    id: "opt_final",
                    type: .optimize,
                    params: ["max_bytes": .int(45_000), "format": .string("jpeg")]
                ),
                RecipeStep(
                    id: "audit",
                    type: .auditQuality,
                    params: ["alignment": .string("upscale_candidate"), "min_ssim": .double(0.85)]
                )
            ],
            branches: [
                RecipeBranch(
                    id: "thumb",
                    name: "缩略图分支",
                    suffix: "_thumb",
                    steps: [
                        RecipeStep(id: "b1", type: .resize, params: ["width": .int(128), "height": .int(128)]),
                        RecipeStep(id: "b2", type: .convert, params: ["target_format": .string("png")])
                    ]
                )
            ]
        )

        // JSON serialization round-trip
        let jsonStr = try recipe.toJSONString()
        let decodedRecipe = try Recipe.fromJSON(Data(jsonStr.utf8))
        #expect(decodedRecipe == recipe)

        let engine = RecipeEngine()
        let validation = engine.validate(recipe: decodedRecipe, input: loaded)
        #expect(validation.valid)

        let dryRun = engine.dryRun(recipe: decodedRecipe, input: loaded)
        #expect(dryRun.valid)
        #expect(dryRun.steps[0].willExecute == false) // minWidth 2000 not met on 800px input
        #expect(dryRun.steps[1].willExecute == true)

        let output = try engine.execute(recipe: decodedRecipe, loaded: loaded)
        #expect(output.report.status == "succeeded")
        #expect(output.report.steps[0].status == "skipped")
        #expect(output.report.finalWidth == 300 && output.report.finalHeight == 300)
        #expect(output.primaryData != nil && output.primaryData!.count <= 45_000)
        #expect(output.branchData.count == 1)
        #expect(output.branchData[0].width == 128 && output.branchData[0].height == 128)
        #expect(output.report.qualityAudit != nil)
    }
}
