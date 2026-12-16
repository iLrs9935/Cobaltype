import CoreGraphics
import CoreImage
import Foundation
import Vision

/// Category of sensitive information detected by `PrivacyRedactEngine`.
public enum SensitiveCategory: String, CaseIterable, Sendable, Codable, Identifiable {
    case apiKeyOrToken = "credential"
    case email = "email"
    case phone = "phone"
    case idCard = "id_card"
    case bankCard = "bank_card"
    case ipAddress = "ip_address"
    case macAddress = "mac_address"
    case licensePlate = "license_plate"
    case face = "face"
    case qrOrBarcode = "qr_barcode"
    case customKeyword = "custom_keyword"
    case manual = "manual"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .apiKeyOrToken: return L("密钥 / 凭证")
        case .email: return L("邮箱地址")
        case .phone: return L("电话号码")
        case .idCard: return L("身份证号")
        case .bankCard: return L("银行卡号")
        case .ipAddress: return L("IP 地址")
        case .macAddress: return L("MAC 地址")
        case .licensePlate: return L("车牌号")
        case .face: return L("人脸")
        case .qrOrBarcode: return L("二维码 / 条形码")
        case .customKeyword: return L("自定义敏感词")
        case .manual: return L("手动区域")
        }
    }

    /// High-risk secret categories that default to irreversible solid color fill (never blur).
    public var requiresIrreversibleSolidByDefault: Bool {
        switch self {
        case .apiKeyOrToken, .idCard, .bankCard, .qrOrBarcode:
            return true
        default:
            return false
        }
    }
}

/// Visual redaction fill method applied directly to underlying pixels.
public enum RedactionStyle: String, CaseIterable, Sendable, Codable, Identifiable {
    /// Irreversible flat solid color overwrite (MANDATORY default for credentials/keys/tokens).
    case solidColor = "solid"
    /// Coarse pixel mosaic block averaging (lossy visual obfuscation).
    case mosaic = "mosaic"
    /// Gaussian blur (cosmetic obfuscation ONLY — NOT cryptographically safe for credentials).
    case blur = "blur"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .solidColor: return L("不可逆纯色覆盖")
        case .mosaic: return L("马赛克像素化")
        case .blur: return L("高斯模糊（非安全凭证）")
        }
    }

    public static func parse(_ raw: String) -> RedactionStyle? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "solid", "solid_color", "fill", "black", "block": return .solidColor
        case "mosaic", "pixelate", "pixel": return .mosaic
        case "blur", "gaussian": return .blur
        default: return nil
        }
    }
}

/// A detected or manually specified sensitive region in upright top-left pixel coordinates.
/// Raw sensitive text is NEVER stored or emitted in reports — only a safely masked preview (`sk-***9a2f`).
public struct SensitiveRegion: Equatable, Hashable, Sendable, Codable, Identifiable {
    public var id: String
    public var category: SensitiveCategory
    public var rect: PixelCropRect
    public var confidence: Double
    /// Strictly masked preview (e.g. `"sk-***9a2f"`, `"138****5678"`) — never raw credentials.
    public var maskedPreview: String
    public var selected: Bool
    public var styleOverride: RedactionStyle?
    public var detectorSource: String

    public init(
        id: String = UUID().uuidString,
        category: SensitiveCategory,
        rect: PixelCropRect,
        confidence: Double,
        maskedPreview: String,
        selected: Bool = true,
        styleOverride: RedactionStyle? = nil,
        detectorSource: String = "auto"
    ) {
        self.id = id
        self.category = category
        self.rect = rect
        self.confidence = confidence
        self.maskedPreview = maskedPreview
        self.selected = selected
        self.styleOverride = styleOverride
        self.detectorSource = detectorSource
    }

    enum CodingKeys: String, CodingKey {
        case id, category, rect, confidence
        case maskedPreview = "masked_preview"
        case selected
        case styleOverride = "style_override"
        case detectorSource = "detector_source"
    }
}

/// Configuration for scanning sensitive information locally via Vision OCR, face, barcode & regex rules.
public struct PrivacyScanOptions: Equatable, Sendable, Codable {
    public var detectCredentials: Bool
    public var detectPII: Bool
    public var detectNetworkIds: Bool
    public var detectFaces: Bool
    public var detectBarcodes: Bool
    public var detectLicensePlates: Bool
    public var customKeywords: [String]
    /// Pixel padding added around detected text/object bounding boxes for thorough edge coverage.
    public var boxPaddingPixels: Int

