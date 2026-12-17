import Accelerate
import C2PAC
import CoreGraphics
import Foundation
import ImageIO
import Vision

// MARK: - Structured Forensics Models

/// Multi-evidence provenance & AI audit conclusions (multiple may coexist on a single asset).
public enum ForensicsConclusion: String, Sendable, Codable, Hashable {
    case trustedC2PAAIGenerated = "trusted_c2pa_ai_generated"
    case trustedC2PAAIEdited = "trusted_c2pa_ai_edited"
    case unverifiedAIMetadataClaim = "unverified_ai_metadata_claim"
    case supportedWatermarkDetected = "supported_watermark_detected"
    case suspiciousStatisticalClues = "suspicious_statistical_clues"
    case provenanceAnomalyOrIncomplete = "provenance_anomaly_or_incomplete"
    case noAIEvidenceFound = "no_ai_evidence_found"
    case insufficientDetectionCapability = "insufficient_detection_capability"

    public var displayName: String {
        switch self {
        case .trustedC2PAAIGenerated: return L("可信凭证证明存在 AI 生成记录")
        case .trustedC2PAAIEdited: return L("可信凭证证明存在 AI 编辑记录")
        case .unverifiedAIMetadataClaim: return L("存在未经密码学验证的 AI 来源声明")
        case .supportedWatermarkDetected: return L("发现水印或可见文字线索，来源待核实")
        case .suspiciousStatisticalClues: return L("存在疑似合成/重采样辅助统计特征")
        case .provenanceAnomalyOrIncomplete: return L("来源凭证异常、已篡改或离线验证不完整")
        case .noAIEvidenceFound: return L("未发现 AI 生成证据")
        case .insufficientDetectionCapability: return L("检测能力不足，无法独立判断")
        }
    }
}

/// Cryptographic C2PA verification status clearly separating validity, trust chain, and offline state.
public enum C2PAVerificationStatus: String, Sendable, Codable {
    case validTrusted = "valid_trusted"
    case validUntrustedIssuer = "valid_untrusted_issuer"
    case validOfflineIncomplete = "valid_offline_incomplete"
    case invalidTampered = "invalid_tampered"
    case missing = "missing"
    case unsupportedFormat = "unsupported_format"
    case parseError = "parse_error"

    public var displayName: String {
        switch self {
        case .validTrusted: return L("签名有效且签发者受信任")
        case .validUntrustedIssuer: return L("签名与内容绑定有效，但签发者不在默认信任列表")
        case .validOfflineIncomplete: return L("签名与哈希有效，离线状态下证书吊销/信任链未完整联机验证")
        case .invalidTampered: return L("凭证校验失败（内容被修改或签名损坏）")
        case .missing: return L("未包含 C2PA 内容凭证")
        case .unsupportedFormat: return L("格式暂不支持 C2PA 容器解析")
        case .parseError: return L("C2PA 凭证解析异常")
        }
    }
}

/// Action record extracted from a C2PA manifest assertion (`c2pa.actions` / `c2pa.actions.v2`).
public struct C2PAActionRecord: Equatable, Sendable, Codable {
    public let action: String
    public let digitalSourceType: String?
    public let softwareAgent: String?
    public let when: String?

    enum CodingKeys: String, CodingKey {
        case action
        case digitalSourceType = "digital_source_type"
        case softwareAgent = "software_agent"
        case when
    }
}

/// Complete Layer-B C2PA Content Credentials verification report powered by official `c2pa-rs`.
public struct C2PAVerificationReport: Equatable, Sendable, Codable {
    public let c2paSDKVersion: String
    public let status: C2PAVerificationStatus
    public let statusLabel: String
    public let hasManifest: Bool
    public let isEmbedded: Bool
    public let remoteManifestURL: String?
    public let signatureValid: Bool?
    public let assetBindingValid: Bool?
    public let issuerTrusted: Bool?
    public let certStatusUnknownOffline: Bool
    public let activeManifestLabel: String?
    public let claimGenerator: String?
    public let issuer: String?
    public let signerCommonName: String?
    public let signedAt: String?
    public let actions: [C2PAActionRecord]
    public let ingredientTitles: [String]
    public let validationStatusCodes: [String]
    public let hasAIGeneratedAssertion: Bool
    public let hasAIEditedAssertion: Bool
    public let errorMessage: String?

    enum CodingKeys: String, CodingKey {
        case c2paSDKVersion = "c2pa_sdk_version"
        case status
        case statusLabel = "status_label"
        case hasManifest = "has_manifest"
        case isEmbedded = "is_embedded"
        case remoteManifestURL = "remote_manifest_url"
        case signatureValid = "signature_valid"
        case assetBindingValid = "asset_binding_valid"
        case issuerTrusted = "issuer_trusted"
        case certStatusUnknownOffline = "cert_status_unknown_offline"
        case activeManifestLabel = "active_manifest_label"
        case claimGenerator = "claim_generator"
        case issuer
        case signerCommonName = "signer_common_name"
        case signedAt = "signed_at"
        case actions
        case ingredientTitles = "ingredient_titles"
        case validationStatusCodes = "validation_status_codes"
        case hasAIGeneratedAssertion = "has_ai_generated_assertion"
        case hasAIEditedAssertion = "has_ai_edited_assertion"
        case errorMessage = "error_message"
    }
}

/// Layer-A file metadata & editable AI provenance claims (explicitly non-cryptographic).
public struct MetadataProvenanceReport: Equatable, Sendable, Codable {
    public let digitalSourceType: String?
    public let generatorTool: String?
    public let modelName: String?
    public let softwareTag: String?
    public let copyrightNotice: String?
    public let promptSummary: String?
    public let negativePromptSummary: String?
    public let seed: String?
    public let sampler: String?
    public let steps: String?
    public let hasComfyUIWorkflow: Bool
    public let comfyUINodeCount: Int?
    public let rawMatchedFields: [String: String]
    public let hasUnverifiedAIClaim: Bool
    public let metadataAudit: MetadataAuditSummary

    enum CodingKeys: String, CodingKey {
        case digitalSourceType = "digital_source_type"
        case generatorTool = "generator_tool"
        case modelName = "model_name"
        case softwareTag = "software_tag"
        case copyrightNotice = "copyright_notice"
        case promptSummary = "prompt_summary"
        case negativePromptSummary = "negative_prompt_summary"
        case seed, sampler, steps
        case hasComfyUIWorkflow = "has_comfyui_workflow"
        case comfyUINodeCount = "comfyui_node_count"
        case rawMatchedFields = "raw_matched_fields"
        case hasUnverifiedAIClaim = "has_unverified_ai_claim"
        case metadataAudit = "metadata_audit"
    }
}

