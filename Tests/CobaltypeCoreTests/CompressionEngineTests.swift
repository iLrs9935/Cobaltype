import CoreGraphics
import Foundation
import ImageIO
import Testing
import CobaltypeMCP
@testable import CobaltypeCore

@Suite("CobaltypeCore Compression Engine Tests")
struct CompressionEngineTests {

    // MARK: - Synthetic Test Image Builders

    /// Generates a rich photographic-like gradient + high-frequency texture image (realistic compression behavior).
    private func makeRichImage(width: Int, height: Int, withAlpha: Bool = false) -> (cgImage: CGImage, rgba: [UInt8]) {
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        var state: UInt64 = 0x1234_5678_9ABC_DEF0
        @inline(__always)
        func nextRand() -> UInt8 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return UInt8((state >> 56) & 0xFF)
        }

        for y in 0..<height {
            let fy = Double(y) / Double(max(1, height - 1))
            for x in 0..<width {
                let fx = Double(x) / Double(max(1, width - 1))
                let wave = sin(fx * 18.0) * cos(fy * 14.0) * 38.0
                let detail = sin(fx * 55.0 + fy * 30.0) * 10.0
                // Subtle realistic sensor grain (±2.5) instead of heavy incompressible white noise
                let grain = Double(Int(nextRand()) - 128) * 0.02
                let r = UInt8(max(0, min(255, Int((fx * 200.0 + wave + detail + grain + 22.0).rounded()))))
                let g = UInt8(max(0, min(255, Int((fy * 185.0 - wave * 0.6 + detail * 0.5 + grain + 28.0).rounded()))))
                let b = UInt8(max(0, min(255, Int(((1.0 - fx * 0.7) * 195.0 + sin((fx + fy) * 10.0) * 32.0 + grain).rounded()))))

                let a: UInt8
                if withAlpha {
                    let dx = fx - 0.5
                    let dy = fy - 0.5
                    let dist = sqrt(dx * dx + dy * dy)
                    if dist > 0.45 {
                        a = 0
                    } else if dist > 0.35 {
                        a = UInt8(max(0, min(255, Int(((0.45 - dist) / 0.10 * 255.0).rounded()))))
                    } else {
                        a = 255
                    }
                } else {
                    a = 255
                }

                let idx = (y * width + x) * 4
                rgba[idx] = r
                rgba[idx + 1] = g
                rgba[idx + 2] = b
                rgba[idx + 3] = a
            }
        }

        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let img = ImageLoader.makeCGImage(rgbaPixels: rgba, width: width, height: height, colorSpace: cs, hasAlpha: withAlpha)!
        return (img, rgba)
    }

    /// Generates a flat UI-style graphic with <= 16 exact colors (ideal for lossless indexed PNG).
    private func makeUIGraphic(width: Int, height: Int) -> Data {
        let palette: [RGBA8] = [
            RGBA8(r: 245, g: 247, b: 250, a: 255),
            RGBA8(r: 28, g: 126, b: 214, a: 255),
            RGBA8(r: 55, g: 178, b: 77, a: 255),
            RGBA8(r: 240, g: 62, b: 62, a: 255),
            RGBA8(r: 33, g: 37, b: 41, a: 255),
            RGBA8(r: 255, g: 255, b: 255, a: 255)
        ]
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let block = ((x / 64) + (y / 64)) % palette.count
                let c = palette[block]
                let i = (y * width + x) * 4
                rgba[i] = c.r; rgba[i + 1] = c.g; rgba[i + 2] = c.b; rgba[i + 3] = c.a
            }
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let cg = ImageLoader.makeCGImage(rgbaPixels: rgba, width: width, height: height, colorSpace: cs, hasAlpha: true)!
        return ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: false)!
    }

    /// Creates a JPEG with a bloated fake EXIF/APP1 metadata chunk (e.g. 40 KB) to verify zero-reencode lossless stripping.
    private func makeBloatedJPEG(width: Int, height: Int, extraMetadataBytes: Int = 40_000, orientation: UInt32 = 1) -> Data {
        let (cg, _) = makeRichImage(width: width, height: height, withAlpha: false)
        var props: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFOrientation: orientation,
                kCGImagePropertyTIFFImageDescription: String(repeating: "METADATA_PAYLOAD_", count: extraMetadataBytes / 17)
            ] as [CFString: Any]
        ]
        props[kCGImageDestinationLossyCompressionQuality] = 0.92
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, ImageFormat.jpeg.uti as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return data as Data
    }

    // MARK: - Tests

    @Test("Lossless JPEG metadata stripping preserves exact pixels and shrinks bloated EXIF")
    func testJPEGLosslessStrip() throws {
        let jpeg = makeBloatedJPEG(width: 512, height: 384, extraMetadataBytes: 45_000, orientation: 1)
        let loaded = try ImageLoader.load(data: jpeg)
        #expect(loaded.info.format == .jpeg)

        let engine = CompressionEngine()
        let result = try engine.compress(
            loaded: loaded,
            options: CompressionOptions(mode: .losslessOnly, formatPolicy: .keepOriginal, stripMetadata: true)
        )

        #expect(result.qualityReport.isPixelLossless)
        #expect(result.strategy == .losslessMetadataStrip)
        #expect(result.compressedBytes < result.originalBytes - 30_000)

        // Verify decoded pixels are bit-identical
        let check = QualityMetrics.evaluate(original: loaded, compressedData: result.outputData)
        #expect(check.isPixelLossless)
    }

    @Test("Lossless JPEG stripping preserves EXIF orientation when rotated (orientation = 6)")
    func testJPEGLosslessStripKeepsOrientation() throws {
        let jpeg = makeBloatedJPEG(width: 400, height: 240, extraMetadataBytes: 30_000, orientation: 6)
        let loaded = try ImageLoader.load(data: jpeg)
        // Orientation 6 swaps width/height when upright
        #expect(loaded.info.orientation == 6)
        #expect(loaded.info.width == 240)
        #expect(loaded.info.height == 400)

        let engine = CompressionEngine()
        let result = try engine.compress(
            loaded: loaded,
            options: CompressionOptions(mode: .losslessOnly, formatPolicy: .keepOriginal, stripMetadata: true)
        )

        #expect(result.compressedBytes < result.originalBytes - 20_000)
        let reloaded = try ImageLoader.load(data: result.outputData)
        #expect(reloaded.info.orientation == 6)
        #expect(reloaded.info.width == 240)
        #expect(reloaded.info.height == 400)
    }

    @Test("Lossless PNG optimization compresses flat UI graphics via exact indexed palette")
    func testPNGLosslessExactPalette() throws {
        let png = makeUIGraphic(width: 512, height: 512)
        let loaded = try ImageLoader.load(data: png)
        #expect(loaded.exactPalette != nil)
        #expect(loaded.exactPalette!.count == 6)

        let engine = CompressionEngine()
        let result = try engine.compress(
            loaded: loaded,
            options: CompressionOptions(mode: .losslessOnly, formatPolicy: .keepOriginal, stripMetadata: true)
        )

        #expect(result.qualityReport.isPixelLossless)
        #expect(result.compressedBytes <= result.originalBytes)

        // Verify round-trip pixels match 100% bit-exact
        let verify = QualityMetrics.evaluate(original: loaded, compressedData: result.outputData)
        #expect(verify.isPixelLossless)
        #expect(verify.ssim == 1.0)
    }

    @Test("JPEG target-size compression hits target bytes while maximizing visual fidelity")
    func testJPEGTargetSizeAccuracy() throws {
        let (cg, _) = makeRichImage(width: 1200, height: 900, withAlpha: false)
        let original = ImageIOEncoder.encode(cgImage: cg, format: .jpeg, quality: 0.98, hasEffectiveAlpha: false)!
        #expect(original.count > 120_000)

        let target = 60 * 1024 // 60 KB
        let engine = CompressionEngine()
        let result = try engine.compress(
            data: original,
            options: CompressionOptions(
                mode: .targetSize,
                targetBytes: target,
                formatPolicy: .keepOriginal,
                stripMetadata: true,
                allowResizing: false
            )
        )

        #expect(result.reachedTarget)
        #expect(result.compressedBytes <= target)
        #expect(result.compressedBytes > Int(Double(target) * 0.70)) // Doesn't wildly undershoot target!
        #expect(result.outputWidth == 1200 && result.outputHeight == 900)
        #expect(result.qualityReport.ssim > 0.90)
    }

    @Test("PNG target-size compression uses RGBA palette quantization and preserves transparency")
    func testPNGTargetSizeWithAlpha() throws {
        let (cg, _) = makeRichImage(width: 600, height: 600, withAlpha: true)
        let original = ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: true)!
        #expect(original.count > 150_000)

        let target = 80 * 1024 // 80 KB
        let engine = CompressionEngine()
        let result = try engine.compress(
            data: original,
            options: CompressionOptions(
                mode: .targetSize,
                targetBytes: target,
                formatPolicy: .fixed(.png),
                stripMetadata: true,
                allowResizing: true
            )
        )

        #expect(result.outputFormat == .png)
        #expect(result.reachedTarget)
        #expect(result.compressedBytes <= target)

        // Check transparency survived!
        let decoded = try ImageLoader.load(data: result.outputData)
        #expect(decoded.info.hasEffectiveAlpha)
        // Corner pixel (0,0) must still be fully transparent
        #expect(decoded.rgbaPixels[3] == 0)
        #expect(result.qualityReport.ssim > 0.90)
    }

    @Test("HEIC and AVIF target-size compression work natively via macOS ImageIO")
    func testHEICAndAVIFTargetSize() throws {
        let (cg, _) = makeRichImage(width: 800, height: 600, withAlpha: false)
        let pngSource = ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: false)!
        let engine = CompressionEngine()

        for fmt in [ImageFormat.heic, .avif] {
            let target = 35 * 1024
            let res = try engine.compress(
                data: pngSource,
                options: CompressionOptions(
                    mode: .targetSize,
                    targetBytes: target,
                    formatPolicy: .fixed(fmt),
                    allowResizing: true
                )
            )
            #expect(res.outputFormat == fmt)
            #expect(res.reachedTarget)
            #expect(res.compressedBytes <= target)
            #expect(res.qualityReport.ssim > 0.92)
        }
    }

    @Test("Adaptive resolution scaling kicks in cleanly for aggressive small target sizes")
    func testAdaptiveResizingForTinyTarget() throws {
        let (cg, _) = makeRichImage(width: 1600, height: 1200, withAlpha: false)
        let original = ImageIOEncoder.encode(cgImage: cg, format: .jpeg, quality: 0.96, hasEffectiveAlpha: false)!

        let target = 18 * 1024 // Very tight 18 KB target for 1600x1200 photo
        let engine = CompressionEngine()
        let result = try engine.compress(
            data: original,
            options: CompressionOptions(
                mode: .targetSize,
                targetBytes: target,
                formatPolicy: .fixed(.jpeg),
                allowResizing: true
            )
        )

        #expect(result.reachedTarget)
        #expect(result.compressedBytes <= target)
        #expect(result.isResized)
        #expect(result.outputWidth < 1600)
        // Aspect ratio preserved (4:3)
        let origAspect = 1600.0 / 1200.0
        let outAspect = Double(result.outputWidth) / Double(result.outputHeight)
        #expect(abs(origAspect - outAspect) < 0.05)
    }

    @Test("SmartAuto format policy chooses highest fidelity within tight target")
    func testSmartAutoPolicy() throws {
        let (cg, _) = makeRichImage(width: 900, height: 600, withAlpha: false)
        let originalPNG = ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: false)!

        let target = 40 * 1024
        let engine = CompressionEngine()
        let result = try engine.compress(
            data: originalPNG,
            options: CompressionOptions(
                mode: .targetSize,
                targetBytes: target,
                formatPolicy: .smartAuto,
                allowResizing: true
            )
        )

        #expect(result.reachedTarget)
        #expect(result.compressedBytes <= target)
        #expect(result.qualityReport.ssim > 0.94)
    }

    @Test("When original is already under target, keeps 100% lossless quality")
    func testOriginalAlreadyUnderTarget() throws {
        let png = makeUIGraphic(width: 256, height: 256)
        let engine = CompressionEngine()
        let result = try engine.compress(
            data: png,
            options: CompressionOptions(
                mode: .targetSize,
                targetBytes: 500 * 1024,
                formatPolicy: .keepOriginal
            )
        )

        #expect(result.reachedTarget)
        #expect(result.qualityReport.isPixelLossless)
        #expect(result.compressedBytes <= result.originalBytes)
    }
    @Test("Target budgets are honored down to 512 B and invalid numeric conversions do not trap")
    func testNumericBounds() throws {
        #expect(throws: ByteSizeParseError.self) { try ByteSizeParser.parse("99999999999999999999GB") }
        #expect(JSONValue.double(1e40).intValue == nil)
        #expect(RecipeParam.double(1e40).intValue == nil)
        let loaded = try ImageLoader.load(data: makeUIGraphic(width: 120, height: 100))
        let engine = CompressionEngine()
        let result = try engine.compress(loaded: loaded, options: .init(targetBytes: 512))
        #expect(result.targetBytes == 512)
        #expect(result.reachedTarget == (result.compressedBytes <= 512))
        #expect(throws: CompressionError.self) {
            try engine.compress(loaded: loaded, options: .init(targetBytes: 511))
        }
        #expect(throws: ImageOperationError.self) {
            try ImageOperationsEngine().resize(loaded: loaded, options: .init(mode: .maxLongEdge(Int.max)))
        }
    }

    @Test("Strict lossless refuses lossy conversion or resizing before writing")
    func testLosslessContract() throws {
        let loaded = try ImageLoader.load(data: makeUIGraphic(width: 120, height: 100))
        let engine = CompressionEngine()
        for options in [
            CompressionOptions(mode: .losslessOnly, formatPolicy: .fixed(.jpeg)),
            CompressionOptions(mode: .losslessOnly, maxLongEdge: 60)
        ] {
            #expect(throws: CompressionError.self) { try engine.compress(loaded: loaded, options: options) }
        }
        let converted = try engine.compress(loaded: loaded, options: .init(formatPolicy: .fixed(.jpeg)))
        #expect(!converted.qualityReport.isPixelLossless)
        #expect(converted.note == nil)
    }

    @Test("Concurrent outputs sharing a basename never replace each other or an existing file")
    func testDuplicateBatchNames() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let inputs = try (1...4).map { n -> String in
            let folder = root.appendingPathComponent(String(n))
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("same.png")
            try makeUIGraphic(width: 100 + 2 * n, height: 96).write(to: url)
            return url.path
        }
        let existing = root.appendingPathComponent("same_resized.png")
        let marker = Data("existing".utf8)
        try marker.write(to: existing)
        let report = try await ImageProcessingService().resizeBatch(
            inputPaths: inputs, outputDir: root.path, maxConcurrency: 4, options: .init(mode: .percentage(0.5))
        )
        #expect(report.succeededCount == 4)
        #expect(Set(report.results.map(\.outputPath)).count == 4)
        #expect(try Data(contentsOf: existing) == marker)
        for row in report.results {
            let info = try ImageProcessingService().inspectFile(at: row.outputPath)
            #expect(info.width == row.originalWidth / 2)
        }
    }

    @Test("Lossless JPEG optimization keeps copyright unless strip_all is requested")
    func testRights() throws {
        let original = makeRichImage(width: 80, height: 80).cgImage
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data, ImageFormat.jpeg.uti as CFString, 1, nil))
        let properties = [kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFCopyright: "Cobaltype test rights"]]
        CGImageDestinationAddImage(dest, original, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        let loaded = try ImageLoader.load(data: data as Data)
        #expect(loaded.info.hasProvenanceMetadata)
        let engine = CompressionEngine()
        let kept = try engine.compress(loaded: loaded, options: .init(mode: .losslessOnly))
        #expect(try ImageLoader.load(data: kept.outputData).info.hasProvenanceMetadata)
        let stripped = try engine.compress(loaded: loaded, options: .init(mode: .losslessOnly, metadataPolicy: .stripAll))
        #expect(try !ImageLoader.load(data: stripped.outputData).info.hasProvenanceMetadata)
    }
}