    public init(
        detectCredentials: Bool = true,
        detectPII: Bool = true,
        detectNetworkIds: Bool = true,
        detectFaces: Bool = true,
        detectBarcodes: Bool = true,
        detectLicensePlates: Bool = true,
        customKeywords: [String] = [],
        boxPaddingPixels: Int = 6
    ) {
        self.detectCredentials = detectCredentials
        self.detectPII = detectPII
        self.detectNetworkIds = detectNetworkIds
        self.detectFaces = detectFaces
        self.detectBarcodes = detectBarcodes
        self.detectLicensePlates = detectLicensePlates
        self.customKeywords = customKeywords
        self.boxPaddingPixels = max(0, min(64, boxPaddingPixels))
    }

    enum CodingKeys: String, CodingKey {
        case detectCredentials = "detect_credentials"
        case detectPII = "detect_pii"
        case detectNetworkIds = "detect_network_ids"
        case detectFaces = "detect_faces"
        case detectBarcodes = "detect_barcodes"
        case detectLicensePlates = "detect_license_plates"
        case customKeywords = "custom_keywords"
        case boxPaddingPixels = "box_padding_pixels"
    }
}

/// Structured output of scanning an image for sensitive content and privacy metadata.
public struct PrivacyScanReport: Equatable, Sendable, Codable {
    public let width: Int
    public let height: Int
    public let regions: [SensitiveRegion]
    public let metadataAudit: MetadataAuditSummary
    public let ocrTextBlockCount: Int
    public let elapsedMs: Int
    public let disclaimer: String

    enum CodingKeys: String, CodingKey {
        case width, height, regions
        case metadataAudit = "metadata_audit"
        case ocrTextBlockCount = "ocr_text_block_count"
        case elapsedMs = "elapsed_ms"
        case disclaimer
    }
}

/// Post-export second-pass verification classification.
public enum RedactionVerificationStatus: String, Sendable, Codable {
    /// Second-pass local OCR/vision scan found zero remaining sensitive matches in redacted areas.
    case verifiedNoResidualDetected = "verified_no_residual"
    /// Second-pass scan detected possible residual sensitive regions or unredacted items.
    case suspectedResidual = "suspected_residual"
    /// Could not decode or reliably inspect output.
    case unverifiable = "unverifiable"
}

/// Structured report from post-export second-pass OCR & vision privacy verification.
public struct RedactionVerificationReport: Equatable, Sendable, Codable {
    public let status: RedactionVerificationStatus
    public let processedRegionCount: Int
    public let residualRegions: [SensitiveRegion]
    public let remainingPrivacyMetadata: [String]
    public let warnings: [String]
    public let disclaimer: String

    enum CodingKeys: String, CodingKey {
        case status
        case processedRegionCount = "processed_region_count"
        case residualRegions = "residual_regions"
        case remainingPrivacyMetadata = "remaining_privacy_metadata"
        case warnings
        case disclaimer
    }
}

/// Options controlling pixel-level irreversible redaction and export.
public struct PrivacyRedactOptions: Equatable, Sendable, Codable {
    public var defaultStyle: RedactionStyle
    public var fillColor: RGB8Color
    public var mosaicBlockSize: Int
    public var blurRadius: Double
    /// Enforce solid color on `.apiKeyOrToken` / `.idCard` / `.bankCard` even when `defaultStyle` is `.blur` or `.mosaic`.
    public var forceSolidForCredentials: Bool
    public var metadataPolicy: MetadataPolicy
    public var runPostExportVerification: Bool
    public var outputFormat: ImageFormat?
    public var quality: Double

    public init(
        defaultStyle: RedactionStyle = .solidColor,
        fillColor: RGB8Color = RGB8Color(r: 17, g: 34, b: 62), // Midnight Sapphire
        mosaicBlockSize: Int = 14,
        blurRadius: Double = 18.0,
        forceSolidForCredentials: Bool = true,
        metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance,
        runPostExportVerification: Bool = true,
        outputFormat: ImageFormat? = nil,
        quality: Double = 0.94
    ) {
        self.defaultStyle = defaultStyle
        self.fillColor = fillColor
        self.mosaicBlockSize = max(4, min(64, mosaicBlockSize))
        self.blurRadius = max(4.0, min(60.0, blurRadius))
        self.forceSolidForCredentials = forceSolidForCredentials
        self.metadataPolicy = metadataPolicy
        self.runPostExportVerification = runPostExportVerification
        self.outputFormat = outputFormat
        self.quality = max(0.1, min(1.0, quality))
    }
}

