import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import CobaltypeCore

@Suite("AIGC declarations and independent attribution hints")
struct AIGCMetadataTests {
    private let declaration = #"{"AIGC":{"Label":"1","ContentProducer":"Jimeng AI","ProduceID":"P01","ContentPropagator":"Kling AI","PropagateID":"D01","ReservedCode1":"private-material","ReservedCode2":""}}"#
    private let options = ForensicsAuditOptions(runVisibleWatermarkOCR: false, runStatisticalClues: false)

    private func load(_ chunks: [PNGTextChunk]) throws -> LoadedImage {
        let data = try #require(PNGEncoder.encodeLossless(
            rgbaPixels: [UInt8](repeating: 255, count: 16 * 16 * 4), width: 16, height: 16,
            hasEffectiveAlpha: false, isGrayscale: false, exactPalette: nil, iccProfileData: nil,
            isSRGB: true, preservedTextChunks: chunks
        ))
        return try ImageLoader.load(data: data)
    }

    @Test("PNG labels never turn a platform declaration into a trusted signature or expose reserved data")
    func pngReport() throws {
        let chunk = PNGTextChunk(chunkType: "iTXt", keyword: "AIGC", text: declaration)
        let loaded = try load([chunk])
        #expect(loaded.metadataAudit.hasAIDeclarationText && loaded.info.hasProvenanceMetadata)
        #expect(MetadataProcessor.filterPNGTextChunks([chunk], policy: .stripPrivacyOnly) == [chunk])
        #expect(MetadataProcessor.filterPNGTextChunks([chunk], policy: .stripAll).isEmpty)
        let audit = AIForensicsEngine().audit(loaded: loaded, options: options)
        let report = try #require(audit.aigcLayer)
        #expect(report.verification == "unverified")
        #expect(report.records.count == 1)
        let record = try #require(report.records.first)
        #expect(record.label == .generated && record.source == "PNG.iTXt")
        #expect(record.producerTool == "即梦 AI" && record.propagatorTool == "可灵 AI")
        #expect(record.produceID == "P01" && record.propagateID == "D01")
        #expect(record.hasReservedCode1 && !record.hasReservedCode2)
        #expect(audit.conclusions == [.unverifiedAIMetadataClaim])
        #expect(audit.c2paLayer.status == .missing && audit.statisticalLayer == nil)
        let synthID = try #require(audit.watermarkLayer.first { $0.detectorId == "google_synthid_image" })
        #expect(synthID.status == .unavailable && synthID.matchedTextOrSignal == nil)
        #expect(synthID.manualVerificationURL == "https://synthid.com/")
        let encoded = try JSONEncoder().encode(audit)
        #expect(!String(decoding: encoded, as: UTF8.self).contains("private-material"))
        #expect(try JSONDecoder().decode(ForensicsAuditReport.self, from: encoded) == audit)
    }

    @Test("JPEG APP11 is read before SOS and does not conflate AIGC, XMP and C2PA")
    func jpegMarkers() throws {
        let image = try load([]).cgImage
        let jpeg = try #require(ImageIOEncoder.encode(cgImage: image, format: .jpeg, quality: 1, hasEffectiveAlpha: false))
        func segment(_ text: String) -> Data {
            let length = text.utf8.count + 2
            return Data([0xff, 0xeb, UInt8(length >> 8), UInt8(length & 255)]) + Data(text.utf8)
        }
        let app11 = segment("AIGC\0" + declaration + "\0")
        let data = jpeg.prefix(2) + app11 + jpeg.dropFirst(2)
        let loaded = try ImageLoader.load(data: data)
        let report = AIForensicsEngine().audit(loaded: loaded, options: options)
        #expect(loaded.info.hasMetadata && loaded.info.hasProvenanceMetadata && !loaded.info.hasC2PA)
        #expect(report.aigcLayer?.records.first?.source == "JPEG.APP11")
        #expect(report.c2paLayer.status == .missing)
        let header = Data([0xff, 0xd8])
        for payload in [segment("JP" + declaration), Data([0xff, 0xda]) + app11, Data(app11.dropLast(4))] {
            #expect(AIGCMetadata.scan(data: header + payload, chunks: [], xmp: nil, properties: nil).records.isEmpty)
        }
        #expect(AIGCMetadata.scan(data: header + segment(declaration), chunks: [], xmp: nil, properties: nil).records.count == 1)
    }

    @Test("Escaped XMP attributes, CDATA and EXIF keep unknown codes and do not promote a distributor")
    func attribution() throws {
        let json = #"{"AIGC":{"Label":"2","ContentProducer":"009123","ContentPropagator":"豆包"}}"#
        let escaped = json.replacingOccurrences(of: "\"", with: "&quot;")
        let xmp = "<x:xmpmeta xmlns:x='adobe:ns:meta/' xmlns:t='urn:test'><t:node t:AIGC=\"\(escaped)\"/></x:xmpmeta>"
        let loaded = try load([.init(chunkType: "iTXt", keyword: "XML:com.adobe.xmp", text: xmp)])
        let audit = AIForensicsEngine().audit(loaded: loaded, options: options)
        let record = try #require(audit.aigcLayer?.records.first)
        #expect(record.label == .possible && record.contentProducer == "009123")
        #expect(record.producerTool == nil && record.propagatorTool == "豆包")
        #expect(audit.metadataLayer.generatorTool == nil)
        let xml = "<AIGC><![CDATA[\(json)]]></AIGC>"
        let properties: [CFString: Any] = [kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: declaration]]
        let multiple = AIGCMetadata.scan(data: Data(), chunks: [], xmp: xml, properties: properties)
        #expect(multiple.records.count == 2 && multiple.hasConflictingClaims)
    }

    @Test("Conflicting and malformed metadata remain visible without upgrading evidence")
    func invalidFields() throws {
        let chunks = [declaration, #"{"Label":"3","ContentProducer":"Doubao"}"#, #"{"Label":9}"#, "{bad"]
            .map { PNGTextChunk(chunkType: "tEXt", keyword: "AIGC", text: $0) }
        let report = AIGCMetadata.scan(data: Data(), chunks: chunks, xmp: nil, properties: nil)
        #expect(report.records.map(\.label) == [.generated, .suspected])
        #expect(report.hasConflictingClaims && report.hasUnreadableData)
        let malformed = try load([chunks[2]])
        let audit = AIForensicsEngine().audit(loaded: malformed, options: options)
        #expect(audit.conclusions == [.insufficientDetectionCapability])
        let injection = #"{"AIGC":{"Label":"1","ProduceID":"a\u001b[31m"}}"#
        let xmp = "<!DOCTYPE x [<!ENTITY data SYSTEM 'file:///invalid'>]><AIGC>&data;</AIGC>"
        let unsafe = AIGCMetadata.scan(data: Data(), chunks: [.init(chunkType: "iTXt", keyword: "AIGC", text: injection)], xmp: xmp, properties: nil)
        #expect(unsafe.hasUnreadableData && unsafe.records.first?.produceID == nil)
        let oversized = PNGTextChunk(chunkType: "tEXt", keyword: "AIGC", text: String(repeating: "a", count: 70_000))
        #expect(AIGCMetadata.scan(data: Data(), chunks: [oversized], xmp: nil, properties: nil).hasUnreadableData)
    }

    @Test("Match actual marker words, not adjacent text, incidental names or the word SynthID")
    func visibleText() {
        #expect(AIAttribution.visibleMarker(in: ["AI generated", "由 即 夢 ＡＩ 生成"]) == "即梦 AI")
        #expect(AIAttribution.visibleMarker(in: ["可 靈 AI"]) == "可灵 AI")
        #expect(AIAttribution.visibleMarker(in: ["KLiNG AI"]) == "可灵 AI")
        #expect(AIAttribution.visibleMarker(in: ["豆 包 生 成"]) == "豆包")
        #expect(AIAttribution.visibleMarker(in: ["Doubao AI"]) == "豆包")
        #expect(AIAttribution.visibleMarker(in: ["sparkling AI", "红豆包", "SynthID", "AI", "生成"]) == nil)
    }

    @Test("App and model claims are independent, prompts are not app IDs")
    func softwareAndModels() throws {
        let engine = AIForensicsEngine()
        let modelFile = try load([.init(chunkType: "iTXt", keyword: "Software", text: "Seedream 4.0")])
        let modelReport = engine.audit(loaded: modelFile, options: options)
        #expect(modelReport.metadataLayer.modelName == "Seedream" && modelReport.metadataLayer.generatorTool == nil)
        #expect(modelReport.conclusions == [.unverifiedAIMetadataClaim])
        let appFile = try load([.init(chunkType: "iTXt", keyword: "Software", text: "Kling AI")])
        #expect(MetadataProvenanceParser.parse(loaded: appFile).generatorTool == "可灵 AI")
        let comment = try load([.init(chunkType: "iTXt", keyword: "Description", text: "A tutorial about Doubao AI")])
        #expect(MetadataProvenanceParser.parse(loaded: comment).generatorTool == nil)
    }
}
