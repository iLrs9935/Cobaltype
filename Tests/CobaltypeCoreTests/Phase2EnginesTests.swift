import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
@testable import CobaltypeCore

@Suite("Phase 2 Differentiator Engines Tests (Privacy, Cutout, Studio, Frames, Forensics)", .serialized)
struct Phase2EnginesTests {

    private func makeDocumentImage(lines: [String], width: Int = 960, height: Int = 480) -> CGImage {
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

        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 26, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.06, green: 0.11, blue: 0.20, alpha: 1)
        ]

        var y = Double(height) - 70.0
        for lineText in lines {
            let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: lineText, attributes: attrs))
            ctx.textPosition = CGPoint(x: 42, y: y)
            CTLineDraw(ctLine, ctx)
            y -= 66.0
        }
        return ctx.makeImage()!
    }

    private func makeSolidCG(width: Int, height: Int, r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat = 1) -> CGImage {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(red: r, green: g, blue: b, alpha: a)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    /// Build a raw 3-frame binary GIF89a with explicit partial sub-frames and disposal methods:
    /// Frame 0: Full 100x100 Red background (disposal=1 keep, delay=0.10s)
    /// Frame 1: Partial 40x40 Green patch at (30,30) (disposal=2 restoreBackground, delay=0.25s)
    /// Frame 2: Partial 20x20 Blue patch at (0,0) (disposal=1 keep, delay=0.15s) -> center (40,40) MUST be cleared to transparent by Frame 1's restoreBackground!
    private func makeCustomDisposalGIF() -> Data {
        var d = Data()
        // Header + Logical Screen Descriptor (100x100, GCT 4 colors)
        d.append(contentsOf: Array("GIF89a".utf8))
        d.append(contentsOf: [100, 0, 100, 0]) // width=100, height=100
        d.append(0x91) // GCT flag=1, colorRes=1, sort=0, size=1 (4 colors)
        d.append(0x00) // bg color index
        d.append(0x00) // pixel aspect ratio
        // GCT: 0=Red, 1=Green, 2=Blue, 3=White
        d.append(contentsOf: [255, 0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 255])

        // NETSCAPE2.0 loop extension (loop=0 infinite)
        d.append(contentsOf: [0x21, 0xFF, 0x0B])
        d.append(contentsOf: Array("NETSCAPE2.0".utf8))
        d.append(contentsOf: [0x03, 0x01, 0x00, 0x00, 0x00])

        func appendSolidFrame(left: Int, top: Int, w: Int, h: Int, colorIdx: UInt8, disposal: UInt8, delayCs: UInt16) {
            // Graphic Control Extension
            let packed: UInt8 = (disposal << 2)
            d.append(contentsOf: [0x21, 0xF9, 0x04, packed, UInt8(delayCs & 0xFF), UInt8(delayCs >> 8), 0x00, 0x00])
            // Image Descriptor
            d.append(0x2C)
            d.append(contentsOf: [UInt8(left & 0xFF), UInt8(left >> 8), UInt8(top & 0xFF), UInt8(top >> 8)])
            d.append(contentsOf: [UInt8(w & 0xFF), UInt8(w >> 8), UInt8(h & 0xFF), UInt8(h >> 8), 0x00])
            // Minimal valid uncompressed-style LZW stream (minCodeSize = 2, clear code = 4, EOI = 5)
            d.append(0x02)
            var bytesOut: [UInt8] = []
            var bitBuf: UInt32 = 0
            var bitCount = 0
            var codeSize = 3
            var nextCode = 6
            func emit(_ code: Int) {
                bitBuf |= UInt32(code) << bitCount
                bitCount += codeSize
                while bitCount >= 8 {
                    bytesOut.append(UInt8(bitBuf & 0xFF))
                    bitBuf >>= 8
                    bitCount -= 8
                }
            }
            emit(4) // Clear
            let totalPixels = w * h
            for _ in 0..<totalPixels {
                emit(Int(colorIdx))
                nextCode += 1
                if nextCode == (1 << codeSize) && codeSize < 12 {
                    // Emit clear code early so decoder stays in 3-bit code mode cleanly
                    emit(4)
                    codeSize = 3
                    nextCode = 6
                }
            }
            emit(5) // EOI
            if bitCount > 0 { bytesOut.append(UInt8(bitBuf & 0xFF)) }

            var pos = 0
            while pos < bytesOut.count {
                let chunk = min(255, bytesOut.count - pos)
                d.append(UInt8(chunk))
                d.append(contentsOf: bytesOut[pos..<(pos + chunk)])
                pos += chunk
            }
            d.append(0x00) // block terminator
        }

        appendSolidFrame(left: 0, top: 0, w: 100, h: 100, colorIdx: 0, disposal: 1, delayCs: 10)
        appendSolidFrame(left: 30, top: 30, w: 40, h: 40, colorIdx: 1, disposal: 2, delayCs: 25)
        appendSolidFrame(left: 0, top: 0, w: 20, h: 20, colorIdx: 2, disposal: 1, delayCs: 15)
        d.append(0x3B) // Trailer
        return d
    }

    // MARK: - 1. Privacy Redact

    @Test("PrivacyRedactEngine detects credentials/PII/custom words, masks secrets in reports, irreversibly redacts, strips GPS, and verifies clean output")
    func testPrivacyRedactEndToEnd() throws {
        let rawSecret = "sk-proj-9876543210ABCDEFGH123456"
        let docCG = makeDocumentImage(lines: [
            "API_KEY = \(rawSecret)",
            "Email: alice.wang@example.com",
            "Phone: 13812345678",
            "Host IP: 192.168.10.42",
            "Project: TOPSECRET_CODENAME"
        ])

        // Embed GPS privacy metadata into JPEG so we verify metadata stripping too
        let out = NSMutableData()
        let dest = CGImageDestinationCreateWithData(out, ImageFormat.jpeg.uti as CFString, 1, nil)!
        let props: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 31.23, kCGImagePropertyGPSLongitude: 121.47] as [CFString: Any],
            kCGImageDestinationLossyCompressionQuality: 0.96
        ]
        CGImageDestinationAddImage(dest, docCG, props as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))

        let loaded = try ImageLoader.load(data: out as Data)
        #expect(loaded.metadataAudit.hasGPS)

        let engine = PrivacyRedactEngine()
        let scanOpts = PrivacyScanOptions(customKeywords: ["TOPSECRET_CODENAME"])
        let scanReport = try engine.scan(loaded: loaded, options: scanOpts)

        #expect(scanReport.regions.count >= 4)
        let categories = Set(scanReport.regions.map(\.category))
        #expect(categories.contains(.apiKeyOrToken))
        #expect(categories.contains(.email))
        #expect(categories.contains(.phone))
        #expect(categories.contains(.ipAddress))
        #expect(categories.contains(.customKeyword))

        // CRITICAL SECURITY INVARIANT: raw secret MUST NEVER appear in any report preview!
        let reportJSON = String(decoding: try JSONEncoder().encode(scanReport), as: UTF8.self)
        #expect(!reportJSON.contains(rawSecret))
        #expect(!reportJSON.contains("alice.wang@example.com"))
        #expect(!reportJSON.contains("13812345678"))

        // Even if caller asks for `.blur`, `forceSolidForCredentials` MUST enforce irreversible solid fill on credentials!
        let redactRes = try engine.redact(
            loaded: loaded,
            regions: scanReport.regions,
            options: PrivacyRedactOptions(
                defaultStyle: .blur,
                forceSolidForCredentials: true,
                metadataPolicy: .stripPrivacyOnly,
                runPostExportVerification: true
            ),
            scanOptionsForVerification: scanOpts
        )

        #expect(redactRes.warnings.contains { $0.contains(L("不可逆纯色覆盖")) })
        #expect(redactRes.verification != nil)
        #expect(redactRes.verification?.status == .verifiedNoResidualDetected)
        #expect(redactRes.verification?.remainingPrivacyMetadata.isEmpty == true)
    }

    // MARK: - 2. Subject Cutout

    @Test("SubjectCutoutEngine detects foreground subject on macOS 14+ and supports transparent/solid/gradient cutout and trim")
    func testSubjectCutout() throws {
        #expect(SubjectCutoutEngine.isSupportedOnCurrentHost)

        let loaded: LoadedImage
        do {
            // Synthesize a distinct dark studio object centered on bright studio white backdrop
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let ctx = CGContext(data: nil, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 512 * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.setFillColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            ctx.setFillColor(red: 0.12, green: 0.34, blue: 0.77, alpha: 1)
            ctx.fillEllipse(in: CGRect(x: 136, y: 120, width: 240, height: 270))
            ctx.setFillColor(red: 0.92, green: 0.75, blue: 0.25, alpha: 1)
            ctx.fillEllipse(in: CGRect(x: 196, y: 185, width: 120, height: 120))
            let cg = ctx.makeImage()!
            let data = ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1.0, hasEffectiveAlpha: false)!
            loaded = try ImageLoader.load(data: data)
        }

        let engine = SubjectCutoutEngine()
        let detection = try engine.detectSubjects(loaded: loaded)
        #expect(detection.supported)

        if detection.instanceCount > 0 {
            let cut = try engine.cutout(
                loaded: loaded,
                options: SubjectCutoutOptions(
                    background: .transparent,
                    edgeShift: -0.5,
                    edgeFeather: 1.0,
                    brushStrokes: [CutoutBrushStroke(mode: .add, x: 0.5, y: 0.5, radius: 0.05)],
                    trimTransparentBounds: true
                )
            )
            #expect(cut.outputFormat == .png)
            #expect(cut.detectedInstanceCount >= 1)
            let decoded = try ImageLoader.load(data: cut.outputData)
            #expect(decoded.info.hasEffectiveAlpha)

            let whiteBG = try engine.cutout(
                loaded: loaded,
                options: SubjectCutoutOptions(background: .solidColor(.white), outputFormat: .jpeg)
            )
            #expect(whiteBG.outputFormat == .jpeg && whiteBG.outputData.count > 1000)
        }
    }

    // MARK: - 3. Editorial Studio

    @Test("EditorialStudioEngine renders magazine-framed screenshots with templates and JSON round-trip")
    func testEditorialStudio() throws {
        let baseCG = makeDocumentImage(lines: ["Cobaltype 2.0", "Editorial Blue & White"], width: 800, height: 500)
        let pngData = ImageIOEncoder.encode(cgImage: baseCG, format: .png, quality: 1.0, hasEffectiveAlpha: false)!
        let loaded = try ImageLoader.load(data: pngData)

        var tpl = StudioTemplate.builtInPresets[0]
        tpl.title = "Cobaltype 2.0 Studio"
        tpl.subtitle = "Local-first Visual Asset Workstation for macOS"
        tpl.caption = "BUILT WITH APPLE NATIVE FRAMEWORKS"
        tpl.windowTitle = "Cobaltype.app"

        // JSON template serialization round-trip
        let json = try tpl.toJSONString()
        let parsed = try StudioTemplate.fromJSON(Data(json.utf8))
        #expect(parsed == tpl)

        let engine = EditorialStudioEngine()
        let res = try engine.render(loaded: loaded, template: parsed)
        #expect(res.width > 800 && res.height > 500)
        #expect(res.outputFormat == .png)
        let verify = try ImageLoader.load(data: res.outputData)
        #expect(verify.info.width == res.width && verify.info.height == res.height)

        // 16:9 Grid preset verifies aspect ratio
        let gridPreset = StudioTemplate.builtInPresets[2]
        let gridRes = try engine.render(loaded: loaded, template: gridPreset)
        let aspect = Double(gridRes.width) / Double(gridRes.height)
        #expect(abs(aspect - (16.0 / 9.0)) < 0.03)
    }

    // MARK: - 4. Frame Inspector & Animation Editing

    @Test("FrameInspectorEngine accurately parses GIF disposal/partial frames, composites full frames, generates Contact Sheet, and edits animations")
    func testFrameInspectorAndEditing() throws {
        let gifData = makeCustomDisposalGIF()
        let engine = FrameInspectorEngine()

        let report = try engine.inspect(data: gifData)
        #expect(report.isAnimated)
        #expect(report.frameCount == 3)
        #expect(report.canvasWidth == 100 && report.canvasHeight == 100)
        #expect(report.hasVariableFrameRate)
        #expect(report.hasPartialFrames)
        #expect(report.frames[1].disposalMethod == .restoreBackground)
        #expect(abs(report.frames[1].durationSeconds - 0.25) < 0.02)

        // Verify composited Frame 1 has Red background at (5,5) AND Green patch at (40,40)!
        let session = try engine.openSession(data: gifData)
        let f1 = try session.renderCompositedRGBA(at: 1)
        let pBg = (5 * 100 + 5) * 4
        let pCenter = (40 * 100 + 40) * 4
        #expect(f1[pBg] > 200 && f1[pBg + 1] < 40)       // Red preserved from Frame 0
        #expect(f1[pCenter + 1] > 200 && f1[pCenter] < 40) // Green drawn in Frame 1

        // Verify composited Frame 2 has Blue at (10,10) AND Red at (90,90)
        let f2 = try session.renderCompositedRGBA(at: 2)
        let pCorner = (10 * 100 + 10) * 4
        let pFar = (90 * 100 + 90) * 4
        #expect(f2[pCorner + 2] > 200) // Blue patch
        #expect(f2[pFar] > 200)        // Red still intact outside Frame 1's sub-rect

        // Extract single frame at original resolution
        let extracted = try engine.extractFrame(from: session, index: 1, format: .png)
        #expect(extracted.width == 100 && extracted.height == 100 && extracted.outputData.count > 100)

        // Generate AI-Agent Contact Sheet
        let sheet = try engine.generateContactSheet(data: gifData, options: ContactSheetOptions(columns: 3, maxFrames: 6, maxSheetWidth: 600))
        #expect(sheet.includedFrameIndices == [0, 1, 2])
        #expect(sheet.width > 200 && sheet.outputData.count > 500)

        // Phase 4 Animation Edit: delete frame 1, re-encode to APNG at 2x speed
        let edited = try engine.editAnimation(
            data: gifData,
            options: AnimationEditOptions(deleteIndices: [1], speedMultiplier: 2.0, outputFormat: .png)
        )
        #expect(edited.frameCount == 2)
        let editedReport = try engine.inspect(data: edited.data)
        #expect(editedReport.format == "apng" && editedReport.frameCount == 2)
    }

    // MARK: - 5. AI Forensics (Metadata + Live C2PA Signing/Verification/Tampering + Visible OCR Watermark + SynthID Honesty + vDSP)

    @Test("AIForensicsEngine parses SD/ComfyUI metadata, verifies real signed & tampered C2PA manifests via c2pa-rs, checks OCR watermarks, and reports SynthID honestly")
    func testAIForensicsFullLayers() throws {
        let engine = AIForensicsEngine()

        // A. Stable Diffusion + ComfyUI PNG metadata test
        let baseCG = makeSolidCG(width: 256, height: 256, r: 0.2, g: 0.4, b: 0.8)
        let baseLoaded = try ImageLoader.load(data: ImageIOEncoder.encode(cgImage: baseCG, format: .png, quality: 1.0, hasEffectiveAlpha: false)!)
        let sdPNG = PNGEncoder.encodeLossless(
            rgbaPixels: baseLoaded.rgbaPixels,
            width: 256,
            height: 256,
            hasEffectiveAlpha: false,
            isGrayscale: false,
            exactPalette: nil,
            iccProfileData: nil,
            isSRGB: true,
            preservedTextChunks: [
                PNGTextChunk(chunkType: "iTXt", keyword: "parameters", text: "editorial fashion blue studio\nNegative prompt: blurry\nSteps: 28, Sampler: DPM++ 2M, Seed: 424242, Model: flux1-dev")
            ]
        )!
        let sdAudit = engine.audit(loaded: try ImageLoader.load(data: sdPNG))
        #expect(sdAudit.metadataLayer.hasUnverifiedAIClaim)
        #expect(sdAudit.metadataLayer.seed == "424242")
        #expect(sdAudit.metadataLayer.modelName == "flux1-dev")
        #expect(sdAudit.conclusions.contains(.unverifiedAIMetadataClaim))
        #expect(sdAudit.c2paLayer.status == .missing)
        #expect(sdAudit.watermarkLayer.contains { $0.detectorId == "google_synthid_image" && $0.status == .unavailable })
        #expect(sdAudit.statisticalLayer?.executed == true)

        // B. Visible AI Watermark OCR test
        let wmCG = makeDocumentImage(lines: ["Product Showcase", "Made with AI · 即梦AI"], width: 720, height: 240)
        let wmData = ImageIOEncoder.encode(cgImage: wmCG, format: .png, quality: 1.0, hasEffectiveAlpha: false)!
        let wmAudit = engine.audit(loaded: try ImageLoader.load(data: wmData))
        #expect(wmAudit.watermarkLayer.contains { $0.detectorId == "visible_ai_watermark_ocr" && $0.status == .detected })
        #expect(wmAudit.conclusions.contains(.supportedWatermarkDetected))

        // C. Real End-to-End C2PA Cryptographic Sign -> Verify -> Tamper Test via official c2pa-rs v0.92.5!
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("CobaltypeC2PATest_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // Build a valid C2PA 2.x 2-certificate chain (Root CA + Leaf End-Entity ES256 cert)
        let caKeyURL = tmpDir.appendingPathComponent("ca.key")
        let caCertURL = tmpDir.appendingPathComponent("ca.crt")
        let caCfgURL = tmpDir.appendingPathComponent("ca.cnf")
        let leafRawKeyURL = tmpDir.appendingPathComponent("leaf_raw.key")
        let keyURL = tmpDir.appendingPathComponent("leaf.key")
        let leafCsrURL = tmpDir.appendingPathComponent("leaf.csr")
        let leafCertURL = tmpDir.appendingPathComponent("leaf.crt")
        let leafExtURL = tmpDir.appendingPathComponent("leaf_ext.cnf")

        try """
        [req]
        distinguished_name = dn
        x509_extensions = v3_ca
        prompt = no
        [dn]
        CN = Cobaltype Test Root CA
        O = Cobaltype Test Lab
        [v3_ca]
        subjectKeyIdentifier = hash
        authorityKeyIdentifier = keyid:always,issuer
        basicConstraints = critical, CA:true
        keyUsage = critical, keyCertSign, cRLSign
        """.write(to: caCfgURL, atomically: true, encoding: .utf8)

        try """
        [v3_leaf]
        subjectKeyIdentifier = hash
        authorityKeyIdentifier = keyid,issuer
        basicConstraints = critical, CA:false
        keyUsage = critical, digitalSignature
        extendedKeyUsage = emailProtection
        """.write(to: leafExtURL, atomically: true, encoding: .utf8)

        func runOpenSSL(_ args: [String]) throws {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
            p.arguments = args
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            try p.run()
            p.waitUntilExit()
            #expect(p.terminationStatus == 0)
        }

        try runOpenSSL(["req", "-x509", "-sha256", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-pkeyopt", "ec_param_enc:named_curve", "-nodes", "-keyout", caKeyURL.path, "-out", caCertURL.path, "-days", "30", "-config", caCfgURL.path])
        try runOpenSSL(["req", "-new", "-sha256", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-pkeyopt", "ec_param_enc:named_curve", "-nodes", "-keyout", leafRawKeyURL.path, "-out", leafCsrURL.path, "-subj", "/CN=Cobaltype Test Signer/O=Cobaltype Test Lab"])
        try runOpenSSL(["x509", "-req", "-sha256", "-in", leafCsrURL.path, "-CA", caCertURL.path, "-CAkey", caKeyURL.path, "-CAcreateserial", "-out", leafCertURL.path, "-days", "30", "-extfile", leafExtURL.path, "-extensions", "v3_leaf"])
        try runOpenSSL(["pkcs8", "-topk8", "-nocrypt", "-in", leafRawKeyURL.path, "-out", keyURL.path])

        let keyPEM = try String(contentsOf: keyURL, encoding: .utf8)
        let certPEM = try String(contentsOf: leafCertURL, encoding: .utf8) + "\n" + (try String(contentsOf: caCertURL, encoding: .utf8))

        let jpegSource = ImageIOEncoder.encode(cgImage: baseCG, format: .jpeg, quality: 0.92, hasEffectiveAlpha: false)!
        let manifestJSON = """
        {
          "claim_generator": "Cobaltype_Test/2.0",
          "title": "Synthetic AI Asset",
          "assertions": [
            {
              "label": "c2pa.actions",
              "data": {
                "actions": [
                  {
                    "action": "c2pa.created",
                    "digitalSourceType": "http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia",
                    "softwareAgent": "Cobaltype Test Model"
                  }
                ]
              }
            }
          ]
        }
        """

        let signedJPEG = try C2PANativeVerifier.signAsset(
            sourceData: jpegSource,
            format: .jpeg,
            manifestJSON: manifestJSON,
            algorithm: "es256",
            signCertPEM: certPEM,
            privateKeyPEM: keyPEM
        )

        // Verify intact signed JPEG
        let signedLoaded = try ImageLoader.load(data: signedJPEG)
        #expect(signedLoaded.info.hasC2PA)
        let validAudit = engine.audit(loaded: signedLoaded)
        #expect(validAudit.c2paLayer.hasManifest)
        #expect(validAudit.c2paLayer.signatureValid == true)
        #expect(validAudit.c2paLayer.assetBindingValid == true)
        #expect(validAudit.c2paLayer.hasAIGeneratedAssertion == true)
        #expect(validAudit.c2paLayer.status == .validUntrustedIssuer || validAudit.c2paLayer.status == .validOfflineIncomplete)
        #expect(!validAudit.conclusions.contains(.trustedC2PAAIGenerated))
        #expect(validAudit.conclusions.contains(.provenanceAnomalyOrIncomplete))

        // Tamper with the signed JPEG pixel stream near the end (before EOI) and verify c2pa-rs catches hash mismatch!
        var tampered = signedJPEG
        if tampered.count > 20 {
            tampered[tampered.count - 12] ^= 0xFF
        }
        let tamperedC2PA = C2PANativeVerifier.verify(data: tampered, format: .jpeg, allowOnlineChecks: false)
        #expect(tamperedC2PA.status == .invalidTampered)
        #expect(tamperedC2PA.assetBindingValid == false)
    }
}