/// Complete result of applying irreversible privacy redaction.
public struct PrivacyRedactResult: Sendable {
    public let outputData: Data
    public let outputFormat: ImageFormat
    public let redactedRGBA: [UInt8]
    public let width: Int
    public let height: Int
    public let appliedRegions: [SensitiveRegion]
    public let verification: RedactionVerificationReport?
    public let provenanceAdvisory: ProvenanceImpactAdvisory
    public let warnings: [String]
    public let elapsedSeconds: Double
}

/// Local-first privacy scanner and irreversible pixel redaction engine using Apple Vision (zh-Hans + en-US OCR,
/// face rectangles, QR/barcodes) and structured credential/PII pattern detectors.
public struct PrivacyRedactEngine: Sendable {
    public static var safetyDisclaimer: String { L("自动识别基于本地 Vision OCR、视觉检测与规则匹配，无法保证 100% 检出所有敏感信息；未检出不代表绝对安全，请在对外发布前人工复核。") }

    public init() {}

    // MARK: - 1. Local Sensitive Info Scan

    public func scan(loaded: LoadedImage, options: PrivacyScanOptions = PrivacyScanOptions()) throws -> PrivacyScanReport {
        let start = CFAbsoluteTimeGetCurrent()
        let width = loaded.info.width
        let height = loaded.info.height
        let cgImage = loaded.cgImage
        var regions: [SensitiveRegion] = []
        var ocrBlocks = 0

        let needOCR = options.detectCredentials || options.detectPII || options.detectNetworkIds
            || options.detectLicensePlates || !options.customKeywords.isEmpty

        let textReq = VNRecognizeTextRequest()
        var requests: [VNRequest] = []
        if needOCR {
            textReq.recognitionLevel = .accurate
            textReq.usesLanguageCorrection = false // Crucial: preserve exact API keys, tokens, hex, IPs without autocorrect!
            textReq.recognitionLanguages = ["zh-Hans", "en-US"]
            requests.append(textReq)
        }

        let faceReq = VNDetectFaceRectanglesRequest()
        if options.detectFaces {
            requests.append(faceReq)
        }

        let barcodeReq = VNDetectBarcodesRequest()
        if options.detectBarcodes {
            requests.append(barcodeReq)
        }

        if !requests.isEmpty {
            _ = try VisionExecutionQueue.perform(requests, on: cgImage)
        }

        // Process Vision OCR results
        if needOCR, let observations = textReq.results {
            ocrBlocks = observations.count
            for obs in observations {
                if Task.isCancelled { throw CompressionError.cancelled }
                guard let candidate = obs.topCandidates(1).first else { continue }
                let text = candidate.string
                let matches = findSensitiveTextMatches(in: text, options: options)
                for match in matches {
                    let normBox: CGRect
                    if let subBox = try? candidate.boundingBox(for: match.range)?.boundingBox {
                        normBox = subBox
                    } else {
                        normBox = obs.boundingBox
                    }
                    let pxRect = visionBoxToPixelRect(
                        normBox,
                        imageWidth: width,
                        imageHeight: height,
                        padding: options.boxPaddingPixels
                    )
                    regions.append(SensitiveRegion(
                        category: match.category,
                        rect: pxRect,
                        confidence: Double(obs.confidence),
                        maskedPreview: Self.maskSensitiveText(match.matchedText, category: match.category),
                        selected: true,
                        styleOverride: match.category.requiresIrreversibleSolidByDefault ? .solidColor : nil,
                        detectorSource: match.ruleName
                    ))
                }
            }
        }

        // Process Vision Face detections
        if options.detectFaces, let faces = faceReq.results {
            for face in faces {
                let pxRect = visionBoxToPixelRect(
                    face.boundingBox,
                    imageWidth: width,
                    imageHeight: height,
                    padding: max(options.boxPaddingPixels, Int(Double(min(width, height)) * 0.015))
                )
                regions.append(SensitiveRegion(
                    category: .face,
                    rect: pxRect,
                    confidence: Double(face.confidence),
                    maskedPreview: L("人脸区域"),
                    selected: true,
                    styleOverride: nil,
                    detectorSource: "Vision.Face"
                ))
            }
        }

        // Process Vision Barcode / QR detections
        if options.detectBarcodes, let barcodes = barcodeReq.results {
            for code in barcodes {
                let pxRect = visionBoxToPixelRect(
                    code.boundingBox,
                    imageWidth: width,
                    imageHeight: height,
                    padding: max(options.boxPaddingPixels, 8)
                )
                let symbology = code.symbology.rawValue.replacingOccurrences(of: "VNBarcodeSymbology", with: "")
                regions.append(SensitiveRegion(
                    category: .qrOrBarcode,
                    rect: pxRect,
                    confidence: Double(code.confidence),
                    maskedPreview: L("条码/二维码 ({0})", symbology),
                    selected: true,
                    styleOverride: .solidColor,
                    detectorSource: "Vision.Barcode"
                ))
            }
        }

        // Deduplicate heavily overlapping regions of identical category
        let deduped = deduplicateRegions(regions)
        let elapsedMs = Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())