/// Watermark detection status (honestly distinguishing detected / not detected / unavailable).
public enum WatermarkDetectionStatus: String, Sendable, Codable {
    case detected = "detected"
    case notDetected = "not_detected"
    case unavailable = "unavailable"
    case error = "error"
}

/// Single watermark detector result entry.
public struct WatermarkCheckResult: Equatable, Sendable, Codable, Identifiable {
    public let detectorId: String
    public let detectorName: String
    public let isOffline: Bool
    public let status: WatermarkDetectionStatus
    public let matchedTextOrSignal: String?
    public let note: String

    public var manualVerificationURL: String? = nil
    public var id: String { detectorId }

    enum CodingKeys: String, CodingKey {
        case detectorId = "detector_id"
        case detectorName = "detector_name"
        case isOffline = "is_offline"
        case status
        case matchedTextOrSignal = "matched_text_or_signal"
        case manualVerificationURL = "manual_verification_url"
        case note
    }
}

/// Extensible watermark detector protocol allowing future legal/official detectors without modifying core orchestration.
public protocol WatermarkDetectorProtocol: Sendable {
    var detectorId: String { get }
    var detectorName: String { get }
    var isOffline: Bool { get }
    func detect(loaded: LoadedImage) -> WatermarkCheckResult
}

/// Layer-E optional Accelerate/vDSP statistical analysis (strictly auxiliary, NEVER fake probability percentages).
public struct StatisticalCluesReport: Equatable, Sendable, Codable {
    public let executed: Bool
    public let highFreqEnergyRatio: Double
    public let spectralPeriodicityIndex: Double
    public let noiseVarianceUniformity: Double
    public let hasAuxiliaryAnomaly: Bool
    public let observations: [String]
    public let disclaimer: String

    enum CodingKeys: String, CodingKey {
        case executed
        case highFreqEnergyRatio = "high_freq_energy_ratio"
        case spectralPeriodicityIndex = "spectral_periodicity_index"
        case noiseVarianceUniformity = "noise_variance_uniformity"
        case hasAuxiliaryAnomaly = "has_auxiliary_anomaly"
        case observations
        case disclaimer
    }
}

/// New fields are optional so previously exported audit reports remain decodable.
public struct ForensicsAuditReport: Equatable, Sendable, Codable {
    public let format: String
    public let width: Int
    public let height: Int
    public let byteCount: Int
    public let conclusions: [ForensicsConclusion]
    public let conclusionLabels: [String]
    public let metadataLayer: MetadataProvenanceReport
    public let c2paLayer: C2PAVerificationReport
    public let aigcLayer: AIGCMetadataReport?
    public let watermarkLayer: [WatermarkCheckResult]
    public let statisticalLayer: StatisticalCluesReport?
    public let detectionCoverage: [String]
    public let caveats: [String]
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case format, width, height
        case byteCount = "byte_count"
        case conclusions
        case conclusionLabels = "conclusion_labels"
        case metadataLayer = "metadata_layer"
        case c2paLayer = "c2pa_layer"
        case aigcLayer = "aigc_layer"
        case watermarkLayer = "watermark_layer"
        case statisticalLayer = "statistical_layer"
        case detectionCoverage = "detection_coverage"
        case caveats
        case elapsedMs = "elapsed_ms"
    }
}

/// Options controlling `AIForensicsEngine.audit`.
public struct ForensicsAuditOptions: Equatable, Sendable, Codable {
    public var allowOnlineC2PACertChecks: Bool
    public var runVisibleWatermarkOCR: Bool
    public var runStatisticalClues: Bool

    public init(
        allowOnlineC2PACertChecks: Bool = false,
        runVisibleWatermarkOCR: Bool = true,
        runStatisticalClues: Bool = true
    ) {
        self.allowOnlineC2PACertChecks = allowOnlineC2PACertChecks
        self.runVisibleWatermarkOCR = runVisibleWatermarkOCR
        self.runStatisticalClues = runStatisticalClues
    }
}

// MARK: - Layer B: Official Native C2PAC (c2pa-rs v0.92.5) Verifier & Stream Bridge

/// Internal memory stream buffer bridged safely into `C2paStream` C callbacks.
private final class C2PAMemoryStreamBox {
    var buffer: [UInt8]
    var cursor: Int = 0

    init(data: Data) {
        self.buffer = [UInt8](data)
    }

    init() {
        self.buffer = []
    }
}

private func c2paReadCallback(_ ctx: UnsafeMutablePointer<StreamContext>?, _ out: UnsafeMutablePointer<UInt8>?, _ len: Int) -> Int {
    guard let ctx, let out, len >= 0 else { return -1 }
    let box = Unmanaged<C2PAMemoryStreamBox>.fromOpaque(UnsafeMutableRawPointer(ctx)).takeUnretainedValue()
    let remaining = max(0, box.buffer.count - box.cursor)
    let toRead = min(len, remaining)
    if toRead > 0 {
        box.buffer.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                memcpy(out, base.advanced(by: box.cursor), toRead)
            }
        }
        box.cursor += toRead
    }
    return toRead
}

private func c2paSeekCallback(_ ctx: UnsafeMutablePointer<StreamContext>?, _ offset: Int, _ mode: C2paSeekMode) -> Int {
    guard let ctx else { return -1 }
    let box = Unmanaged<C2PAMemoryStreamBox>.fromOpaque(UnsafeMutableRawPointer(ctx)).takeUnretainedValue()
    let target: Int
    switch mode {
    case Start:
        target = offset
    case Current:
        target = box.cursor + offset
    case End:
        target = box.buffer.count + offset
    default:
        return -1
    }
    guard target >= 0 else { return -1 }
    box.cursor = target
    return target
}

private func c2paWriteCallback(_ ctx: UnsafeMutablePointer<StreamContext>?, _ data: UnsafePointer<UInt8>?, _ len: Int) -> Int {
    guard let ctx, let data, len >= 0 else { return -1 }
    let box = Unmanaged<C2PAMemoryStreamBox>.fromOpaque(UnsafeMutableRawPointer(ctx)).takeUnretainedValue()
    let endPos = box.cursor + len
    if endPos > box.buffer.count {
        box.buffer.append(contentsOf: repeatElement(0, count: endPos - box.buffer.count))
    }
    if len > 0 {
        box.buffer.withUnsafeMutableBytes { raw in
            if let base = raw.baseAddress {
                memcpy(base.advanced(by: box.cursor), data, len)
            }
        }
        box.cursor = endPos
    }
    return len
}

private func c2paFlushCallback(_ ctx: UnsafeMutablePointer<StreamContext>?) -> Int {
    return 0
}

/// Official `c2pa-rs` C-FFI wrapper for offline/online C2PA Content Credentials verification.
public enum C2PANativeVerifier {
    public static var sdkVersion: String {
        guard let ptr = c2pa_version() else { return "unknown" }
        defer { _ = c2pa_free(ptr) }
        return String(cString: ptr)
    }

