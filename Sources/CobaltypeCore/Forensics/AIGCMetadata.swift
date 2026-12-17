import Foundation
import ImageIO

/// GB 45438—2025, Appendix E. These are the file's claims, not confidence scores.
public enum AIGCLabel: String, Codable, Sendable {
    case generated = "1"
    case possible = "2"
    case suspected = "3"

    public var displayName: String {
        switch self {
        case .generated: L("属于 AI 生成合成内容")
        case .possible: L("可能为 AI 生成合成内容")
        case .suspected: L("疑似为 AI 生成合成内容")
        }
    }
}

public struct AIGCDeclaration: Codable, Equatable, Sendable {
    public let source: String
    public let label: AIGCLabel
    public let contentProducer: String?
    public let produceID: String?
    public let contentPropagator: String?
    public let propagateID: String?
    public let producerTool: String?
    public let propagatorTool: String?
    public let hasReservedCode1: Bool
    public let hasReservedCode2: Bool

    enum CodingKeys: String, CodingKey {
        case source, label
        case contentProducer = "content_producer"
        case produceID = "produce_id"
        case contentPropagator = "content_propagator"
        case propagateID = "propagate_id"
        case producerTool = "producer_tool"
        case propagatorTool = "propagator_tool"
        case hasReservedCode1 = "has_reserved_code_1"
        case hasReservedCode2 = "has_reserved_code_2"
    }

    public var displayFields: [(key: String, value: String)] {
        var fields = [(L("文件声明"), "\(label.rawValue) · \(label.displayName)"), (L("标识位置"), source)]
        if let contentProducer { fields.append((L("生成服务方"), attributed(contentProducer, producerTool))) }
        if let produceID { fields.append((L("制作编号"), produceID)) }
        if let contentPropagator { fields.append((L("传播服务方"), attributed(contentPropagator, propagatorTool))) }
        if let propagateID { fields.append((L("传播编号"), propagateID)) }
        return fields
    }

    private func attributed(_ name: String, _ tool: String?) -> String {
        guard let tool, name != tool else { return name }
        return "\(name) · \(tool)"
    }
}

public struct AIGCMetadataReport: Codable, Equatable, Sendable {
    public internal(set) var records: [AIGCDeclaration] = []
    public internal(set) var hasUnreadableData = false
    public internal(set) var hasConflictingClaims = false
    public let verification: String

    init() { verification = "unverified" }

    enum CodingKeys: String, CodingKey {
        case records, verification
        case hasUnreadableData = "has_unreadable_data"
        case hasConflictingClaims = "has_conflicting_claims"
    }

    public var notices: [String] {
        var messages: [String] = []
        if hasConflictingClaims { messages.append(L("多条声明的标签或生成方不一致，请逐条核对。")) }
        if hasUnreadableData { messages.append(L("部分 AIGC 标识无法解析或超出读取限制。")) }
        if !records.isEmpty { messages.append(L("文件声明可被改写，未验证服务方身份或预留校验码。")) }
        if messages.isEmpty { messages.append(L("未读到 AIGC 文件声明。")) }
        return messages
    }
}

/// Read only recognized carriers. Never search arbitrary image bytes, prompts or JUMBF for JSON.
struct AIGCMetadata {
    private var report = AIGCMetadataReport()
    private var remaining = 1_048_576
    private static let maxRecords = 16

    static func scan(data: Data, chunks: [PNGTextChunk], xmp: String?, properties: [CFString: Any]?) -> AIGCMetadataReport {
        var reader = Self()
        reader.readJPEG(data)
        for chunk in chunks {
            let key = chunk.keyword.lowercased()
            if key.contains("aigc") {
                reader.readJSON(chunk.text, source: "PNG.\(chunk.chunkType)", named: true)
            } else if ["comment", "description", "source", "software"].contains(key) {
                reader.readWrapped(chunk.text, source: "PNG.\(key)")
            } else if key.contains("xmp"), chunk.text != xmp {
                reader.readXMP(chunk.text)
            }
        }

        if let xmp { reader.readXMP(xmp) }
        if let exif = properties?[kCGImagePropertyExifDictionary] as? [CFString: Any],
           let comment = exif[kCGImagePropertyExifUserComment] as? String {
            reader.readWrapped(comment, source: "EXIF.UserComment")
        }
        if let tiff = properties?[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            if let desc = tiff[kCGImagePropertyTIFFImageDescription] as? String {
                reader.readWrapped(desc, source: "TIFF.ImageDescription")
            }
            if let sw = tiff[kCGImagePropertyTIFFSoftware] as? String {
                reader.readWrapped(sw, source: "TIFF.Software")
            }
        }
        let records = reader.report.records
        let producers = records.compactMap { $0.producerTool ?? $0.contentProducer }
        reader.report.hasConflictingClaims = Set(records.map(\.label)).count > 1 || Set(producers).count > 1
        return reader.report
    }

