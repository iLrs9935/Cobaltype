import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CobaltypeCore
@testable import CobaltypeMCP

@Suite("Cobaltype Service, Operations & MCP Protocol Tests")
struct MCPAndServiceTests {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CobaltypeTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func writeSampleJPEG(to url: URL, width: Int = 800, height: Int = 600) throws {
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            let fy = Double(y) / Double(max(1, height - 1))
            for x in 0..<width {
                let fx = Double(x) / Double(max(1, width - 1))
                let wave = sin(fx * 22.0) * cos(fy * 16.0) * 40.0
                let i = (y * width + x) * 4
                rgba[i] = UInt8(max(0, min(255, Int((fx * 200.0 + wave + 25.0).rounded()))))
                rgba[i + 1] = UInt8(max(0, min(255, Int((fy * 180.0 - wave * 0.5 + 30.0).rounded()))))
                rgba[i + 2] = UInt8(max(0, min(255, Int(((1.0 - fx * 0.6) * 190.0 + wave * 0.4).rounded()))))
                rgba[i + 3] = 255
            }
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let cg = ImageLoader.makeCGImage(rgbaPixels: rgba, width: width, height: height, colorSpace: cs, hasAlpha: false)!
        let data = ImageIOEncoder.encode(cgImage: cg, format: .jpeg, quality: 0.98, hasEffectiveAlpha: false)!
        try data.write(to: url)
    }