    public static func mimeType(for format: ImageFormat) -> String? {
        switch format {
        case .jpeg: return "image/jpeg"
        case .png: return "image/png"
        case .webp: return "image/webp"
        case .avif: return "image/avif"
        case .heic: return "image/heic"
        case .tiff: return "image/tiff"
        case .gif: return "image/gif"
        default: return nil
        }
    }

    /// Verify embedded C2PA Content Credentials using official `c2pa-rs`.
    public static func verify(
        data: Data,
        format: ImageFormat,
        allowOnlineChecks: Bool = false
    ) -> C2PAVerificationReport {
        let ver = sdkVersion
        guard let mime = mimeType(for: format) else {
            return makeEmptyReport(sdkVersion: ver, status: .unsupportedFormat, error: L("格式 {0} 不支持 C2PA 校验。", format.displayName))
        }

        // Build offline-first C2PA context unless user explicitly opted into online OCSP/remote checks
        let ctxPtr: UnsafeMutablePointer<C2paContext>?
        if let ctxBuilder = c2pa_context_builder_new(), let settings = c2pa_settings_new() {
            let onlineFlag = allowOnlineChecks ? "true" : "false"
            _ = c2pa_settings_set_value(settings, "verify.remote_manifest_fetch", onlineFlag)
            _ = c2pa_settings_set_value(settings, "verify.ocsp_fetch", onlineFlag)
            _ = c2pa_settings_set_value(settings, "verify.verify_after_reading", "true")
            _ = c2pa_settings_set_value(settings, "verify.verify_trust", "true")
            _ = c2pa_context_builder_set_settings(ctxBuilder, settings)
            _ = c2pa_free(settings)
            ctxPtr = c2pa_context_builder_build(ctxBuilder)
        } else {
            ctxPtr = nil
        }
        defer {
            if let ctxPtr { _ = c2pa_free(ctxPtr) }
        }

        let box = C2PAMemoryStreamBox(data: data)
        let unmanaged = Unmanaged.passRetained(box)
        defer { unmanaged.release() }

        let opaqueCtx = unmanaged.toOpaque().assumingMemoryBound(to: StreamContext.self)
        guard let stream = c2pa_create_stream(opaqueCtx, c2paReadCallback, c2paSeekCallback, c2paWriteCallback, c2paFlushCallback) else {
            return makeEmptyReport(sdkVersion: ver, status: .parseError, error: lastC2PAError() ?? L("无法创建 C2PA 读取流。"))
        }
        defer { c2pa_release_stream(stream) }

        let baseReader: UnsafeMutablePointer<C2paReader>? = ctxPtr != nil ? c2pa_reader_from_context(ctxPtr) : c2pa_reader_new()
        guard let baseReader else {
            return makeEmptyReport(sdkVersion: ver, status: .parseError, error: lastC2PAError() ?? L("无法初始化 C2PA Reader。"))
        }

        let configuredReader = mime.withCString { cMime in
            c2pa_reader_with_stream(baseReader, cMime, stream)
        }

        guard let reader = configuredReader else {
            let err = lastC2PAError() ?? ""
            let low = err.lowercased()
            if low.contains("manifestnotfound") || low.contains("jumbfnotfound") || low.contains("no jumbf") || low.contains("not found") {
                return makeEmptyReport(sdkVersion: ver, status: .missing, error: nil)
            }
            if low.contains("unsupported") {
                return makeEmptyReport(sdkVersion: ver, status: .unsupportedFormat, error: err)
            }
            return makeEmptyReport(sdkVersion: ver, status: .parseError, error: err.isEmpty ? L("C2PA 凭证解析失败。") : err)
        }
        defer { _ = c2pa_free(reader) }

        let isEmbedded = c2pa_reader_is_embedded(reader)
        let remoteURL: String? = c2pa_reader_remote_url(reader).map { ptr in
            defer { _ = c2pa_free(ptr) }
            return String(cString: ptr)
        }

        guard let jsonPtr = c2pa_reader_json(reader) else {
            return makeEmptyReport(sdkVersion: ver, status: .parseError, error: lastC2PAError() ?? L("无法读取 C2PA Manifest JSON。"))
        }
        defer { _ = c2pa_free(jsonPtr) }
        let jsonStr = String(cString: jsonPtr)

        return parseManifestStoreJSON(
            jsonStr,
            sdkVersion: ver,
            isEmbedded: isEmbedded,
            remoteURL: remoteURL,
            allowOnlineChecks: allowOnlineChecks
        )
    }

    /// Sign an image asset with a PEM certificate chain & private key using official `c2pa-rs` Builder/Signer.
    /// Useful for provenance-preserving export when user provides signing credentials, and for real cryptographic unit tests.
    public static func signAsset(
        sourceData: Data,
        format: ImageFormat,
        manifestJSON: String,
        algorithm: String = "es256",
        signCertPEM: String,
        privateKeyPEM: String,
        tsaURL: String? = nil
    ) throws -> Data {
        guard let mime = mimeType(for: format) else {
            throw ImageOperationError.unsupportedOutputFormat(format)
        }
        guard let ctx = c2pa_context_new() else {
            throw ImageOperationError.processingFailed(lastC2PAError() ?? L("无法创建 C2PA Context。"))
        }
        defer { _ = c2pa_free(ctx) }

        guard let baseBuilder = c2pa_builder_from_context(ctx) else {
            throw ImageOperationError.processingFailed(lastC2PAError() ?? L("无法创建 C2PA Builder。"))
        }
        let configuredBuilder = manifestJSON.withCString { cJson in
            c2pa_builder_with_definition(baseBuilder, cJson)
        }
        guard let builder = configuredBuilder else {
            throw ImageOperationError.processingFailed(lastC2PAError() ?? L("无效 C2PA Manifest JSON。"))
        }
        defer { _ = c2pa_free(builder) }

        let signerPtr: OpaquePointer? = algorithm.withCString { cAlg in
            signCertPEM.withCString { cCert in
                privateKeyPEM.withCString { cKey in
                    if let tsa = tsaURL {
                        return tsa.withCString { cTsa in
                            var info = C2paSignerInfo(alg: cAlg, sign_cert: cCert, private_key: cKey, ta_url: cTsa)
                            return c2pa_signer_from_info(&info)
                        }
                    } else {
                        var info = C2paSignerInfo(alg: cAlg, sign_cert: cCert, private_key: cKey, ta_url: nil)
                        return c2pa_signer_from_info(&info)
                    }
                }
            }
        }
        guard let signer = signerPtr else {
            throw ImageOperationError.processingFailed(lastC2PAError() ?? L("无法初始化 C2PA Signer。"))
        }
        defer { _ = c2pa_free(UnsafeRawPointer(signer)) }

        let srcBox = C2PAMemoryStreamBox(data: sourceData)
        let dstBox = C2PAMemoryStreamBox()
        let uSrc = Unmanaged.passRetained(srcBox)
        let uDst = Unmanaged.passRetained(dstBox)
        defer {
            uSrc.release()
            uDst.release()
        }

        guard let srcStream = c2pa_create_stream(uSrc.toOpaque().assumingMemoryBound(to: StreamContext.self), c2paReadCallback, c2paSeekCallback, c2paWriteCallback, c2paFlushCallback),
              let dstStream = c2pa_create_stream(uDst.toOpaque().assumingMemoryBound(to: StreamContext.self), c2paReadCallback, c2paSeekCallback, c2paWriteCallback, c2paFlushCallback) else {
            throw ImageOperationError.processingFailed(L("创建 C2PA 签名流失败。"))
        }
        defer {
            c2pa_release_stream(srcStream)
            c2pa_release_stream(dstStream)
        }

        var manifestBytesPtr: UnsafePointer<UInt8>? = nil
        let written = mime.withCString { cMime in
            c2pa_builder_sign(builder, cMime, srcStream, dstStream, signer, &manifestBytesPtr)
        }
        if let mPtr = manifestBytesPtr {
            _ = c2pa_free(mPtr)
        }
        guard written >= 0 else {
            throw ImageOperationError.processingFailed(lastC2PAError() ?? L("C2PA 签名失败。"))
        }
        return Data(dstBox.buffer)
    }

