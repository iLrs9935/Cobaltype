import CoreGraphics
import Foundation
import ImageIO
import zlib

/// Granular metadata retention policy separating privacy-sensitive fields (GPS, serial numbers,
/// MakerNotes, embedded thumbnails) from legal/provenance declarations (copyright, IPTC rights,
/// XMP DigitalSourceType, AI generation declarations, C2PA markers).
public enum MetadataPolicy: String, CaseIterable, Sendable, Codable, Identifiable {
    /// Keep all supported metadata dictionaries (EXIF, TIFF, IPTC, GPS, XMP, PNG text chunks).
    case keepAll = "keep_all"
    /// Strip privacy-sensitive metadata (GPS, device serials, MakerApple, thumbnails, user comments)
    /// while preserving color profiles, orientation, copyright, and AI/provenance declarations.
    case stripPrivacyOnly = "strip_privacy"
    /// Strip bulky camera/editing metadata while preserving ICC color profile, orientation,
    /// copyright/rights, and AI provenance declarations. Recommended default for publishing.
    case stripAllExceptColorAndProvenance = "preserve_provenance"
    /// Strip all metadata except ICC color profile and upright orientation (maximum byte savings).
    case stripAll = "strip_all"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .keepAll: return L("保留全部元数据")
        case .stripPrivacyOnly: return L("仅清理隐私信息")
        case .stripAllExceptColorAndProvenance: return L("精简并保留来源声明")
        case .stripAll: return L("仅保留色彩配置")
        }
    }

    /// Reusing the source bytes must never bypass a requested metadata removal.
    func permitsOriginal(_ image: LoadedImage) -> Bool {
        guard self != .keepAll else { return true }
        if image.info.hasPrivacyMetadata { return false }
        if self == .stripAll && image.info.hasProvenanceMetadata { return false }
        return MetadataProcessor.filterPNGTextChunks(image.pngTextChunks, policy: self).count == image.pngTextChunks.count
    }

    /// Parse CLI/MCP string alias into a `MetadataPolicy`.
    public static func parse(_ raw: String) -> MetadataPolicy? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "keep_all", "keep", "all":
            return .keepAll
        case "strip_privacy", "privacy", "privacy_only":
            return .stripPrivacyOnly
        case "preserve_provenance", "provenance", "safe", "default":
            return .stripAllExceptColorAndProvenance
        case "strip_all", "strip", "none":
            return .stripAll
        default:
            return nil
        }
    }

    /// Backwards-compatible mapping from legacy `stripMetadata: Bool`.
    public static func fromLegacyStripFlag(_ stripMetadata: Bool) -> MetadataPolicy {
        stripMetadata ? .stripAllExceptColorAndProvenance : .keepAll
    }
}

/// Decoded PNG text chunk (`tEXt`, `zTXt`, or `iTXt`).
public struct PNGTextChunk: Equatable, Hashable, Sendable, Codable {
    public let chunkType: String
    public let keyword: String
    public let text: String
    public let languageTag: String?
    public let translatedKeyword: String?

    public init(
        chunkType: String,
        keyword: String,
        text: String,
        languageTag: String? = nil,
        translatedKeyword: String? = nil
    ) {
        self.chunkType = chunkType
        self.keyword = keyword
        self.text = text
        self.languageTag = languageTag
        self.translatedKeyword = translatedKeyword
    }

    /// Whether this chunk carries legal/copyright or AI provenance declarations.
    public var isProvenanceRelated: Bool {
        let k = keyword.lowercased()
        let v = text.lowercased()
        if k.contains("aigc") || k.contains("xmp") || k.contains("copyright") || k.contains("credit") || k.contains("source")
            || k.contains("parameters") || k.contains("prompt") || k.contains("workflow")
            || k.contains("comment") || k.contains("description") || k.contains("software")
            || k.contains("generation") || k.contains("c2pa") || k.contains("digital") {
            return true
        }
        return v.contains("digitalsourcetype") || v.contains("trainedalgorithmicmedia") || v.contains("c2pa")
    }
}