    static func isWrapped(_ text: String) -> Bool {
        let prefix = text.prefix(128).trimmingCharacters(in: .whitespacesAndNewlines)
        return prefix.hasPrefix("{") && text.contains("\"AIGC\"")
    }

    private mutating func readWrapped(_ text: String, source: String) {
        if Self.isWrapped(text) { readJSON(text, source: source, named: false) }
    }

    private mutating func readJSON(_ text: String, source: String, named: Bool) {
        let length = text.utf8.count
        guard length <= 65_536, length <= remaining, report.records.count < Self.maxRecords else {
            report.hasUnreadableData = true
            return
        }
        remaining -= length
        guard let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
              let fields = (object["AIGC"] as? [String: Any]) ?? (named && object["AIGC"] == nil ? object : nil),
              let raw = fields["Label"] as? String, let label = AIGCLabel(rawValue: raw) else {
            report.hasUnreadableData = true
            return
        }

        // Reject control characters, bidi overrides and oversized values before UI/terminal rendering.
        func field(_ key: String) -> String? {
            guard let value = fields[key] else { return nil }
            guard let text = value as? String, text.utf8.count <= 512,
                  text.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil else {
                report.hasUnreadableData = true
                return nil
            }
            return text.isEmpty ? nil : text
        }
        let producer = field("ContentProducer"), propagator = field("ContentPropagator")
        let record = AIGCDeclaration(
            source: source, label: label, contentProducer: producer, produceID: field("ProduceID"),
            contentPropagator: propagator, propagateID: field("PropagateID"),
            producerTool: producer.flatMap(AIAttribution.platform),
            propagatorTool: propagator.flatMap(AIAttribution.platform),
            hasReservedCode1: (fields["ReservedCode1"] as? String)?.isEmpty == false,
            hasReservedCode2: (fields["ReservedCode2"] as? String)?.isEmpty == false
        )
        if !report.records.contains(record) { report.records.append(record) }
    }

    private mutating func readJPEG(_ data: Data) {
        guard data.starts(with: [0xff, 0xd8]) else { return }
        var pos = data.startIndex + 2
        while pos < data.endIndex, data[pos] == 0xff {
            while pos < data.endIndex, data[pos] == 0xff { pos += 1 }
            guard pos < data.endIndex else { return }
            let marker = data[pos]
            pos += 1
            if marker == 0xda || marker == 0xd9 { return } // SOS / EOI
            if marker == 0x01 || (0xd0...0xd7).contains(marker) { continue }
            guard data.endIndex - pos >= 2 else { return }
            let length = Int(data[pos]) * 256 + Int(data[pos + 1])
            guard length >= 2, length <= data.endIndex - pos else { return }
            let start = pos + 2
            pos += length
            guard marker == 0xeb || marker == 0xfe else { continue }
            let payload = data[start..<pos]
            guard !payload.starts(with: [0x4a, 0x50]), // JPEG XT / JUMBF
                  payload.range(of: Data("AIGC".utf8)) != nil else { continue }
            let named = payload.starts(with: "AIGC".utf8)
            let source = marker == 0xeb ? "JPEG.APP11" : "JPEG.COM"
            guard let begin = payload.firstIndex(of: 0x7b),
                  let text = String(data: payload[begin...], encoding: .utf8) else {
                if named || marker == 0xeb { report.hasUnreadableData = true }
                continue
            }
            let value = text.trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
            if named {
                readJSON(value, source: source, named: true)
            } else if payload[..<begin].allSatisfy({ [9, 10, 13, 32].contains($0) }) {
                readWrapped(value, source: source)
            }
        }
    }

    private mutating func readXMP(_ xml: String) {
        guard xml.localizedCaseInsensitiveContains("aigc") else { return }
        guard xml.utf8.count <= remaining, !xml.contains("<!DOCTYPE"), !xml.contains("<!ENTITY") else {
            report.hasUnreadableData = true
            return
        }
        remaining -= xml.utf8.count
        let parser = XMLParser(data: Data(xml.utf8))
        let delegate = XMPFields()
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        guard parser.parse() else { report.hasUnreadableData = true; return }
        for value in delegate.values { readJSON(value, source: "XMP.AIGC", named: true) }
    }

    private final class XMPFields: NSObject, XMLParserDelegate {
        var values: [String] = []
        var value: String?

        private func matches(_ name: String) -> Bool {
            name.split(separator: ":").last?.lowercased().contains("aigc") == true
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String]) {
            for (key, text) in attributeDict where matches(key) && !key.hasPrefix("xmlns:") {
                values.append(text)
            }
            if matches(elementName) { value = "" }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { value?.append(string) }
        func parser(_ parser: XMLParser, foundCDATA data: Data) { value?.append(String(decoding: data, as: UTF8.self)) }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            if matches(elementName), let value {
                values.append(value)
                self.value = nil
            }
        }
    }
}