    // MARK: - Manifest JSON Interpreter

    private static func parseManifestStoreJSON(
        _ jsonStr: String,
        sdkVersion: String,
        isEmbedded: Bool,
        remoteURL: String?,
        allowOnlineChecks: Bool
    ) -> C2PAVerificationReport {
        guard let jsonData = jsonStr.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            return makeEmptyReport(sdkVersion: sdkVersion, status: .parseError, error: L("C2PA JSON 格式解析失败。"))
        }

        let activeLabel = root["active_manifest"] as? String
        let manifests = root["manifests"] as? [String: Any] ?? [:]
        let activeManifest = activeLabel.flatMap { manifests[$0] as? [String: Any] }
            ?? manifests.values.first as? [String: Any]

        let claimGenerator = activeManifest?["claim_generator"] as? String
            ?? (activeManifest?["claim_generator_info"] as? [[String: Any]])?.first?["name"] as? String
        let sigInfo = activeManifest?["signature_info"] as? [String: Any]
        let issuer = sigInfo?["issuer"] as? String
        let commonName = sigInfo?["common_name"] as? String
        let signedAt = sigInfo?["time"] as? String

        // Collect ingredients
        var ingredients: [String] = []
        if let ingArr = activeManifest?["ingredients"] as? [[String: Any]] {
            for ing in ingArr {
                if let t = ing["title"] as? String { ingredients.append(t) }
            }
        }

        // Collect actions & digitalSourceType assertions
        var actions: [C2PAActionRecord] = []
        var hasAIGenerated = false
        var hasAIEdited = false

        if let assertions = activeManifest?["assertions"] as? [[String: Any]] {
            for assertion in assertions {
                let label = (assertion["label"] as? String ?? "").lowercased()
                if label.hasPrefix("c2pa.actions"),
                   let dataObj = assertion["data"] as? [String: Any],
                   let actArr = dataObj["actions"] as? [[String: Any]] {
                    for act in actArr {
                        let actionName = act["action"] as? String ?? "unknown"
                        let dst = act["digitalSourceType"] as? String
                        let agent = act["softwareAgent"] as? String
                            ?? (act["softwareAgent"] as? [String: Any])?["name"] as? String
                        let when = act["when"] as? String
                        actions.append(C2PAActionRecord(action: actionName, digitalSourceType: dst, softwareAgent: agent, when: when))

                        let dstLow = (dst ?? "").lowercased()
                        let actLow = actionName.lowercased()
                        if dstLow.contains("trainedalgorithmicmedia") || dstLow.contains("algorithmicmedia") {
                            if actLow.contains("created") {
                                hasAIGenerated = true
                            } else {
                                hasAIEdited = true
                            }
                        } else if dstLow.contains("compositewithtrainedalgorithmicmedia") || dstLow.contains("algorithmicallyenhanced") {
                            hasAIEdited = true
                        }
                    }
                }
            }
        }

        // Collect validation_status codes & validation_state (c2pa-rs 0.50+ / 0.92+)
        var statusCodes: [String] = []
        if let valArr = root["validation_status"] as? [[String: Any]] {
            for entry in valArr {
                if let code = entry["code"] as? String {
                    statusCodes.append(code)
                }
            }
        }
        let valState = (root["validation_state"] as? String)?.lowercased()

        // Separate cryptographic signature/hash integrity from trust-list & offline OCSP state
        let hashMismatch = statusCodes.contains { $0.contains("dataHash.mismatch") || $0.contains("hash.mismatch") || $0.contains("bmffHash.mismatch") || $0.contains("boxHash.mismatch") }
        let sigInvalid = statusCodes.contains { $0.contains("claimSignature.mismatch") || $0.contains("signingCredential.invalid") || $0.contains("signingCredential.revoked") || $0.contains("claimSignature.missing") }
        let untrusted = statusCodes.contains { $0.contains("signingCredential.untrusted") }
        let ocspSkipped = statusCodes.contains { $0.contains("ocsp") || $0.contains("timeStamp.untrusted") } || !allowOnlineChecks

        let assetBindingValid = !hashMismatch
        let signatureValid = !sigInvalid && !hashMismatch && valState != "invalid"
        let issuerTrusted: Bool
        let finalStatus: C2PAVerificationStatus

        if !signatureValid || !assetBindingValid || valState == "invalid" {
            issuerTrusted = false
            finalStatus = .invalidTampered
        } else if untrusted {
            issuerTrusted = false
            finalStatus = .validUntrustedIssuer
        } else if valState == "trusted" {
            issuerTrusted = true
            finalStatus = allowOnlineChecks ? .validTrusted : .validOfflineIncomplete
        } else {
            // Missing or merely valid trust state does not affirm issuer trust.
            issuerTrusted = false
            finalStatus = allowOnlineChecks ? .validUntrustedIssuer : .validOfflineIncomplete
        }

