import AppKit
import CobaltypeCore
import Foundation
import Testing
@testable import CobaltypeApp

@Suite("Workspace output and selection")
@MainActor
struct WorkspaceTests {
    private func sampleItem() throws -> WorkspaceImageItem {
        let size = 128
        let rgba = [UInt8](repeating: 255, count: size * size * 4)
        let cg = try #require(ImageLoader.makeCGImage(
            rgbaPixels: rgba, width: size, height: size, colorSpace: CGColorSpaceCreateDeviceRGB(), hasAlpha: false
        ))
        let data = try #require(ImageIOEncoder.encode(cgImage: cg, format: .png, quality: 1, hasEffectiveAlpha: false))
        let loaded = try ImageLoader.load(data: data)
        let image = NSImage(cgImage: cg, size: .zero)
        return WorkspaceImageItem(sourceURL: nil, fileName: "example.png", loaded: loaded, thumbnail: image, originalPreview: image)
    }

    @Test("A provenance report cannot follow a selection or survive a module switch")
    func provenanceSelection() async throws {
        let model = WorkspaceViewModel()
        model.forensicsRunStats = false
        model.forensicsRunWatermarkOCR = false
        let first = try sampleItem(), second = try sampleItem()
        model.items = [first, second]
        model.selectedItemID = first.id
        model.activeModule = .aiForensics
        await model.forensicsTask?.value
        #expect(model.forensicsReport?.aigcLayer != nil)
        model.selectedItemID = second.id
        #expect(model.forensicsReport == nil && model.forensicsIsAuditing)
        let previous = model.forensicsTask
        model.activeModule = .platformPack
        await previous?.value
        #expect(model.forensicsReport == nil && !model.forensicsIsAuditing)
    }

    @Test("Export and copy require a completed result produced by the selected module")
    func outputIsolation() throws {
        let item = try sampleItem()
        item.result = try CompressionEngine().compress(loaded: item.loaded, options: .init())
        item.state = .completed
        #expect(item.exportData(for: .compress) != nil)
        #expect(item.exportData(for: .privacyRedact) == nil)
        item.result = nil
        item.operationResult = try ImageOperationsEngine().resize(loaded: item.loaded, options: .init(mode: .percentage(0.5)))
        #expect(item.exportData(for: .resize) != nil)
        #expect(item.exportData(for: .privacyRedact) == nil)
        #expect(item.exportData(for: .subjectCutout) == nil)
        item.state = .compressing(progress: 0.3, stage: "test")
        #expect(item.exportData(for: .resize) == nil)
        item.state = .failed("test")
        #expect(item.exportData(for: .resize) == nil)
    }

    @Test("Lossless mode never resizes even if the previous target-size mode had a cap")
    func losslessControls() {
        let model = WorkspaceViewModel()
        model.metadataPolicy = .stripPrivacyOnly
        #expect(model.currentCompressionOptions.effectiveMetadataPolicy == .stripPrivacyOnly)
        model.enableMaxLongEdge = true
        model.mode = .losslessOnly
        #expect(model.currentCompressionOptions.maxLongEdge == nil)
    }

    @Test("Switching images during a scan cannot export a stale result or transfer manual masks")
    func privacySelection() async throws {
        let model = WorkspaceViewModel()
        let first = try sampleItem(), second = try sampleItem()
        model.items = [first, second]
        model.selectedItemID = first.id
        first.result = try CompressionEngine().compress(loaded: first.loaded, options: .init())
        first.state = .completed
        model.activeModule = .privacyRedact
        #expect(model.completedCount == 0)
        model.addManualRedactRegion(.init(x: 30, y: 30, width: 40, height: 40))
        let scan = model.privacyScanTask
        model.selectedItemID = second.id
        #expect(scan?.isCancelled == true)
        await model.privacyScanTask?.value
        await model.processingTasks[second.id]?.value
        #expect(model.redactRegions.allSatisfy { $0.category != .manual })
        #expect(first.exportData(for: .privacyRedact) == nil)
        #expect(second.exportData(for: .privacyRedact) != nil)
    }
}