        return PrivacyScanReport(
            width: width,
            height: height,
            regions: deduped,
            metadataAudit: loaded.metadataAudit,
            ocrTextBlockCount: ocrBlocks,
            elapsedMs: elapsedMs,
            disclaimer: Self.safetyDisclaimer
        )
    }

    // MARK: - 2. Irreversible Pixel Redaction + Second-Pass Verification

    public func redact(
        loaded: LoadedImage,
        regions: [SensitiveRegion],
        options: PrivacyRedactOptions = PrivacyRedactOptions(),
        scanOptionsForVerification: PrivacyScanOptions = PrivacyScanOptions()
    ) throws -> PrivacyRedactResult {
        let start = CFAbsoluteTimeGetCurrent()
        let width = loaded.info.width
        let height = loaded.info.height
        let activeRegions = regions.filter(\.selected)

        var pixels = loaded.rgbaPixels
        var warnings: [String] = []

        for region in activeRegions {
            if Task.isCancelled { throw CompressionError.cancelled }

            var effectiveStyle = region.styleOverride ?? options.defaultStyle
            if options.forceSolidForCredentials && region.category.requiresIrreversibleSolidByDefault {
                if effectiveStyle != .solidColor || options.defaultStyle != .solidColor {
                    effectiveStyle = .solidColor
                    let notice = L("安全策略：已对「{0}」强制应用不可逆纯色覆盖（禁止对密钥/敏感凭证仅使用模糊或马赛克）。", region.category.displayName)
                    if !warnings.contains(notice) {
                        warnings.append(notice)
                    }
                }
            } else if effectiveStyle == .blur && region.category.requiresIrreversibleSolidByDefault {
                warnings.append(L("安全警告：对「{0}」使用模糊不等同于安全脱敏，建议改用不可逆纯色覆盖。", region.category.displayName))
            }

            let clamped = clampRect(region.rect, width: width, height: height)
            guard clamped.width > 0 && clamped.height > 0 else { continue }

            switch effectiveStyle {
            case .solidColor:
                applySolidFill(to: &pixels, width: width, rect: clamped, color: options.fillColor)
            case .mosaic:
                applyMosaic(to: &pixels, width: width, rect: clamped, blockSize: options.mosaicBlockSize)
            case .blur:
                applyGaussianBlur(to: &pixels, width: width, height: height, rect: clamped, radius: options.blurRadius, colorSpace: loaded.colorSpace)
            }
        }

        // Flatten irreversibly into a fresh CGImage (no reversible overlay layers!)
        let analysis = ImageLoader.analyzeRGBA(pixels)
        guard let flatCG = ImageLoader.makeCGImage(
            rgbaPixels: pixels,
            width: width,
            height: height,
            colorSpace: loaded.colorSpace,
            hasAlpha: analysis.hasEffectiveAlpha
        ) else {
            throw ImageOperationError.processingFailed(L("生成脱敏图像失败。"))
        }

        // Always strip at least privacy metadata during redaction (never leak GPS/serial/thumbnail!)
        let effectiveMetaPolicy: MetadataPolicy = (options.metadataPolicy == .keepAll)
            ? .stripPrivacyOnly
            : options.metadataPolicy
        if options.metadataPolicy == .keepAll {
            warnings.append(L("脱敏导出已自动升级为 strip_privacy 策略，移除了 GPS、设备序列号与嵌入缩略图。"))
        }

        let targetFmt: ImageFormat
        if let req = options.outputFormat, req.canEncodeNatively {
            targetFmt = req
        } else if loaded.info.format.canEncodeNatively {
            targetFmt = loaded.info.format
        } else {
            targetFmt = analysis.hasEffectiveAlpha ? .png : .jpeg
        }

        let outputData: Data
        if targetFmt == .png {
            let isSRGB = (loaded.colorSpace.name as String?) == (CGColorSpace.sRGB as String)
            let keptChunks = MetadataProcessor.filterPNGTextChunks(loaded.pngTextChunks, policy: effectiveMetaPolicy)
            guard let png = PNGEncoder.encodeLossless(
                rgbaPixels: pixels,
                width: width,
                height: height,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                isGrayscale: analysis.isGrayscale,
                exactPalette: analysis.exactPalette,
                iccProfileData: loaded.iccProfileData,
                isSRGB: isSRGB,
                preservedTextChunks: keptChunks
            ) else {
                throw CompressionError.encodingFailed
            }
            outputData = png
        } else {
            guard let enc = ImageIOEncoder.encode(
                cgImage: flatCG,
                format: targetFmt,
                quality: options.quality,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                backgroundColor: .white,
                preservedProperties: loaded.originalProperties,
                metadataPolicy: effectiveMetaPolicy
            ) else {
                throw CompressionError.encodingFailed
            }
            outputData = enc
        }

        // Post-export second-pass OCR & metadata verification on actual encoded output bytes!
        var verificationReport: RedactionVerificationReport? = nil
        if options.runPostExportVerification {
            verificationReport = verifyExportedOutput(
                outputData: outputData,
                processedCount: activeRegions.count,
                scanOptions: scanOptionsForVerification
            )
        }

        let advisory = MetadataProcessor.buildProvenanceAdvisory(
            sourceHasC2PA: loaded.info.hasC2PA,
            pixelsOrBitstreamChanged: !activeRegions.isEmpty || effectiveMetaPolicy != .keepAll,
            policy: effectiveMetaPolicy,
            preservedDeclarations: loaded.metadataAudit.provenanceFields
        )
        warnings.append(contentsOf: advisory.warnings)

        return PrivacyRedactResult(
            outputData: outputData,
            outputFormat: targetFmt,
            redactedRGBA: pixels,
            width: width,
            height: height,
            appliedRegions: activeRegions,
            verification: verificationReport,
            provenanceAdvisory: advisory,
            warnings: warnings,
            elapsedSeconds: CFAbsoluteTimeGetCurrent() - start
        )
    }

    /// Re-decode exported image bytes and run a second-pass local OCR/vision/metadata privacy check.
    public func verifyExportedOutput(
        outputData: Data,
        processedCount: Int,
        scanOptions: PrivacyScanOptions = PrivacyScanOptions()
    ) -> RedactionVerificationReport {
        guard let reloaded = try? ImageLoader.load(data: outputData),
              let rescan = try? scan(loaded: reloaded, options: scanOptions) else {
            return RedactionVerificationReport(
                status: .unverifiable,
                processedRegionCount: processedCount,
                residualRegions: [],
                remainingPrivacyMetadata: [],
                warnings: [L("无法重新解码导出图像进行二次脱敏复核。")],
                disclaimer: Self.safetyDisclaimer
            )
        }

        let remainingPrivMeta = reloaded.metadataAudit.privacyFields
        var warns: [String] = []
        if !rescan.regions.isEmpty {
            warns.append(L("二次扫描仍检出 {0} 处疑似残留敏感区域，请检查是否漏选或需扩大遮盖边距。", rescan.regions.count))
        }
        if !remainingPrivMeta.isEmpty {
            warns.append(L("导出文件中仍残留隐私元数据字段：{0}。", remainingPrivMeta.joined(separator: ", ")))
        }

        let status: RedactionVerificationStatus = (rescan.regions.isEmpty && remainingPrivMeta.isEmpty)
            ? .verifiedNoResidualDetected
            : .suspectedResidual

        return RedactionVerificationReport(
            status: status,
            processedRegionCount: processedCount,
            residualRegions: rescan.regions,
            remainingPrivacyMetadata: remainingPrivMeta,
            warnings: warns,
            disclaimer: Self.safetyDisclaimer
        )
    }

    // MARK: - Pattern Detection & Secret Masking

    private struct TextMatch {
        let range: Range<String.Index>
        let matchedText: String
        let category: SensitiveCategory
        let ruleName: String
    }

    private func findSensitiveTextMatches(in text: String, options: PrivacyScanOptions) -> [TextMatch] {
        var results: [TextMatch] = []
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)

        func runRegex(_ pattern: String, category: SensitiveCategory, ruleName: String, validator: ((String) -> Bool)? = nil) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return }
            for m in regex.matches(in: text, options: [], range: nsRange) {
                guard let swiftRange = Range(m.range, in: text) else { continue }
                let substr = String(text[swiftRange])
                if let validator, !validator(substr) { continue }
                results.append(TextMatch(range: swiftRange, matchedText: substr, category: category, ruleName: ruleName))
            }
        }

        if options.detectCredentials {
            // API keys & tokens (OpenAI, Anthropic, GitHub, AWS, Google, Slack, Stripe, JWT, Private Key headers, Auth headers, password/secret/psk assignments)
            runRegex(#"\b(sk-(?:proj-|ant-|live-|test-)?[A-Za-z0-9_\-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z\-_]{30,}|xox[baprs]-[0-9A-Za-z\-]{10,}|pk_(?:live|test)_[0-9A-Za-z]{16,})\b"#, category: .apiKeyOrToken, ruleName: "Rule.APIKey")
            runRegex(#"\beyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{8,}\b"#, category: .apiKeyOrToken, ruleName: "Rule.JWT")
            runRegex(#"(?:Authorization\s*:\s*(?:Bearer|Basic|Token)\s+\S+|Bearer\s+[A-Za-z0-9\-._~+/=]{12,})"#, category: .apiKeyOrToken, ruleName: "Rule.AuthHeader")
            runRegex(#"(?:password|passwd|pwd|secret|api_key|apikey|access_token|auth_token|private_key|psk)\s*[:=]\s*[^\s,;\"']{4,}"#, category: .apiKeyOrToken, ruleName: "Rule.CredentialKV")
            runRegex(#"-----BEGIN [A-Z ]*PRIVATE KEY-----"#, category: .apiKeyOrToken, ruleName: "Rule.PrivateKey")
        }

        if options.detectPII {
            // Email (tolerate optional single OCR kerning space around '@')
            runRegex(#"\b[A-Za-z0-9._%+\-]+\s?@\s?[A-Za-z0-9.\-]+\.[A-Za-z]{2,}\b"#, category: .email, ruleName: "Rule.Email")
            // China mobile phone & international phone
            runRegex(#"(?<!\d)(?:\+?86[\s\-]?)?1[3-9]\d[\s\-]?\d{4}[\s\-]?\d{4}(?!\d)"#, category: .phone, ruleName: "Rule.CNPhone")
            runRegex(#"(?<!\d)(?:\+1[\s\-]?)?\(?\d{3}\)?[\s\-]\d{3}[\s\-]\d{4}(?!\d)"#, category: .phone, ruleName: "Rule.USPhone")
            // China 18-digit Resident ID card with checksum validation
            runRegex(#"(?<!\d)[1-9]\d{5}(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\d{3}[\dXx](?!\d)"#, category: .idCard, ruleName: "Rule.CNIDCard") { candidate in
                Self.isValidChinaIDChecksum(candidate)
            }
            // Bank card (13-19 digits passing Luhn)
            runRegex(#"(?<!\d)(?:\d[ \-]?){13,19}(?!\d)"#, category: .bankCard, ruleName: "Rule.BankCard") { candidate in
                let digits = candidate.filter(\.isNumber)
                return digits.count >= 15 && digits.count <= 19 && Self.passesLuhn(digits)
            }
        }

        if options.detectNetworkIds {
            // IPv4
            runRegex(#"\b(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?:\.(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}\b"#, category: .ipAddress, ruleName: "Rule.IPv4")
            // MAC address
            runRegex(#"\b(?:[0-9A-Fa-f]{2}[:\-]){5}[0-9A-Fa-f]{2}\b"#, category: .macAddress, ruleName: "Rule.MAC")
        }

        if options.detectLicensePlates {
            runRegex(#"[京津沪渝冀豫云辽黑湘皖鲁新苏浙赣鄂桂甘晋蒙陕吉闽贵粤青藏川宁琼使领][A-Z][·•\-\s]?[A-HJ-NP-Z0-9]{5,6}"#, category: .licensePlate, ruleName: "Rule.CNLicensePlate")
        }

        for kw in options.customKeywords {
            let trimmed = kw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let escaped = NSRegularExpression.escapedPattern(for: trimmed)
            runRegex(escaped, category: .customKeyword, ruleName: "Rule.CustomKeyword")
        }

        return results
    }

    /// Mask any detected sensitive string so raw secrets NEVER appear in logs, CLI stdout, or MCP JSON.
    public static func maskSensitiveText(_ raw: String, category: SensitiveCategory) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "***" }

        switch category {
        case .apiKeyOrToken:
            if trimmed.count <= 6 { return "******" }
            let prefix = trimmed.prefix(3)
            let suffix = trimmed.suffix(2)
            return "\(prefix)***\(suffix) (len:\(trimmed.count))"

        case .email:
            let parts = trimmed.split(separator: "@", maxSplits: 1)
            if parts.count == 2 {
                let user = parts[0]
                let domain = parts[1]
                let shown = user.prefix(min(2, user.count))
                return "\(shown)***@\(domain)"
            }
            return "***@***"

        case .phone:
            let digits = trimmed.filter(\.isNumber)
            if digits.count >= 7 {
                return "\(digits.prefix(3))****\(digits.suffix(4))"
            }
            return "***-****"

        case .idCard, .bankCard:
            let digits = trimmed.filter { $0.isNumber || $0 == "X" || $0 == "x" }
            if digits.count >= 8 {
                return "\(digits.prefix(4))********\(digits.suffix(4))"
            }
            return "************"

        case .ipAddress:
            let octets = trimmed.split(separator: ".")
            if octets.count == 4 {
                return "\(octets[0]).\(octets[1]).*.*"
            }
            return "***.***.***.***"

        case .macAddress:
            return "\(trimmed.prefix(5)):**:**:**"

        case .licensePlate:
            return "\(trimmed.prefix(2))****\(trimmed.suffix(1))"

        case .customKeyword:
            if trimmed.count <= 2 { return "**" }
            return "\(trimmed.prefix(1))***\(trimmed.suffix(1))"

        case .face, .qrOrBarcode, .manual:
            return trimmed
        }
    }

    private static func isValidChinaIDChecksum(_ id: String) -> Bool {
        let chars = Array(id.uppercased())
        guard chars.count == 18 else { return false }
        let weights = [7, 9, 10, 5, 8, 4, 2, 1, 6, 3, 7, 9, 10, 5, 8, 4, 2]
        let checkMap: [Character] = ["1", "0", "X", "9", "8", "7", "6", "5", "4", "3", "2"]
        var sum = 0
        for i in 0..<17 {
            guard let digit = chars[i].wholeNumberValue else { return false }
            sum += digit * weights[i]
        }
        return checkMap[sum % 11] == chars[17]
    }

    private static func passesLuhn(_ digits: String) -> Bool {
        var sum = 0
        var shouldDouble = false
        for ch in digits.reversed() {
            guard var d = ch.wholeNumberValue else { return false }
            if shouldDouble {
                d *= 2
                if d > 9 { d -= 9 }
            }
            sum += d
            shouldDouble.toggle()
        }
        return sum % 10 == 0
    }

    // MARK: - Pixel Manipulation (Irreversible Direct Buffer Overwrite)

    private func applySolidFill(to pixels: inout [UInt8], width: Int, rect: PixelCropRect, color: RGB8Color) {
        pixels.withUnsafeMutableBufferPointer { buf in
            for y in rect.y..<(rect.y + rect.height) {
                let rowStart = y * width
                for x in rect.x..<(rect.x + rect.width) {
                    let i = (rowStart + x) * 4
                    buf[i] = color.r
                    buf[i + 1] = color.g
                    buf[i + 2] = color.b
                    buf[i + 3] = 255
                }
            }
        }
    }

    private func applyMosaic(to pixels: inout [UInt8], width: Int, rect: PixelCropRect, blockSize: Int) {
        let step = max(4, blockSize)
        var by = rect.y
        while by < rect.y + rect.height {
            let bh = min(step, rect.y + rect.height - by)
            var bx = rect.x
            while bx < rect.x + rect.width {
                let bw = min(step, rect.x + rect.width - bx)
                var sumR = 0, sumG = 0, sumB = 0, sumA = 0
                let count = bw * bh
                for y in by..<(by + bh) {
                    let row = y * width
                    for x in bx..<(bx + bw) {
                        let i = (row + x) * 4
                        sumR += Int(pixels[i])
                        sumG += Int(pixels[i + 1])
                        sumB += Int(pixels[i + 2])
                        sumA += Int(pixels[i + 3])
                    }
                }
                let r = UInt8(sumR / count)
                let g = UInt8(sumG / count)
                let b = UInt8(sumB / count)
                let a = UInt8(sumA / count)
                for y in by..<(by + bh) {
                    let row = y * width
                    for x in bx..<(bx + bw) {
                        let i = (row + x) * 4
                        pixels[i] = r
                        pixels[i + 1] = g
                        pixels[i + 2] = b
                        pixels[i + 3] = a
                    }
                }
                bx += step
            }
            by += step
        }
    }

    private func applyGaussianBlur(
        to pixels: inout [UInt8],
        width: Int,
        height: Int,
        rect: PixelCropRect,
        radius: Double,
        colorSpace: CGColorSpace
    ) {
        // Extract sub-region, apply Core Image CIGaussianBlur (clamped to extent), write back to pixel buffer
        var sub = [UInt8](repeating: 0, count: rect.width * rect.height * 4)
        for dy in 0..<rect.height {
            let srcOff = ((rect.y + dy) * width + rect.x) * 4
            let dstOff = dy * rect.width * 4
            sub.replaceSubrange(dstOff..<(dstOff + rect.width * 4), with: pixels[srcOff..<(srcOff + rect.width * 4)])
        }
        guard let subCG = ImageLoader.makeCGImage(rgbaPixels: sub, width: rect.width, height: rect.height, colorSpace: colorSpace, hasAlpha: true) else {
            applyMosaic(to: &pixels, width: width, rect: rect, blockSize: 12)
            return
        }
        let ciIn = CIImage(cgImage: subCG).clampedToExtent()
        guard let blur = CIFilter(name: "CIGaussianBlur") else {
            applyMosaic(to: &pixels, width: width, rect: rect, blockSize: 12)
            return
        }
        blur.setValue(ciIn, forKey: kCIInputImageKey)
        blur.setValue(radius, forKey: kCIInputRadiusKey)
        let ciCtx = CIContext(options: [.workingColorSpace: colorSpace])
        let outExtent = CGRect(x: 0, y: 0, width: rect.width, height: rect.height)
        guard let blurredOut = blur.outputImage?.cropped(to: outExtent),
              let blurredCG = ciCtx.createCGImage(blurredOut, from: outExtent),
              let blurredRGBA = try? ImageLoader.extractStraightRGBA8(from: blurredCG, colorSpace: colorSpace) else {
            applyMosaic(to: &pixels, width: width, rect: rect, blockSize: 12)
            return
        }
        for dy in 0..<rect.height {
            let dstOff = ((rect.y + dy) * width + rect.x) * 4
            let srcOff = dy * rect.width * 4
            pixels.replaceSubrange(dstOff..<(dstOff + rect.width * 4), with: blurredRGBA[srcOff..<(srcOff + rect.width * 4)])
        }
    }

    // MARK: - Coordinate Conversion & Deduplication

    /// Convert Vision bottom-left normalized rect into top-left upright pixel coordinates with safe padding.
    private func visionBoxToPixelRect(_ box: CGRect, imageWidth: Int, imageHeight: Int, padding: Int) -> PixelCropRect {
        let rawX = Int((box.minX * Double(imageWidth)).rounded(.down)) - padding
        let rawY = Int(((1.0 - box.maxY) * Double(imageHeight)).rounded(.down)) - padding
        let rawMaxX = Int((box.maxX * Double(imageWidth)).rounded(.up)) + padding
        let rawMaxY = Int(((1.0 - box.minY) * Double(imageHeight)).rounded(.up)) + padding

        let x = max(0, min(imageWidth - 1, rawX))
        let y = max(0, min(imageHeight - 1, rawY))
        let maxX = max(x + 1, min(imageWidth, rawMaxX))
        let maxY = max(y + 1, min(imageHeight, rawMaxY))
        return PixelCropRect(x: x, y: y, width: maxX - x, height: maxY - y)
    }

    private func clampRect(_ r: PixelCropRect, width: Int, height: Int) -> PixelCropRect {
        let x = max(0, min(width - 1, r.x))
        let y = max(0, min(height - 1, r.y))
        let w = max(0, min(width - x, r.width))
        let h = max(0, min(height - y, r.height))
        return PixelCropRect(x: x, y: y, width: w, height: h)
    }

    private func deduplicateRegions(_ regions: [SensitiveRegion]) -> [SensitiveRegion] {
        var kept: [SensitiveRegion] = []
        for r in regions {
            let duplicate = kept.contains { existing in
                existing.category == r.category && iou(existing.rect, r.rect) > 0.72
            }
            if !duplicate {
                kept.append(r)
            }
        }
        return kept
    }

    private func iou(_ a: PixelCropRect, _ b: PixelCropRect) -> Double {
        let x1 = max(a.x, b.x)
        let y1 = max(a.y, b.y)
        let x2 = min(a.x + a.width, b.x + b.width)
        let y2 = min(a.y + a.height, b.y + b.height)
        guard x2 > x1 && y2 > y1 else { return 0 }
        let inter = Double((x2 - x1) * (y2 - y1))
        let union = Double(a.width * a.height + b.width * b.height) - inter
        return union > 0 ? inter / union : 0
    }
}