        return C2PAVerificationReport(
            c2paSDKVersion: sdkVersion,
            status: finalStatus,
            statusLabel: finalStatus.displayName,
            hasManifest: activeManifest != nil,
            isEmbedded: isEmbedded,
            remoteManifestURL: remoteURL,
            signatureValid: signatureValid,
            assetBindingValid: assetBindingValid,
            issuerTrusted: issuerTrusted,
            certStatusUnknownOffline: ocspSkipped,
            activeManifestLabel: activeLabel,
            claimGenerator: claimGenerator,
            issuer: issuer,
            signerCommonName: commonName,
            signedAt: signedAt,
            actions: actions,
            ingredientTitles: ingredients,
            validationStatusCodes: statusCodes,
            hasAIGeneratedAssertion: hasAIGenerated,
            hasAIEditedAssertion: hasAIEdited,
            errorMessage: nil
        )
    }

    private static func makeEmptyReport(sdkVersion: String, status: C2PAVerificationStatus, error: String?) -> C2PAVerificationReport {
        C2PAVerificationReport(
            c2paSDKVersion: sdkVersion,
            status: status,
            statusLabel: status.displayName,
            hasManifest: false,
            isEmbedded: false,
            remoteManifestURL: nil,
            signatureValid: nil,
            assetBindingValid: nil,
            issuerTrusted: nil,
            certStatusUnknownOffline: false,
            activeManifestLabel: nil,
            claimGenerator: nil,
            issuer: nil,
            signerCommonName: nil,
            signedAt: nil,
            actions: [],
            ingredientTitles: [],
            validationStatusCodes: [],
            hasAIGeneratedAssertion: false,
            hasAIEditedAssertion: false,
            errorMessage: error
        )
    }

    private static func lastC2PAError() -> String? {
        guard let ptr = c2pa_error() else { return nil }
        defer { _ = c2pa_free(ptr) }
        return String(cString: ptr)
    }
}

// MARK: - Layer A: Deep Metadata & Editable AI Claims Parser