/// Summary of privacy-sensitive vs provenance-related metadata detected in an image.
public struct MetadataAuditSummary: Equatable, Sendable, Codable {
    public let hasGPS: Bool
    public let hasDeviceSerial: Bool
    public let hasMakerNotes: Bool
    public let hasEmbeddedThumbnail: Bool
    public let hasCameraModel: Bool
    public let hasAuthorOrArtist: Bool
    public let privacyFields: [String]

    public let hasCopyright: Bool
    public let hasDigitalSourceType: Bool
    public let hasAIDeclarationText: Bool
    public let hasC2PAContainerMarker: Bool
    public let provenanceFields: [String]

    public var hasPrivacyMetadata: Bool {
        !privacyFields.isEmpty
    }

    public var hasProvenanceMetadata: Bool {
        !provenanceFields.isEmpty || hasC2PAContainerMarker
    }

    enum CodingKeys: String, CodingKey {
        case hasGPS = "has_gps"
        case hasDeviceSerial = "has_device_serial"
        case hasMakerNotes = "has_maker_notes"
        case hasEmbeddedThumbnail = "has_embedded_thumbnail"
        case hasCameraModel = "has_camera_model"
        case hasAuthorOrArtist = "has_author_or_artist"
        case privacyFields = "privacy_fields"
        case hasCopyright = "has_copyright"
        case hasDigitalSourceType = "has_digital_source_type"
        case hasAIDeclarationText = "has_ai_declaration_text"
        case hasC2PAContainerMarker = "has_c2pa_container_marker"
        case provenanceFields = "provenance_fields"
    }
}

/// Advisory emitted whenever an operation modifies an image carrying C2PA or provenance metadata.
public struct ProvenanceImpactAdvisory: Equatable, Sendable, Codable {
    public let sourceHadC2PA: Bool
    public let c2paInvalidatedByEdit: Bool
    public let preservedDeclarations: [String]
    public let warnings: [String]

    public init(
        sourceHadC2PA: Bool,
        c2paInvalidatedByEdit: Bool,
        preservedDeclarations: [String] = [],
        warnings: [String] = []
    ) {
        self.sourceHadC2PA = sourceHadC2PA
        self.c2paInvalidatedByEdit = c2paInvalidatedByEdit
        self.preservedDeclarations = preservedDeclarations
        self.warnings = warnings
    }

    enum CodingKeys: String, CodingKey {
        case sourceHadC2PA = "source_had_c2pa"
        case c2paInvalidatedByEdit = "c2pa_invalidated_by_edit"
        case preservedDeclarations = "preserved_declarations"
        case warnings
    }
}