    private func writeSamplePNG(to url: URL, width: Int = 400, height: Int = 400) throws {
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                let inCircle = ((x - width / 2) * (x - width / 2) + (y - height / 2) * (y - height / 2)) < (width * width / 6)
                rgba[i] = inCircle ? 42 : 0
                rgba[i + 1] = inCircle ? 148 : 0
                rgba[i + 2] = inCircle ? 235 : 0
                rgba[i + 3] = inCircle ? 255 : 0
            }
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let cg = ImageLoader.makeCGImage(rgbaPixels: rgba, width: width, height: height, colorSpace: cs, hasAlpha: true)!
        let data = ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: true)!
        try data.write(to: url)
    }

    /// 4-quadrant asymmetric marker PNG (TL=Red, TR=Green, BL=Blue, BR=Yellow) for exact rotate/flip/crop verification.
    private func makeQuadrantPNG(width: Int = 200, height: Int = 100) -> Data {
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                let left = x < width / 2
                let top = y < height / 2
                if top && left {
                    rgba[i] = 255; rgba[i + 1] = 0; rgba[i + 2] = 0; rgba[i + 3] = 255 // Red TL
                } else if top && !left {
                    rgba[i] = 0; rgba[i + 1] = 255; rgba[i + 2] = 0; rgba[i + 3] = 255 // Green TR
                } else if !top && left {
                    rgba[i] = 0; rgba[i + 1] = 0; rgba[i + 2] = 255; rgba[i + 3] = 255 // Blue BL
                } else {
                    rgba[i] = 255; rgba[i + 1] = 255; rgba[i + 2] = 0; rgba[i + 3] = 255 // Yellow BR
                }
            }
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let cg = ImageLoader.makeCGImage(rgbaPixels: rgba, width: width, height: height, colorSpace: cs, hasAlpha: false)!
        return ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: false)!
    }

    private func sendRPC(_ server: CobaltypeMCPServer, _ object: [String: JSONValue]) async throws -> JSONValue? {
        let data = try JSONValue.object(object).toCompactData()
        guard let respData = await server.handleRawMessage(data) else { return nil }
        return try JSONDecoder().decode(JSONValue.self, from: respData)
    }

    // MARK: - ByteSizeParser & RGB8Color

    @Test("ByteSizeParser parses KB, MB, B, and rejects invalid inputs")
    func testByteSizeParser() throws {
        #expect(try ByteSizeParser.parse("500KB") == 500 * 1024)
        #expect(try ByteSizeParser.parse("500 kb") == 500 * 1024)
        #expect(try ByteSizeParser.parse("200K") == 200 * 1024)
        #expect(try ByteSizeParser.parse("1.5MB") == Int(1.5 * 1024 * 1024))
        #expect(try ByteSizeParser.parse("2m") == 2 * 1024 * 1024)
        #expect(try ByteSizeParser.parse("512000B") == 512_000)
        #expect(try ByteSizeParser.parse("512000") == 512_000)

        #expect(throws: ByteSizeParseError.self) { _ = try ByteSizeParser.parse("") }
        #expect(throws: ByteSizeParseError.self) { _ = try ByteSizeParser.parse("0KB") }
        #expect(throws: ByteSizeParseError.self) { _ = try ByteSizeParser.parse("-100KB") }
        #expect(throws: ByteSizeParseError.self) { _ = try ByteSizeParser.parse("500XYZ") }

        #expect(RGB8Color.parse("#FF00AA") == RGB8Color(r: 255, g: 0, b: 170))
        #expect(RGB8Color.parse("#0F8") == RGB8Color(r: 0, g: 255, b: 136))
        #expect(RGB8Color.parse("white") == .white)
        #expect(RGB8Color.parse("invalid") == nil)
    }

    // MARK: - Core Operations: Resize, Convert, Transform

    @Test("ImageOperationsEngine resize supports percentage, fit, fill center-crop, and preventUpscaling")
    func testResizeModes() throws {
        let pngData = makeQuadrantPNG(width: 400, height: 200)
        let loaded = try ImageLoader.load(data: pngData)
        let ops = ImageOperationsEngine()

        // 50% scale -> 200x100
        let pct = try ops.resize(loaded: loaded, options: ResizeOptions(mode: .percentage(0.5)))
        #expect(pct.outputWidth == 200 && pct.outputHeight == 100)

        // fit inside 100x100 -> 100x50
        let fit = try ops.resize(loaded: loaded, options: ResizeOptions(mode: .dimensions(width: 100, height: 100, fit: .fit)))
        #expect(fit.outputWidth == 100 && fit.outputHeight == 50)

        // fill 100x100 -> exact 100x100 center crop
        let fill = try ops.resize(loaded: loaded, options: ResizeOptions(mode: .dimensions(width: 100, height: 100, fit: .fill)))
        #expect(fill.outputWidth == 100 && fill.outputHeight == 100)

        // preventUpscaling keeps 400x200 when maxLongEdge=1000
        let noUp = try ops.resize(loaded: loaded, options: ResizeOptions(mode: .maxLongEdge(1000), preventUpscaling: true))
        #expect(noUp.outputWidth == 400 && noUp.outputHeight == 200)
    }

    @Test("ImageOperationsEngine convert supports PNG/JPEG/HEIC/AVIF/TIFF/BMP and alpha background fill")
    func testFormatConversionAndAlphaFlatten() throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let pngURL = tempDir.appendingPathComponent("alpha.png")
        try writeSamplePNG(to: pngURL, width: 200, height: 200)
        let loaded = try ImageLoader.load(data: try Data(contentsOf: pngURL))
        let ops = ImageOperationsEngine()

        // Transparent PNG -> JPEG with black background -> corner pixel (0,0) becomes near-black (0,0,0)
        let toJPEG = try ops.convert(
            loaded: loaded,
            options: ConvertOptions(targetFormat: .jpeg, quality: 0.95, backgroundColor: .black)
        )
        #expect(toJPEG.outputFormat == .jpeg)
        let decodedJPEG = try ImageLoader.load(data: toJPEG.outputData)
        #expect(decodedJPEG.rgbaPixels[0] < 10 && decodedJPEG.rgbaPixels[1] < 10 && decodedJPEG.rgbaPixels[2] < 10)

        // Transparent PNG -> HEIC preserves transparency
        let toHEIC = try ops.convert(loaded: loaded, options: ConvertOptions(targetFormat: .heic, quality: 0.90))
        #expect(toHEIC.outputFormat == .heic)
        let decodedHEIC = try ImageLoader.load(data: toHEIC.outputData)
        #expect(decodedHEIC.info.hasEffectiveAlpha)

        // TIFF & BMP conversion work natively
        for fmt in [ImageFormat.tiff, .bmp] {
            let conv = try ops.convert(loaded: loaded, options: ConvertOptions(targetFormat: fmt))
            #expect(conv.outputFormat == fmt)
            let check = try ImageLoader.load(data: conv.outputData)
            #expect(check.info.width == 200 && check.info.height == 200)
        }
    }

    @Test("ImageOperationsEngine transform performs exact pixel rotation, flipping, and cropping")
    func testExactRotateFlipCrop() throws {
        let loaded = try ImageLoader.load(data: makeQuadrantPNG(width: 200, height: 100))
        let ops = ImageOperationsEngine()

        // Rotate 90° CW: 200x100 -> 100x200; original TL Red moves to TR!
        let rot90 = try ops.transform(loaded: loaded, options: TransformOptions(rotation: .deg90))
        #expect(rot90.outputWidth == 100 && rot90.outputHeight == 200)
        let decRot90 = try ImageLoader.load(data: rot90.outputData)
        // Top-right pixel (x=90, y=10) must be exact Red (255, 0, 0)
        let trIdx = (10 * 100 + 90) * 4
        #expect(decRot90.rgbaPixels[trIdx] == 255 && decRot90.rgbaPixels[trIdx + 1] == 0 && decRot90.rgbaPixels[trIdx + 2] == 0)

        // Horizontal flip: original TL Red moves to TR (x=190, y=10)
        let flipH = try ops.transform(loaded: loaded, options: TransformOptions(flipHorizontal: true))
        let decFlipH = try ImageLoader.load(data: flipH.outputData)
        let flipTR = (10 * 200 + 190) * 4
        #expect(decFlipH.rgbaPixels[flipTR] == 255 && decFlipH.rgbaPixels[flipTR + 1] == 0 && decFlipH.rgbaPixels[flipTR + 2] == 0)

        // Explicit pixel crop: crop bottom-right Yellow quadrant (x=100, y=50, w=100, h=50)
        let cropped = try ops.transform(
            loaded: loaded,
            options: TransformOptions(cropRect: PixelCropRect(x: 100, y: 50, width: 100, height: 50))
        )
        #expect(cropped.outputWidth == 100 && cropped.outputHeight == 50)
        let decCrop = try ImageLoader.load(data: cropped.outputData)
        #expect(decCrop.rgbaPixels[0] == 255 && decCrop.rgbaPixels[1] == 255 && decCrop.rgbaPixels[2] == 0)

        // Centered 1:1 aspect crop on 200x100 -> 100x100
        let square = try ops.transform(loaded: loaded, options: TransformOptions(centeredAspectRatio: 1.0))
        #expect(square.outputWidth == 100 && square.outputHeight == 100)
    }

    // MARK: - MCP Protocol Lifecycle & All 8 Tools

    @Test("MCP initialize, notifications, ping, and tools/list expose all 18 tools")
    func testMCPLifecycle() async throws {
        let server = CobaltypeMCPServer()

        let initResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(1),
            "method": .string("initialize"),
            "params": .object([
                "protocolVersion": .string("2025-03-26"),
                "clientInfo": .object(["name": .string("test-client"), "version": .string("1.0")])
            ])
        ])
        #expect(initResp?["id"] == .int(1))
        #expect(initResp?["result"]?["protocolVersion"] == .string("2025-03-26"))
        #expect(initResp?["result"]?["serverInfo"]?["name"] == .string("cobaltype-mcp"))

        let notifResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "method": .string("notifications/initialized")
        ])
        #expect(notifResp == nil)

        let pingResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .string("ping-1"),
            "method": .string("ping")
        ])
        #expect(pingResp?["id"] == .string("ping-1"))
        #expect(pingResp?["result"] == .object([:]))

        let listResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(2),
            "method": .string("tools/list")
        ])
        let tools = listResp?["result"]?["tools"]?.arrayValue ?? []
        let names = Set(tools.compactMap { $0["name"]?.stringValue })
        #expect(names == [
            "inspect_image",
            "compress_image",
            "compress_batch",
            "resize_image",
            "convert_image",
            "transform_image",
            "batch_process",
            "list_supported_formats",
            "redact_image",
            "cutout_subject",
            "render_studio_asset",
            "smart_crop_image",
            "export_platform_pack",
            "optimize_image",
            "audit_quality",
            "audit_provenance",
            "inspect_or_extract_animation",
            "run_pipeline"
        ])

        let errResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(3),
            "method": .string("unknown/method")
        ])
        #expect(errResp?["error"]?["code"] == .int(-32601))
    }

    @Test("MCP tools inspect, compress, resize, convert, transform, and batch_process work end-to-end")
    func testMCPAllToolsEndToEnd() async throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let jpgURL = tempDir.appendingPathComponent("sample.jpg")
        let pngURL = tempDir.appendingPathComponent("icon.png")
        try writeSampleJPEG(to: jpgURL, width: 900, height: 600)
        try writeSamplePNG(to: pngURL, width: 320, height: 320)

        let server = CobaltypeMCPServer()

        // 1. inspect_image
        let inspectResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(10),
            "method": .string("tools/call"),
            "params": .object([
                "name": .string("inspect_image"),
                "arguments": .object(["path": .string(pngURL.path)])
            ])
        ])
        #expect(inspectResp?["result"]?["isError"] == .bool(false))
        let inspectReport = try JSONDecoder().decode(
            ImageInspectReport.self,
            from: Data((inspectResp?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue ?? "").utf8)
        )
        #expect(inspectReport.format == "png" && inspectReport.width == 320 && inspectReport.hasEffectiveAlpha)

        // 2. compress_image
        let outJPG = tempDir.appendingPathComponent("sample_out.jpg")
        let compResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(11),
            "method": .string("tools/call"),
            "params": .object([
                "name": .string("compress_image"),
                "arguments": .object([
                    "input_path": .string(jpgURL.path),
                    "output_path": .string(outJPG.path),
                    "target_size": .string("35KB")
                ])
            ])
        ])
        let compReport = try JSONDecoder().decode(
            FileCompressionReport.self,
            from: Data((compResp?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue ?? "").utf8)
        )
        #expect(compReport.reachedTarget && compReport.compressedBytes <= 35 * 1024)

        // 3. resize_image
        let resizedURL = tempDir.appendingPathComponent("resized.jpg")
        let resizeResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(12),
            "method": .string("tools/call"),
            "params": .object([
                "name": .string("resize_image"),
                "arguments": .object([
                    "input_path": .string(jpgURL.path),
                    "output_path": .string(resizedURL.path),
                    "width": .int(450),
                    "height": .int(450),
                    "fit": .string("fill")
                ])
            ])
        ])
        let resizeReport = try JSONDecoder().decode(
            OperationFileReport.self,
            from: Data((resizeResp?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue ?? "").utf8)
        )
        #expect(resizeReport.outputWidth == 450 && resizeReport.outputHeight == 450)
        #expect(FileManager.default.fileExists(atPath: resizedURL.path))

        // 4. convert_image (PNG -> HEIC)
        let heicURL = tempDir.appendingPathComponent("icon.heic")
        let convResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(13),
            "method": .string("tools/call"),
            "params": .object([
                "name": .string("convert_image"),
                "arguments": .object([
                    "input_path": .string(pngURL.path),
                    "output_path": .string(heicURL.path),
                    "target_format": .string("heic"),
                    "quality": .double(0.88)
                ])
            ])
        ])
        let convReport = try JSONDecoder().decode(
            OperationFileReport.self,
            from: Data((convResp?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue ?? "").utf8)
        )
        #expect(convReport.outputFormat == "heic" && FileManager.default.fileExists(atPath: heicURL.path))

        // 5. transform_image (rotate 90 + centered 1:1 crop)
        let transURL = tempDir.appendingPathComponent("transformed.jpg")
        let transResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(14),
            "method": .string("tools/call"),
            "params": .object([
                "name": .string("transform_image"),
                "arguments": .object([
                    "input_path": .string(jpgURL.path),
                    "output_path": .string(transURL.path),
                    "rotate": .int(90),
                    "flip_horizontal": .bool(true),
                    "aspect_ratio": .string("1:1")
                ])
            ])
        ])
        let transReport = try JSONDecoder().decode(
            OperationFileReport.self,
            from: Data((transResp?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue ?? "").utf8)
        )
        #expect(transReport.outputWidth == 600 && transReport.outputHeight == 600)

        // 6. batch_process (batch convert both images to PNG into subdir)
        let batchDir = tempDir.appendingPathComponent("batch_png", isDirectory: true)
        let batchResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(15),
            "method": .string("tools/call"),
            "params": .object([
                "name": .string("batch_process"),
                "arguments": .object([
                    "operation": .string("convert"),
                    "input_paths": .array([.string(jpgURL.path), .string(pngURL.path)]),
                    "output_dir": .string(batchDir.path),
                    "target_format": .string("png")
                ])
            ])
        ])
        let batchReport = try JSONDecoder().decode(
            BatchOperationReport.self,
            from: Data((batchResp?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue ?? "").utf8)
        )
        #expect(batchReport.totalFiles == 2 && batchReport.succeededCount == 2 && batchReport.failedCount == 0)

        // 7. Missing file error returns isError: true
        let missingResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(16),
            "method": .string("tools/call"),
            "params": .object([
                "name": .string("inspect_image"),
                "arguments": .object(["path": .string("/nonexistent/file_xyz.png")])
            ])
        ])
        #expect(missingResp?["result"]?["isError"] == .bool(true))
    }

    @Test("MCP v2.0 workstation tools work end-to-end across redact, studio, smart_crop, pack, optimize, quality, forensics, animation, and pipeline")
    func testMCPWorkstationToolsEndToEnd() async throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let jpgURL = tempDir.appendingPathComponent("scene.jpg")
        try writeSampleJPEG(to: jpgURL, width: 960, height: 640)

        // Create a tiny 3-frame GIF for animation MCP tool test
        let gifURL = tempDir.appendingPathComponent("anim.gif")
        let gifData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(gifData as CFMutableData, UTType.gif.identifier as CFString, 3, nil) else {
            Issue.record("Failed to create GIF destination")
            return
        }
        CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        for i in 0..<3 {
            let ctx = CGContext(data: nil, width: 120, height: 80, bitsPerComponent: 8, bytesPerRow: 120 * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.setFillColor(red: CGFloat(i) * 0.35 + 0.1, green: 0.35, blue: 0.78, alpha: 1.0)
            ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
            CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: 0.12]] as CFDictionary)
        }
        #expect(CGImageDestinationFinalize(dest))
        try (gifData as Data).write(to: gifURL)

        let server = CobaltypeMCPServer()

        func callTool(_ id: Int, name: String, args: [String: JSONValue]) async throws -> (isError: Bool, text: String) {
            let resp = try await sendRPC(server, [
                "jsonrpc": .string("2.0"),
                "id": .int(id),
                "method": .string("tools/call"),
                "params": .object(["name": .string(name), "arguments": .object(args)])
            ])
            let isErr = resp?["result"]?["isError"]?.boolValue ?? true
            let text = resp?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue ?? ""
            return (isErr, text)
        }

        // Check documented read-only aliases against actual disk side effects.
        let noOutput = tempDir.appendingPathComponent("unexpected.jpg")
        for (name, action) in [("redact_image", "scan"), ("cutout_subject", "detect")] {
            let read = try await callTool(90, name: name, args: [
                "input_path": .string(jpgURL.path), "output_path": .string(noOutput.path),
                "action": .string(action)
            ])
            #expect(!read.isError)
            #expect(!FileManager.default.fileExists(atPath: noOutput.path))
        }
        let invalid = try await callTool(91, name: "redact_image", args: [
            "input_path": .string(jpgURL.path), "output_path": .string(noOutput.path),
            "mode": .string("redact"), "action": .string("scan")
        ])
        #expect(invalid.isError)
        #expect(!FileManager.default.fileExists(atPath: noOutput.path))

        // 1. render_studio_asset
        let studioOut = tempDir.appendingPathComponent("studio.png")
        let studioRes = try await callTool(101, name: "render_studio_asset", args: [
            "input_path": .string(jpgURL.path),
            "output_path": .string(studioOut.path),
            "preset": .string("editorial_blue_white"),
            "chrome": .string("macos_window"),
            "title": .string("Cobaltype v2.0")
        ])
        #expect(!studioRes.isError)
        #expect(FileManager.default.fileExists(atPath: studioOut.path))

        // 2. smart_crop_image
        let cropOut = tempDir.appendingPathComponent("smart_crop.jpg")
        let cropRes = try await callTool(102, name: "smart_crop_image", args: [
            "input_path": .string(jpgURL.path),
            "output_path": .string(cropOut.path),
            "aspect_ratio": .string("1:1"),
            "width": .int(512),
            "height": .int(512)
        ])
        #expect(!cropRes.isError && FileManager.default.fileExists(atPath: cropOut.path))

        // 3. export_platform_pack
        let packDir = tempDir.appendingPathComponent("pack_out", isDirectory: true)
        let packRes = try await callTool(103, name: "export_platform_pack", args: [
            "input_path": .string(jpgURL.path),
            "output_dir": .string(packDir.path),
            "presets": .array([.string("x_post_16x9"), .string("og_image")])
        ])
        #expect(!packRes.isError)
        let packReport = try JSONDecoder().decode(PlatformPackReport.self, from: Data(packRes.text.utf8))
        #expect(packReport.succeededCount == 2)

        // 4. optimize_image (feasible & infeasible)
        let optOut = tempDir.appendingPathComponent("opt.jpg")
        let optRes = try await callTool(104, name: "optimize_image", args: [
            "input_path": .string(jpgURL.path),
            "output_path": .string(optOut.path),
            "max_size": .string("45KB"),
            "min_ssim": .double(0.90),
            "allowed_formats": .array([.string("jpeg"), .string("heic")])
        ])
        #expect(!optRes.isError && FileManager.default.fileExists(atPath: optOut.path))

        let infeasibleRes = try await callTool(105, name: "optimize_image", args: [
            "input_path": .string(jpgURL.path),
            "max_bytes": .int(300),
            "min_ssim": .double(0.999),
            "allow_resizing": .bool(false),
            "format": .string("jpeg")
        ])
        #expect(!infeasibleRes.isError)
        #expect(infeasibleRes.text.contains("infeasible"))

        // 5. audit_quality (with heatmap)
        let heatmapOut = tempDir.appendingPathComponent("heatmap.png")
        let qRes = try await callTool(106, name: "audit_quality", args: [
            "reference_path": .string(jpgURL.path),
            "candidate_path": .string(optOut.path),
            "heatmap_output_path": .string(heatmapOut.path),
            "alignment": .string("upscale_candidate")
        ])
        #expect(!qRes.isError && FileManager.default.fileExists(atPath: heatmapOut.path))

        // 6. audit_provenance
        let forenRes = try await callTool(107, name: "audit_provenance", args: [
            "path": .string(jpgURL.path),
            "run_statistical_clues": .bool(true)
        ])
        #expect(!forenRes.isError)
        #expect(forenRes.text.contains("aigc_layer"))
        #expect(forenRes.text.contains("manual_verification_url"))
        #expect(forenRes.text.contains("google_synthid_image"))
        #expect(forenRes.text.contains("unavailable"))

        // 7. redact_image (scan mode)
        let redactRes = try await callTool(108, name: "redact_image", args: [
            "input_path": .string(jpgURL.path),
            "action": .string("scan")
        ])
        #expect(!redactRes.isError)

        // 8. inspect_or_extract_animation (inspect + contact_sheet)
        let animInspect = try await callTool(109, name: "inspect_or_extract_animation", args: [
            "input_path": .string(gifURL.path),
            "action": .string("inspect")
        ])
        #expect(!animInspect.isError && animInspect.text.contains("\"frame_count\""))

        let sheetOut = tempDir.appendingPathComponent("sheet.png")
        let sheetRes = try await callTool(110, name: "inspect_or_extract_animation", args: [
            "input_path": .string(gifURL.path),
            "action": .string("contact_sheet"),
            "output_path": .string(sheetOut.path)
        ])
        #expect(!sheetRes.isError && FileManager.default.fileExists(atPath: sheetOut.path))

        // 9. run_pipeline (dry_run + execute built-in template)
        let dryRes = try await callTool(111, name: "run_pipeline", args: [
            "action": .string("dry_run"),
            "template_id": .string("screenshot_delivery"),
            "input_path": .string(jpgURL.path)
        ])
        #expect(!dryRes.isError && dryRes.text.contains("\"valid\" : true"))

        let pipeOut = tempDir.appendingPathComponent("pipe_out.png")
        let execRes = try await callTool(112, name: "run_pipeline", args: [
            "action": .string("run"),
            "template_id": .string("screenshot_delivery"),
            "input_path": .string(jpgURL.path),
            "output_path": .string(pipeOut.path)
        ])
        #expect(!execRes.isError && FileManager.default.fileExists(atPath: pipeOut.path))
    }

    @Test("4K Display P3 wide-gamut preservation and Core/MCP identical output parity")
    func testLarge4KWideGamutAndCoreMCPParity() async throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Create a real 4K (3840x2160) Display P3 wide-gamut PNG image
        let w = 3840, h = 2160
        let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
        let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: p3, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let grad = CGGradient(
            colorsSpace: p3,
            colors: [
                CGColor(colorSpace: p3, components: [0.06, 0.25, 0.78, 1.0])!,
                CGColor(colorSpace: p3, components: [0.95, 0.97, 1.0, 1.0])!
            ] as CFArray,
            locations: [0.0, 1.0]
        )!
        ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: w, y: h), options: [])
        let cg4K = ctx.makeImage()!
        let p3Data = ImageIOEncoder.encode(cgImage: cg4K, format: .jpeg, quality: 0.90, hasEffectiveAlpha: false)!
        let p3URL = tempDir.appendingPathComponent("wide_4k.jpg")
        try p3Data.write(to: p3URL)

        let loaded4K = try ImageLoader.load(data: p3Data)
        #expect(loaded4K.info.width == 3840 && loaded4K.info.height == 2160)
        #expect(loaded4K.info.isWideGamut)

        // Optimize 4K wide-gamut image under 450KB and verify Display P3 ICC profile is preserved
        let optOut = tempDir.appendingPathComponent("wide_4k_opt.jpg")
        let ws = WorkstationService()
        let directReport = try ws.optimizeFile(
            inputPath: p3URL.path,
            outputPath: optOut.path,
            constraints: OptimizationConstraints(maxBytes: 450 * 1024, allowedFormats: [.jpeg], allowResizing: false)
        )
        #expect(directReport.status == .feasible)
        let optLoaded = try ImageLoader.load(data: try Data(contentsOf: optOut))
        let qAudit = try QualityLab.compare(reference: loaded4K, candidate: optLoaded, alignment: .strictExactOnly)
        #expect(!qAudit.wideGamutLost)
        #expect(qAudit.ssim >= 0.97)

        // Core vs MCP parity check: render_studio_asset on identical inputs produces identical dimensions & bytes
        let smallURL = tempDir.appendingPathComponent("parity_src.jpg")
        try writeSampleJPEG(to: smallURL, width: 640, height: 420)
        let directStudio = tempDir.appendingPathComponent("direct_studio.png")
        let mcpStudio = tempDir.appendingPathComponent("mcp_studio.png")

        let tpl = StudioTemplate(backdrop: .editorialBlueWhite, chromeStyle: .macOSWindow, padding: 48, title: "Parity Check")
        _ = try ws.renderStudioFile(inputPath: smallURL.path, outputPath: directStudio.path, template: tpl)

        let server = CobaltypeMCPServer()
        let mcpResp = try await sendRPC(server, [
            "jsonrpc": .string("2.0"),
            "id": .int(201),
            "method": .string("tools/call"),
            "params": .object([
                "name": .string("render_studio_asset"),
                "arguments": .object([
                    "input_path": .string(smallURL.path),
                    "output_path": .string(mcpStudio.path),
                    "preset": .string("editorial_blue_white"),
                    "chrome": .string("macos_window"),
                    "padding": .int(48),
                    "title": .string("Parity Check")
                ])
            ])
        ])
        #expect(mcpResp?["result"]?["isError"] == .bool(false))
        let directBytes = try Data(contentsOf: directStudio)
        let mcpBytes = try Data(contentsOf: mcpStudio)
        #expect(directBytes == mcpBytes)
    }
}