public enum MetadataProvenanceParser {
    public static func parse(loaded: LoadedImage) -> MetadataProvenanceReport {
        var matched: [String: String] = [:]
        var digitalSourceType: String? = nil
        var generatorTool: String? = nil
        var modelName: String? = nil
        var softwareTag: String? = nil
        var copyrightNotice: String? = nil
        var promptSummary: String? = nil
        var negPromptSummary: String? = nil
        var seed: String? = nil
        var sampler: String? = nil
        var steps: String? = nil
        var hasComfy = false
        var comfyNodes: Int? = nil

        if let props = loaded.originalProperties {
            if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                if let sw = tiff[kCGImagePropertyTIFFSoftware] as? String, !sw.isEmpty, !AIGCMetadata.isWrapped(sw) {
                    softwareTag = sw
                    modelName = AIAttribution.model(in: sw)
                    matched["TIFF.Software"] = sw
                    if generatorTool == nil, let tool = detectAIToolName(in: sw) {
                        generatorTool = tool
                    }
                }
                if let cp = tiff[kCGImagePropertyTIFFCopyright] as? String, !cp.isEmpty {
                    copyrightNotice = cp
                    matched["TIFF.Copyright"] = cp
                }
                if let desc = tiff[kCGImagePropertyTIFFImageDescription] as? String, !desc.isEmpty, !AIGCMetadata.isWrapped(desc) {
                    matched["TIFF.ImageDescription"] = String(desc.prefix(240))
                    if generatorTool == nil, let tool = detectAIToolName(in: desc, includePlatform: false) {
                        generatorTool = tool
                    }
                }
            }
            if let iptc = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any] {
                if let dst = (iptc[kCGImagePropertyIPTCExtDigitalSourceType] as? String)
                    ?? (iptc["DigitalSourceType" as CFString] as? String), !dst.isEmpty {
                    digitalSourceType = dst
                    matched["IPTC.DigitalSourceType"] = dst
                }
                if let cp = iptc[kCGImagePropertyIPTCCopyrightNotice] as? String, !cp.isEmpty {
                    copyrightNotice = copyrightNotice ?? cp
                    matched["IPTC.CopyrightNotice"] = cp
                }
            }
            if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
               let comment = exif[kCGImagePropertyExifUserComment] as? String, !comment.isEmpty, !AIGCMetadata.isWrapped(comment) {
                if comment.contains("Steps:") && comment.contains("Sampler:") {
                    parseStableDiffusionParams(comment, prompt: &promptSummary, negPrompt: &negPromptSummary, steps: &steps, sampler: &sampler, seed: &seed, model: &modelName)
                    generatorTool = generatorTool ?? "Stable Diffusion / Automatic1111"
                    matched["EXIF.UserComment(SD)"] = String(comment.prefix(220))
                } else if let tool = detectAIToolName(in: comment, includePlatform: false) {
                    generatorTool = generatorTool ?? tool
                    matched["EXIF.UserComment"] = String(comment.prefix(220))
                }
            }
        }

        // XMP XML fields
        if let xmp = loaded.rawXMP, !xmp.isEmpty {
            if let dst = extractXMLTagOrAttr(in: xmp, name: "DigitalSourceType") {
                digitalSourceType = digitalSourceType ?? dst
                matched["XMP.DigitalSourceType"] = dst
            }
            if let creatorTool = extractXMLTagOrAttr(in: xmp, name: "CreatorTool") {
                softwareTag = softwareTag ?? creatorTool
                modelName = modelName ?? AIAttribution.model(in: creatorTool)
                matched["XMP.CreatorTool"] = creatorTool
                if generatorTool == nil, let tool = detectAIToolName(in: creatorTool) {
                    generatorTool = tool
                }
            }
            // A propagated file may name a completely different platform in its AIGC or rights fields.
            if generatorTool == nil, !xmp.localizedCaseInsensitiveContains("aigc"),
               let tool = detectAIToolName(in: xmp, includePlatform: false) {
                generatorTool = tool
                matched["XMP.AIMarker"] = tool
            }
        }

        // PNG Text Chunks (Stable Diffusion, ComfyUI, NovelAI, Midjourney, InvokeAI)
        for chunk in loaded.pngTextChunks {
            let key = chunk.keyword.lowercased()
            if key == "parameters" {
                parseStableDiffusionParams(chunk.text, prompt: &promptSummary, negPrompt: &negPromptSummary, steps: &steps, sampler: &sampler, seed: &seed, model: &modelName)
                generatorTool = generatorTool ?? "Stable Diffusion / WebUI"
                matched["PNG.parameters"] = String(chunk.text.prefix(240))
            } else if key == "prompt" || key == "workflow" {
                if let obj = try? JSONSerialization.jsonObject(with: Data(chunk.text.utf8)) as? [String: Any] {
                    hasComfy = true
                    if key == "prompt" {
                        comfyNodes = obj.count
                        // Extract checkpoint/model name if present in ComfyUI node inputs
                        for (_, val) in obj {
                            if let node = val as? [String: Any],
                               let inputs = node["inputs"] as? [String: Any],
                               let ckpt = inputs["ckpt_name"] as? String ?? inputs["unet_name"] as? String {
                                modelName = modelName ?? ckpt
                            }
                        }
                    } else if let nodes = obj["nodes"] as? [Any] {
                        comfyNodes = comfyNodes ?? nodes.count
                    }
                    generatorTool = generatorTool ?? "ComfyUI"
                    matched["PNG.\(chunk.keyword)"] = "ComfyUI JSON (\(comfyNodes ?? 0) nodes)"
                } else {
                    promptSummary = promptSummary ?? String(chunk.text.prefix(220))
                    matched["PNG.\(chunk.keyword)"] = String(chunk.text.prefix(220))
                }
            } else if key == "software" || key == "source" || key == "comment" || key == "description" {
                if AIGCMetadata.isWrapped(chunk.text) { continue }
                if key == "software" || key == "source" {
                    modelName = modelName ?? AIAttribution.model(in: chunk.text)
                    softwareTag = softwareTag ?? String(chunk.text.prefix(220))
                }
                if let tool = detectAIToolName(in: chunk.text, includePlatform: key == "software" || key == "source") {
                    generatorTool = generatorTool ?? tool
                    matched["PNG.\(chunk.keyword)"] = String(chunk.text.prefix(220))
                }
            }
        }

        let dstIsAI = (digitalSourceType?.lowercased().contains("algorithmic") ?? false)
            || (digitalSourceType?.lowercased().contains("synthetic") ?? false)
        let hasAIClaim = dstIsAI || generatorTool != nil || modelName != nil || hasComfy || promptSummary != nil
            || loaded.metadataAudit.provenanceFields.contains("AIGC")

        return MetadataProvenanceReport(
            digitalSourceType: digitalSourceType,
            generatorTool: generatorTool,
            modelName: modelName,
            softwareTag: softwareTag,
            copyrightNotice: copyrightNotice,
            promptSummary: promptSummary,
            negativePromptSummary: negPromptSummary,
            seed: seed,
            sampler: sampler,
            steps: steps,
            hasComfyUIWorkflow: hasComfy,
            comfyUINodeCount: comfyNodes,
            rawMatchedFields: matched,
            hasUnverifiedAIClaim: hasAIClaim,
            metadataAudit: loaded.metadataAudit
        )
    }

    private static func parseStableDiffusionParams(
        _ text: String,
        prompt: inout String?,
        negPrompt: inout String?,
        steps: inout String?,
        sampler: inout String?,
        seed: inout String?,
        model: inout String?
    ) {
        let lines = text.components(separatedBy: .newlines)
        var promptLines: [String] = []
        var negLines: [String] = []
        var inNeg = false

        for line in lines {
            if line.hasPrefix("Negative prompt:") {
                inNeg = true
                negLines.append(line.replacingOccurrences(of: "Negative prompt:", with: "").trimmingCharacters(in: .whitespaces))
            } else if line.contains("Steps:") && (line.contains("Sampler:") || line.contains("Seed:")) {
                inNeg = false
                for part in line.split(separator: ",") {
                    let kv = part.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                    guard kv.count == 2 else { continue }
                    switch kv[0].lowercased() {
                    case "steps": steps = kv[1]
                    case "sampler": sampler = kv[1]
                    case "seed": seed = kv[1]
                    case "model": model = kv[1]
                    default: break
                    }
                }
            } else if inNeg {
                negLines.append(line)
            } else {
                promptLines.append(line)
            }
        }

        let p = promptLines.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if !p.isEmpty { prompt = String(p.prefix(240)) }
        let n = negLines.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { negPrompt = String(n.prefix(200)) }
    }

    private static func detectAIToolName(in text: String, includePlatform: Bool = true) -> String? {
        if includePlatform, let platform = AIAttribution.platform(in: text) { return platform }
        let low = text.lowercased()
        let known: [(String, String)] = [
            ("comfyui", "ComfyUI"),
            ("automatic1111", "Stable Diffusion (Automatic1111)"),
            ("stable diffusion", "Stable Diffusion"),
            ("midjourney", "Midjourney"),
            ("dall-e", "OpenAI DALL-E"),
            ("dall·e", "OpenAI DALL-E"),
            ("chatgpt", "OpenAI Image Generation"),
            ("adobe firefly", "Adobe Firefly"),
            ("firefly", "Adobe Firefly"),
            ("google imagen", "Google Imagen"),
            ("imagen", "Google Imagen"),
            ("novelai", "NovelAI"),
            ("invokeai", "InvokeAI"),
            ("flux", "Black Forest Labs Flux"),
            ("trainedalgorithmicmedia", "IPTC AI Generation Declaration")
        ]
        for (needle, label) in known {
            if low.contains(needle) { return label }
        }
        return nil
    }

    private static func extractXMLTagOrAttr(in xml: String, name: String) -> String? {
        // Match either attr="value" or <ns:Name>value</ns:Name>
        let patterns = [
            #"(?i)\b"# + name + #"\s*=\s*"([^"]+)""#,
            #"(?i)<[A-Za-z0-9_\-:]*?"# + name + #"[^>]*>([^<]+)</"#
        ]
        let nsRange = NSRange(xml.startIndex..<xml.endIndex, in: xml)
        for p in patterns {
            if let rx = try? NSRegularExpression(pattern: p),
               let m = rx.firstMatch(in: xml, range: nsRange),
               m.numberOfRanges >= 2,
               let r = Range(m.range(at: 1), in: xml) {
                let val = xml[r].trimmingCharacters(in: .whitespacesAndNewlines)
                if !val.isEmpty { return val }
            }
        }
        return nil
    }
}

// MARK: - Layers D & F: Visible OCR and manual SynthID verification

/// Offline Apple Vision OCR visible AI disclosure & watermark badge detector.
public struct VisibleAIWatermarkOCRDetector: WatermarkDetectorProtocol {
    public let detectorId = "visible_ai_watermark_ocr"
    public let detectorName = L("可见 AI 标识 / 水印文字（本地 Vision OCR）")
    public let isOffline = true

    public init() {}

    public func detect(loaded: LoadedImage) -> WatermarkCheckResult {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        req.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

        do {
            _ = try VisionExecutionQueue.perform([req], on: loaded.cgImage)
            let strings = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            if let marker = AIAttribution.visibleMarker(in: strings) {
                return WatermarkCheckResult(
                    detectorId: detectorId,
                    detectorName: detectorName,
                    isOffline: true,
                    status: .detected,
                    matchedTextOrSignal: marker,
                    note: L("本机 OCR 匹配到「{0}」。画面文字只能作为线索。", marker)
                )
            }
            return WatermarkCheckResult(
                detectorId: detectorId,
                detectorName: detectorName,
                isOffline: true,
                status: .notDetected,
                matchedTextOrSignal: nil,
                note: L("本地 OCR 未发现常见可见 AI 水印或声明文字。")
            )
        } catch {
            return WatermarkCheckResult(
                detectorId: detectorId,
                detectorName: detectorName,
                isOffline: true,
                status: .error,
                matchedTextOrSignal: nil,
                note: L("本地 OCR 水印检测执行失败：{0}", error.localizedDescription)
            )
        }
    }
}