/// Utilities for filtering ImageIO metadata according to `MetadataPolicy` and inspecting raw container chunks.
public enum MetadataProcessor {
    private static let pngSignature: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]

    /// Inspect ImageIO properties + raw container bytes to classify privacy vs provenance metadata.
    public static func inspect(
        rawData: Data,
        properties: [CFString: Any]?,
        pngTextChunks: [PNGTextChunk]? = nil,
        xmpString: String? = nil
    ) -> MetadataAuditSummary {
        var privacyFields: [String] = []
        var provenanceFields: [String] = []

        var hasGPS = false
        var hasDeviceSerial = false
        var hasMakerNotes = false
        var hasThumbnail = false
        var hasCameraModel = false
        var hasAuthor = false

        var hasCopyright = false
        var hasDigitalSourceType = false
        var hasAIDeclaration = false

        if let props = properties {
            if let gps = props[kCGImagePropertyGPSDictionary] as? [AnyHashable: Any], !gps.isEmpty {
                hasGPS = true
                privacyFields.append("GPS")
            }
            if let maker = props[kCGImagePropertyMakerAppleDictionary] as? [AnyHashable: Any], !maker.isEmpty {
                hasMakerNotes = true
                privacyFields.append("MakerApple")
            }
            if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                if exif[kCGImagePropertyExifBodySerialNumber] != nil || exif[kCGImagePropertyExifLensSerialNumber] != nil {
                    hasDeviceSerial = true
                    privacyFields.append("EXIF.SerialNumber")
                }
                if exif[kCGImagePropertyExifCameraOwnerName] != nil {
                    hasAuthor = true
                    privacyFields.append("EXIF.CameraOwnerName")
                }
                if exif[kCGImagePropertyExifMakerNote] != nil {
                    hasMakerNotes = true
                    privacyFields.append("EXIF.MakerNote")
                }
                if exif[kCGImagePropertyExifUserComment] != nil {
                    privacyFields.append("EXIF.UserComment")
                }
            }
            if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                if tiff[kCGImagePropertyTIFFMake] != nil || tiff[kCGImagePropertyTIFFModel] != nil {
                    hasCameraModel = true
                    privacyFields.append("TIFF.CameraModel")
                }
                if tiff[kCGImagePropertyTIFFArtist] != nil {
                    hasAuthor = true
                    privacyFields.append("TIFF.Artist")
                }
                if tiff[kCGImagePropertyTIFFHostComputer] != nil {
                    privacyFields.append("TIFF.HostComputer")
                }
                if let copyright = tiff[kCGImagePropertyTIFFCopyright] as? String, !copyright.isEmpty {
                    hasCopyright = true
                    provenanceFields.append("TIFF.Copyright")
                }
                if let software = tiff[kCGImagePropertyTIFFSoftware] as? String, isAISoftware(software) {
                    hasAIDeclaration = true
                    provenanceFields.append("TIFF.Software(AI)")
                }
            }
            if let iptc = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any] {
                if let notice = iptc[kCGImagePropertyIPTCCopyrightNotice] as? String, !notice.isEmpty {
                    hasCopyright = true
                    provenanceFields.append("IPTC.CopyrightNotice")
                }
                if let credit = iptc[kCGImagePropertyIPTCCredit] as? String, !credit.isEmpty {
                    provenanceFields.append("IPTC.Credit")
                }
                if let source = iptc[kCGImagePropertyIPTCSource] as? String, !source.isEmpty {
                    provenanceFields.append("IPTC.Source")
                }
                if let dst = (iptc[kCGImagePropertyIPTCExtDigitalSourceType] as? String)
                    ?? (iptc["DigitalSourceType" as CFString] as? String), !dst.isEmpty {
                    hasDigitalSourceType = true
                    provenanceFields.append("IPTC.DigitalSourceType")
                    if containsAIMarker(dst) {
                        hasAIDeclaration = true
                    }
                }
            }
            if let exifAux = props[kCGImagePropertyExifAuxDictionary] as? [CFString: Any] {
                if exifAux[kCGImagePropertyExifAuxSerialNumber] != nil {
                    hasDeviceSerial = true
                    privacyFields.append("ExifAux.SerialNumber")
                }
            }
            if props["Thumbnail" as CFString] != nil || detectEmbeddedJPEGThumbnail(in: rawData) {
                hasThumbnail = true
                privacyFields.append("EmbeddedThumbnail")
            }
        }

        let xmp = xmpString ?? extractRawXMPString(from: rawData)
        if let xmp, !xmp.isEmpty {
            let low = xmp.lowercased()
            if low.contains("digitalsourcetype") {
                hasDigitalSourceType = true
                provenanceFields.append("XMP.DigitalSourceType")
            }
            if low.contains("trainedalgorithmicmedia") || low.contains("compositewithtrainedalgorithmicmedia")
                || low.contains("algorithmicallyenhanced") || low.contains("generative") {
                hasAIDeclaration = true
                provenanceFields.append("XMP.AIDeclaration")
            }
            if low.contains("dc:rights") || low.contains("xmpRights".lowercased()) || low.contains("copyright") {
                hasCopyright = true
                provenanceFields.append("XMP.Rights")
            }
        }

        let chunks = pngTextChunks ?? extractPNGTextChunks(from: rawData)
        for chunk in chunks {
            let k = chunk.keyword.lowercased()
            if k.contains("aigc") || AIGCMetadata.isWrapped(chunk.text) { continue }
            if k == "parameters" || k == "prompt" || k == "workflow" || containsAIMarker(chunk.text)
                || (["software", "source"].contains(k) && isAISoftware(chunk.text)) {
                hasAIDeclaration = true
                provenanceFields.append("PNG.\(chunk.keyword)")
            } else if k == "copyright" || k == "author" {
                hasCopyright = true
                provenanceFields.append("PNG.\(chunk.keyword)")
            }
        }

        let aigc = AIGCMetadata.scan(data: rawData, chunks: chunks, xmp: xmp, properties: properties)
        if !aigc.records.isEmpty {
            hasAIDeclaration = true
            provenanceFields.append("AIGC")
        }
        let hasC2PA = detectC2PAMarker(in: rawData)
        if hasC2PA {
            provenanceFields.append("C2PA.JUMBF")
        }

        return MetadataAuditSummary(
            hasGPS: hasGPS,
            hasDeviceSerial: hasDeviceSerial,
            hasMakerNotes: hasMakerNotes,
            hasEmbeddedThumbnail: hasThumbnail,
            hasCameraModel: hasCameraModel,
            hasAuthorOrArtist: hasAuthor,
            privacyFields: Array(Set(privacyFields)).sorted(),
            hasCopyright: hasCopyright,
            hasDigitalSourceType: hasDigitalSourceType,
            hasAIDeclarationText: hasAIDeclaration,
            hasC2PAContainerMarker: hasC2PA,
            provenanceFields: Array(Set(provenanceFields)).sorted()
        )
    }

    /// Filter an ImageIO metadata dictionary according to `MetadataPolicy`.
    /// Always resets orientation to 1 because `CobaltypeCore` renders upright pixels before encoding.
    public static func filterImageIOProperties(
        _ rawProperties: [CFString: Any]?,
        policy: MetadataPolicy
    ) -> [CFString: Any]? {
        guard let props = rawProperties, policy != .stripAll else {
            return nil
        }

        switch policy {
        case .keepAll:
            var out: [CFString: Any] = [:]
            let allowed: [CFString] = [
                kCGImagePropertyExifDictionary,
                kCGImagePropertyGPSDictionary,
                kCGImagePropertyIPTCDictionary,
                kCGImagePropertyTIFFDictionary
            ]
            for key in allowed {
                if var sub = props[key] as? [CFString: Any] {
                    if key == kCGImagePropertyTIFFDictionary {
                        sub[kCGImagePropertyTIFFOrientation] = 1
                    }
                    out[key] = sub
                }
            }
            return out.isEmpty ? nil : out

        case .stripPrivacyOnly:
            var out: [CFString: Any] = [:]
            // Never copy GPS, MakerApple, ExifAux serials
            if var exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                exif.removeValue(forKey: kCGImagePropertyExifBodySerialNumber)
                exif.removeValue(forKey: kCGImagePropertyExifLensSerialNumber)
                exif.removeValue(forKey: kCGImagePropertyExifCameraOwnerName)
                exif.removeValue(forKey: kCGImagePropertyExifMakerNote)
                exif.removeValue(forKey: kCGImagePropertyExifUserComment)
                if !exif.isEmpty { out[kCGImagePropertyExifDictionary] = exif }
            }
            if var tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                tiff.removeValue(forKey: kCGImagePropertyTIFFHostComputer)
                tiff.removeValue(forKey: kCGImagePropertyTIFFArtist)
                tiff.removeValue(forKey: kCGImagePropertyTIFFMake)
                tiff.removeValue(forKey: kCGImagePropertyTIFFModel)
                tiff[kCGImagePropertyTIFFOrientation] = 1
                if !tiff.isEmpty { out[kCGImagePropertyTIFFDictionary] = tiff }
            }
            if let iptc = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any], !iptc.isEmpty {
                out[kCGImagePropertyIPTCDictionary] = iptc
            }
            return out.isEmpty ? nil : out

        case .stripAllExceptColorAndProvenance:
            var out: [CFString: Any] = [:]
            if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                var keptTiff: [CFString: Any] = [:]
                if let copyright = tiff[kCGImagePropertyTIFFCopyright] {
                    keptTiff[kCGImagePropertyTIFFCopyright] = copyright
                }
                if let software = tiff[kCGImagePropertyTIFFSoftware] as? String, isAISoftware(software) {
                    keptTiff[kCGImagePropertyTIFFSoftware] = software
                }
                if !keptTiff.isEmpty {
                    keptTiff[kCGImagePropertyTIFFOrientation] = 1
                    out[kCGImagePropertyTIFFDictionary] = keptTiff
                }
            }
            if let iptc = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any] {
                var keptIPTC: [CFString: Any] = [:]
                let provenanceKeys: [CFString] = [
                    kCGImagePropertyIPTCCopyrightNotice,
                    kCGImagePropertyIPTCCredit,
                    kCGImagePropertyIPTCSource,
                    kCGImagePropertyIPTCExtDigitalSourceType,
                    "DigitalSourceType" as CFString
                ]
                for key in provenanceKeys {
                    if let val = iptc[key] {
                        keptIPTC[key] = val
                    }
                }
                if !keptIPTC.isEmpty {
                    out[kCGImagePropertyIPTCDictionary] = keptIPTC
                }
            }
            return out.isEmpty ? nil : out

        case .stripAll:
            return nil
        }
    }

    /// Filter PNG text chunks to keep provenance/copyright/AI declarations while dropping privacy notes.
    public static func filterPNGTextChunks(
        _ chunks: [PNGTextChunk],
        policy: MetadataPolicy
    ) -> [PNGTextChunk] {
        switch policy {
        case .keepAll:
            return chunks
        case .stripPrivacyOnly, .stripAllExceptColorAndProvenance:
            return chunks.filter { $0.isProvenanceRelated }
        case .stripAll:
            return []
        }
    }

    /// Build a provenance impact advisory when mutating pixels or stripping metadata on an image.
    public static func buildProvenanceAdvisory(
        sourceHasC2PA: Bool,
        pixelsOrBitstreamChanged: Bool,
        policy: MetadataPolicy,
        preservedDeclarations: [String] = []
    ) -> ProvenanceImpactAdvisory {
        var warnings: [String] = []
        let invalidated = sourceHasC2PA && (pixelsOrBitstreamChanged || policy == .stripAll)
        if invalidated {
            warnings.append(L("原图包含 C2PA 内容凭证；本次像素或容器修改会使原有密码学签名失效。Cobaltype 不会将已失效的旧签名伪装为有效凭证复制到新文件中。"))
        }
        if policy == .stripAll && !preservedDeclarations.isEmpty {
            warnings.append(L("已选择 strip_all 策略，版权与来源声明元数据未被保留。"))
        }
        return ProvenanceImpactAdvisory(
            sourceHadC2PA: sourceHasC2PA,
            c2paInvalidatedByEdit: invalidated,
            preservedDeclarations: preservedDeclarations,
            warnings: warnings
        )
    }

    // MARK: - Container Scanners (PNG Chunks, XMP, C2PA Marker, Embedded Thumbnail)

    /// Parse all `tEXt`, `zTXt`, and `iTXt` chunks from a PNG file.
    public static func extractPNGTextChunks(from data: Data) -> [PNGTextChunk] {
        let bytes = [UInt8](data)
        let n = bytes.count
        guard n > 8, Array(bytes[0..<8]) == pngSignature else { return [] }

        var chunks: [PNGTextChunk] = []
        var pos = 8
        while pos + 12 <= n {
            let len = Int(readUInt32BE(bytes, at: pos))
            let total = 12 + len
            guard len >= 0, pos + total <= n else { break }

            let typeStr = String(bytes: bytes[(pos + 4)..<(pos + 8)], encoding: .ascii) ?? ""
            let payload = Array(bytes[(pos + 8)..<(pos + 8 + len)])

            switch typeStr {
            case "tEXt":
                if let sep = payload.firstIndex(of: 0) {
                    let key = String(bytes: payload[0..<sep], encoding: .isoLatin1) ?? ""
                    let text = String(bytes: payload[(sep + 1)...], encoding: .utf8)
                        ?? String(bytes: payload[(sep + 1)...], encoding: .isoLatin1)
                        ?? ""
                    if !key.isEmpty {
                        chunks.append(PNGTextChunk(chunkType: "tEXt", keyword: key, text: text))
                    }
                }

            case "zTXt":
                if let sep = payload.firstIndex(of: 0), sep + 2 <= payload.count {
                    let key = String(bytes: payload[0..<sep], encoding: .isoLatin1) ?? ""
                    let compMethod = payload[sep + 1]
                    if compMethod == 0,
                       let inflated = zlibDecompress(Array(payload[(sep + 2)...])),
                       let text = String(data: inflated, encoding: .utf8) ?? String(data: inflated, encoding: .isoLatin1) {
                        chunks.append(PNGTextChunk(chunkType: "zTXt", keyword: key, text: text))
                    }
                }

            case "iTXt":
                if let sep1 = payload.firstIndex(of: 0), sep1 + 3 <= payload.count {
                    let key = String(bytes: payload[0..<sep1], encoding: .utf8)
                        ?? String(bytes: payload[0..<sep1], encoding: .isoLatin1)
                        ?? ""
                    let compFlag = payload[sep1 + 1]
                    let compMethod = payload[sep1 + 2]
                    var cursor = sep1 + 3
                    if let sep2 = payload[cursor...].firstIndex(of: 0) {
                        let langTag = String(bytes: payload[cursor..<sep2], encoding: .ascii)
                        cursor = sep2 + 1
                        if cursor <= payload.count, let sep3 = payload[cursor...].firstIndex(of: 0) {
                            let transKey = String(bytes: payload[cursor..<sep3], encoding: .utf8)
                            let textBytes = Array(payload[(sep3 + 1)...])
                            let decodedText: String?
                            if compFlag == 1 && compMethod == 0 {
                                decodedText = zlibDecompress(textBytes).flatMap { String(data: $0, encoding: .utf8) }
                            } else {
                                decodedText = String(bytes: textBytes, encoding: .utf8)
                            }
                            if let text = decodedText, !key.isEmpty {
                                chunks.append(PNGTextChunk(
                                    chunkType: "iTXt",
                                    keyword: key,
                                    text: text,
                                    languageTag: langTag?.isEmpty == true ? nil : langTag,
                                    translatedKeyword: transKey?.isEmpty == true ? nil : transKey
                                ))
                            }
                        }
                    }
                }

            case "IEND":
                return chunks

            default:
                break
            }
            pos += total
        }
        return chunks
    }

    /// Extract raw XMP XML payload from JPEG, PNG, WebP, TIFF, or HEIF/ISOBMFF bytes.
    public static func extractRawXMPString(from data: Data) -> String? {
        let openTag = Data("<x:xmpmeta".utf8)
        let closeTag = Data("</x:xmpmeta>".utf8)
        if let startRange = data.range(of: openTag),
           let endRange = data.range(of: closeTag, in: startRange.lowerBound..<data.endIndex) {
            let slice = data[startRange.lowerBound..<endRange.upperBound]
            if let str = String(data: slice, encoding: .utf8) {
                return str
            }
        }
        let rdfOpen = Data("<rdf:RDF".utf8)
        let rdfClose = Data("</rdf:RDF>".utf8)
        if let startRange = data.range(of: rdfOpen),
           let endRange = data.range(of: rdfClose, in: startRange.lowerBound..<data.endIndex) {
            let slice = data[startRange.lowerBound..<endRange.upperBound]
            if let str = String(data: slice, encoding: .utf8) {
                return str
            }
        }
        return nil
    }

    /// Fast container-level detection of C2PA JUMBF / `caBX` boxes across JPEG, PNG, WebP, HEIC/AVIF.
    public static func detectC2PAMarker(in data: Data) -> Bool {
        guard data.count >= 16 else { return false }
        let markers: [Data] = [
            Data("c2pa".utf8),
            Data("caBX".utf8),
            Data([0x6A, 0x75, 0x6D, 0x62]), // "jumb"
            Data("urn:c2pa:".utf8)
        ]
        // Check for "jumb" + "c2pa" together or explicit PNG caBX chunk or urn:c2pa:
        if data.range(of: Data("caBX".utf8)) != nil {
            return true
        }
        if data.range(of: Data("urn:c2pa:".utf8)) != nil {
            return true
        }
        if data.range(of: markers[2]) != nil && data.range(of: markers[0]) != nil {
            return true
        }
        return false
    }

    /// Detect embedded JPEG thumbnail inside EXIF APP1 (second SOI marker inside APP1 segment).
    public static func detectEmbeddedJPEGThumbnail(in data: Data) -> Bool {
        let bytes = [UInt8](data)
        guard bytes.count > 64, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return false }
        var pos = 2
        while pos + 4 < bytes.count {
            guard bytes[pos] == 0xFF else { break }
            while pos < bytes.count && bytes[pos] == 0xFF { pos += 1 }
            guard pos < bytes.count else { break }
            let marker = bytes[pos]
            pos += 1
            if marker == 0xDA || marker == 0xD9 { break }
            guard pos + 1 < bytes.count else { break }
            let segLen = (Int(bytes[pos]) << 8) | Int(bytes[pos + 1])
            guard segLen >= 2, pos + segLen <= bytes.count else { break }
            if marker == 0xE1 && segLen > 24 {
                // Look for an inner JPEG SOI (FF D8 FF) inside EXIF APP1
                let segEnd = pos + segLen
                var scan = pos + 8
                while scan + 2 < segEnd {
                    if bytes[scan] == 0xFF && bytes[scan + 1] == 0xD8 && bytes[scan + 2] == 0xFF {
                        return true
                    }
                    scan += 1
                }
            }
            pos += segLen
        }
        return false
    }

    private static func isAISoftware(_ text: String) -> Bool {
        containsAIMarker(text) || AIAttribution.platform(in: text) != nil || AIAttribution.model(in: text) != nil
    }

    public static func containsAIMarker(_ text: String) -> Bool {
        let low = text.lowercased()
        let tokens = [
            "trainedalgorithmicmedia",
            "compositewithtrainedalgorithmicmedia",
            "stable diffusion",
            "comfyui",
            "midjourney",
            "dall-e",
            "dall·e",
            "openai",
            "adobe firefly",
            "imagen",
            "flux",
            "novelai",
            "invokeai",
            "automatic1111",
            "ai generated",
            "ai-generated"
        ]
        return tokens.contains { low.contains($0) }
    }

    private static func zlibDecompress(_ input: [UInt8]) -> Data? {
        guard !input.isEmpty else { return Data() }
        var stream = z_stream()
        guard inflateInit_(&stream, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            return nil
        }
        defer { inflateEnd(&stream) }

        var output = Data()
        let chunkSize = 16_384
        var buffer = [UInt8](repeating: 0, count: chunkSize)
        let maxDecompressed = 4 * 1024 * 1024 // 4 MB safety cap

        let ok: Bool = input.withUnsafeBytes { rawIn in
            guard let inBase = rawIn.bindMemory(to: Bytef.self).baseAddress else { return false }
            stream.next_in = UnsafeMutablePointer(mutating: inBase)
            stream.avail_in = uInt(input.count)

            while true {
                let status: Int32 = buffer.withUnsafeMutableBytes { rawOut in
                    guard let outBase = rawOut.bindMemory(to: Bytef.self).baseAddress else { return Z_MEM_ERROR }
                    stream.next_out = outBase
                    stream.avail_out = uInt(chunkSize)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    output.append(contentsOf: buffer[0..<produced])
                    if output.count > maxDecompressed { return false }
                }
                if status == Z_STREAM_END { return true }
                if status != Z_OK { return false }
            }
        }
        return ok ? output : nil
    }

    @inline(__always)
    private static func readUInt32BE(_ bytes: [UInt8], at idx: Int) -> UInt32 {
        (UInt32(bytes[idx]) << 24)
            | (UInt32(bytes[idx + 1]) << 16)
            | (UInt32(bytes[idx + 2]) << 8)
            | UInt32(bytes[idx + 3])
    }
}