/// Honest SynthID detector descriptor: clearly reports unavailability rather than fabricating results or uploading user images.
public struct SynthIDWatermarkDetector: WatermarkDetectorProtocol {
    public static let verificationURL = URL(string: "https://synthid.com/")!
    public let detectorId = "google_synthid_image"
    public let detectorName = L("Google DeepMind SynthID 不可见图像水印")
    public let isOffline = false

    public init() {}

    public func detect(loaded: LoadedImage) -> WatermarkCheckResult {
        _ = loaded
        return WatermarkCheckResult(
            detectorId: detectorId,
            detectorName: detectorName,
            isOffline: false,
            status: .unavailable,
            matchedTextOrSignal: nil,
            note: L("本机未检测 SynthID。可自行前往 Google 官方页面选择图片，钴印不会上传文件。"),
            manualVerificationURL: Self.verificationURL.absoluteString
        )
    }
}

// MARK: - Layer E: Optional Accelerate/vDSP Auxiliary Statistical Clues

public enum StatisticalCluesAnalyzer {
    public static var disclaimer: String { L("统计特征（频域滚降、周期峰值与噪声方差分布）仅为辅助线索，受缩放、锐化、JPEG 压缩影响显著，绝不能单独作为 AI 生成证明，因此不输出伪精确的 AI 概率百分比。") }

    public static func analyze(loaded: LoadedImage) -> StatisticalCluesReport {
        // Sample center 256x256 grayscale luma patch (power-of-two for fast Accelerate vDSP 2D FFT)
        let size = 256
        let w = loaded.info.width
        let h = loaded.info.height
        guard w >= 64 && h >= 64 else {
            return StatisticalCluesReport(
                executed: false, highFreqEnergyRatio: 0, spectralPeriodicityIndex: 0,
                noiseVarianceUniformity: 0, hasAuxiliaryAnomaly: false,
                observations: [L("图像分辨率过小（< 64px），跳过频域统计辅助分析。")],
                disclaimer: disclaimer
            )
        }

        // Extract centered or scaled 256x256 luma patch
        let patchPixels: [UInt8]
        if w >= size && h >= size {
            let ox = (w - size) / 2
            let oy = (h - size) / 2
            var buf = [UInt8](repeating: 0, count: size * size * 4)
            for y in 0..<size {
                let sOff = ((oy + y) * w + ox) * 4
                let dOff = y * size * 4
                buf.replaceSubrange(dOff..<(dOff + size * 4), with: loaded.rgbaPixels[sOff..<(sOff + size * 4)])
            }
            patchPixels = buf
        } else if let scaled = ImageResizer.resize(
            rgbaPixels: loaded.rgbaPixels, srcWidth: w, srcHeight: h,
            dstWidth: size, dstHeight: size, colorSpace: loaded.colorSpace, hasAlpha: false
        ) {
            patchPixels = scaled.rgbaPixels
        } else {
            return StatisticalCluesReport(
                executed: false, highFreqEnergyRatio: 0, spectralPeriodicityIndex: 0,
                noiseVarianceUniformity: 0, hasAuxiliaryAnomaly: false,
                observations: [L("统计采样准备失败。")],
                disclaimer: disclaimer
            )
        }

        let n = size * size
        var luma = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let p = i * 4
            luma[i] = 0.299 * Float(patchPixels[p]) + 0.587 * Float(patchPixels[p + 1]) + 0.114 * Float(patchPixels[p + 2])
        }

        // 1. Laplacian high-pass noise residual uniformity across 4 quadrants
        var qVars: [Double] = []
        let half = size / 2
        for qy in 0..<2 {
            for qx in 0..<2 {
                var sum = 0.0, sum2 = 0.0, cnt = 0
                let y0 = max(1, qy * half), y1 = min(size - 2, (qy + 1) * half - 1)
                let x0 = max(1, qx * half), x1 = min(size - 2, (qx + 1) * half - 1)
                for y in y0...y1 {
                    let row = y * size
                    for x in x0...x1 {
                        let lap = Double(4 * luma[row + x] - luma[row + x - 1] - luma[row + x + 1] - luma[row - size + x] - luma[row + size + x])
                        sum += lap; sum2 += lap * lap; cnt += 1
                    }
                }
                let mu = sum / Double(max(1, cnt))
                qVars.append(max(0.0, sum2 / Double(max(1, cnt)) - mu * mu))
            }
        }
        let meanVar = qVars.reduce(0, +) / Double(max(1, qVars.count))
        let maxVar = qVars.max() ?? 0
        let minVar = qVars.min() ?? 0
        let uniformity = meanVar > 1e-4 ? (1.0 - min(1.0, (maxVar - minVar) / max(1.0, maxVar))) : 1.0

        // 2. Accelerate vDSP 2D FFT spectral high-frequency roll-off & periodic peak check
        let log2n = vDSP_Length(8) // 2^8 = 256
        var real = luma
        var imag = [Float](repeating: 0, count: n)
        // Subtract mean & apply simple Hann window to suppress border leakage
        var meanVal: Float = 0
        vDSP_meanv(real, 1, &meanVal, vDSP_Length(n))
        var negMean = -meanVal
        vDSP_vsadd(real, 1, &negMean, &real, 1, vDSP_Length(n))

        var highFreqRatio = 0.0
        var periodicityIdx = 0.0

        if let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) {
            defer { vDSP_destroy_fftsetup(fftSetup) }
            real.withUnsafeMutableBufferPointer { rBuf in
                imag.withUnsafeMutableBufferPointer { iBuf in
                    var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                    vDSP_fft2d_zip(fftSetup, &split, 1, 0, log2n, log2n, FFTDirection(kFFTDirection_Forward))

                    var totalMag = 0.0
                    var highMag = 0.0
                    var midHighMags: [Double] = []
                    midHighMags.reserveCapacity(n / 2)

                    for y in 0..<size {
                        let fy = y <= half ? y : y - size
                        for x in 0..<size {
                            let fx = x <= half ? x : x - size
                            let r = hypot(Double(fx), Double(fy))
                            if r < 2.0 { continue }
                            let idx = y * size + x
                            let mag = log1p(hypot(Double(rBuf[idx]), Double(iBuf[idx])))
                            totalMag += mag
                            if r >= 64.0 {
                                highMag += mag
                                midHighMags.append(mag)
                            }
                        }
                    }

                    highFreqRatio = totalMag > 1e-6 ? (highMag / totalMag) : 0.0
                    if !midHighMags.isEmpty {
                        let avgH = midHighMags.reduce(0, +) / Double(midHighMags.count)
                        let peakH = midHighMags.max() ?? avgH
                        periodicityIdx = avgH > 1e-6 ? (peakH / avgH) : 1.0
                    }
                }
            }
        }

        var observations: [String] = []
        var notable = false
        if periodicityIdx > 2.35 {
            notable = true
            observations.append(String(format: L("高频频谱出现较明显周期性峰值（峰值比 %.2f），可能来自网格重采样、棋盘伪影或合成模型上采样。"), periodicityIdx))
        }
        if highFreqRatio < 0.22 && meanVar < 12.0 {
            observations.append(String(format: L("高频能量偏低（%.3f）且局部噪声极度平滑，可能经过强降噪、矢量渲染或平滑生成。"), highFreqRatio))
        }
        if observations.isEmpty {
            observations.append(L("频域能量分布与局部噪声统计未见显著周期性异常。"))
        }

        return StatisticalCluesReport(
            executed: true,
            highFreqEnergyRatio: (highFreqRatio * 10_000).rounded() / 10_000,
            spectralPeriodicityIndex: (periodicityIdx * 1000).rounded() / 1000,
            noiseVarianceUniformity: (uniformity * 1000).rounded() / 1000,
            hasAuxiliaryAnomaly: notable,
            observations: observations,
            disclaimer: disclaimer
        )
    }
}

// MARK: - Unified Explainable AI Forensics Orchestrator

public struct AIForensicsEngine: Sendable {
    public let watermarkDetectors: [any WatermarkDetectorProtocol]

    public init(watermarkDetectors: [any WatermarkDetectorProtocol] = [
        VisibleAIWatermarkOCRDetector(),
        SynthIDWatermarkDetector()
    ]) {
        self.watermarkDetectors = watermarkDetectors
    }

    public func audit(
        loaded: LoadedImage,
        options: ForensicsAuditOptions = ForensicsAuditOptions()
    ) -> ForensicsAuditReport {
        let start = CFAbsoluteTimeGetCurrent()

        // Layer A: Metadata & Editable AI Claims
        let metaLayer = MetadataProvenanceParser.parse(loaded: loaded)

        // Layer B: Official C2PA Content Credentials
        let c2paLayer = C2PANativeVerifier.verify(
            data: loaded.originalData,
            format: loaded.info.format,
            allowOnlineChecks: options.allowOnlineC2PACertChecks
        )

        // Layer C: editable national-standard declarations, separate from cryptographic trust.
        let aigc = AIGCMetadata.scan(data: loaded.originalData, chunks: loaded.pngTextChunks,
                                     xmp: loaded.rawXMP, properties: loaded.originalProperties)

        // Layers D and F: visible OCR and external manual verification.
        let wmResults: [WatermarkCheckResult] = watermarkDetectors.map { detector in
            if detector.detectorId == "visible_ai_watermark_ocr" && !options.runVisibleWatermarkOCR {
                return WatermarkCheckResult(
                    detectorId: detector.detectorId,
                    detectorName: detector.detectorName,
                    isOffline: true,
                    status: .unavailable,
                    matchedTextOrSignal: nil,
                    note: L("已在本次审核选项中跳过可见水印 OCR 检测。")
                )
            }
            return detector.detect(loaded: loaded)
        }

        // Layer E: Optional vDSP Statistical Clues
        let statsLayer: StatisticalCluesReport? = options.runStatisticalClues
            ? StatisticalCluesAnalyzer.analyze(loaded: loaded)
            : nil

        // Multi-Evidence Conclusion Synthesis
        var conclusions: [ForensicsConclusion] = []

        let c2paSignatureIntact = (c2paLayer.signatureValid == true && c2paLayer.assetBindingValid == true)
        if c2paLayer.hasManifest && c2paSignatureIntact && c2paLayer.status == .validTrusted {
            if c2paLayer.hasAIGeneratedAssertion {
                conclusions.append(.trustedC2PAAIGenerated)
            }
            if c2paLayer.hasAIEditedAssertion {
                conclusions.append(.trustedC2PAAIEdited)
            }
        } else if [.validUntrustedIssuer, .validOfflineIncomplete, .invalidTampered, .parseError].contains(c2paLayer.status) {
            // Retain the assertions in c2paLayer without elevating them to trusted conclusions.
            conclusions.append(.provenanceAnomalyOrIncomplete)
        }

        if metaLayer.hasUnverifiedAIClaim || !aigc.records.isEmpty {
            conclusions.append(.unverifiedAIMetadataClaim)
        }

        if wmResults.contains(where: { $0.status == .detected }) {
            conclusions.append(.supportedWatermarkDetected)
        }

        if statsLayer?.hasAuxiliaryAnomaly == true {
            conclusions.append(.suspiciousStatisticalClues)
        }

        if aigc.hasUnreadableData || aigc.hasConflictingClaims {
            conclusions.append(.insufficientDetectionCapability)
        }
        if conclusions.isEmpty {
            conclusions.append(.noAIEvidenceFound)
            if wmResults.contains(where: { $0.status == .unavailable }) {
                conclusions.append(.insufficientDetectionCapability)
            }
        }

        let coverage: [String] = [
            L("A · EXIF / IPTC / XMP / PNG 文本声明"),
            L("B · C2PA 内容凭证（c2pa-rs {0} · {1}）", c2paLayer.c2paSDKVersion,
              options.allowOnlineC2PACertChecks ? L("允许联机") : L("离线")),
            L("C · GB 45438—2025 生成与传播声明"),
            L("D · 可见水印 OCR（{0}）", options.runVisibleWatermarkOCR ? L("已启用") : L("跳过")),
            L("E · vDSP 辅助统计（{0}）", options.runStatisticalClues ? L("已启用") : L("跳过")),
            L("F · SynthID（需手动验证）")
        ]

        let caveats = [
            L("未发现 AI 生成证据不等于确认该图像由人类拍摄或创作（元数据和凭证可能在传播中被清除）。"),
            L("存在有效的 C2PA 签名仅证明资产在签发后的完整性和签发者身份，不代表图像描绘的现实事件必然真实。"),
            L("普通 EXIF / XMP / PNG 文本声明可被任意软件改写，不等同于密码学签名凭证。")
        ]

        let elapsedMs = Int(((CFAbsoluteTimeGetCurrent() - start) * 1000.0).rounded())
        return ForensicsAuditReport(
            format: loaded.info.format.rawValue,
            width: loaded.info.width,
            height: loaded.info.height,
            byteCount: loaded.info.byteCount,
            conclusions: conclusions,
            conclusionLabels: conclusions.map(\.displayName),
            metadataLayer: metaLayer,
            c2paLayer: c2paLayer,
            aigcLayer: aigc,
            watermarkLayer: wmResults,
            statisticalLayer: statsLayer,
            detectionCoverage: coverage,
            caveats: caveats,
            elapsedMs: elapsedMs
        )
    }
}
