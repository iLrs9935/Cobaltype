import CobaltypeCore
import SwiftUI
import UniformTypeIdentifiers

/// Clean, restrained dinggao.design studio empty state: pure #FFFFFF 16pt card on #F8F9FB stage,
/// 1px hairline border, monochrome #111111 8pt rounded-rect primary CTA + outlined secondary CTA.
struct DropZoneView: View {
    @Bindable var viewModel: WorkspaceViewModel
    @State private var isDropTargeted = false

    var body: some View {
        ZStack {
            CobaltypeTheme.stageBackground
                .ignoresSafeArea()

            VStack(spacing: 20) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(CobaltypeTheme.editorialIceTint)
                        .frame(width: 56, height: 56)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(CobaltypeTheme.editorialIceBorder, lineWidth: 0.9)
                        )

                    Image(systemName: isDropTargeted ? "arrow.down.to.line" : "photo.on.rectangle.angled")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(CobaltypeTheme.editorialCobalt)
                }

                VStack(spacing: 6) {
                    Text(isDropTargeted ? L("松开以导入图片") : L("拖入图片开始处理"))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)

                    Text(L("支持 PNG、JPEG、HEIC、AVIF、WebP、TIFF 与 RAW"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(CobaltypeTheme.inkMuted)
                }

                // Crisp 40pt 8pt-radius studio buttons (zero capsules)
                HStack(spacing: 10) {
                    StudioButton(style: .primary, height: .cta) {
                        viewModel.openFilePicker()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text(L("选择图片"))
                                .font(.system(size: 13, weight: .medium))
                        }
                    }

                    StudioButton(style: .outline, height: .cta) {
                        viewModel.pasteFromClipboard()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 12.5, weight: .medium))
                            Text(L("粘贴剪贴板"))
                                .font(.system(size: 13, weight: .medium))
                        }
                    }
                }
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 36)
            .background(
                RoundedRectangle(cornerRadius: CobaltypeTheme.radiusModal, style: .continuous)
                    .fill(CobaltypeTheme.elevatedSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusModal, style: .continuous)
                            .strokeBorder(
                                isDropTargeted ? CobaltypeTheme.signalSky : CobaltypeTheme.hairline,
                                lineWidth: isDropTargeted ? 1.5 : 1
                            )
                    )
                    .shadow(color: .black.opacity(0.05), radius: 18, y: 6)
            )
            .scaleEffect(isDropTargeted ? 1.015 : 1.0)
            .animation(CobaltypeTheme.snapSpring, value: isDropTargeted)
            .padding(32)
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers, viewModel: viewModel)
        }
    }
}

/// Shared drag-and-drop loader supporting Finder file URLs and raw dragged images.
@MainActor
func handleDrop(providers: [NSItemProvider], viewModel: WorkspaceViewModel) -> Bool {
    guard !providers.isEmpty else { return false }

    let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
    if !fileProviders.isEmpty {
        Task {
            var collected: [URL] = []
            for provider in fileProviders {
                if let url = await loadFileURL(from: provider) {
                    collected.append(url)
                }
            }
            if !collected.isEmpty {
                viewModel.importURLs(collected)
            }
        }
        return true
    }

    let imageProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
    if !imageProviders.isEmpty {
        Task {
            for (idx, provider) in imageProviders.enumerated() {
                if let data = await loadImageData(from: provider) {
                    viewModel.importRawData(data, fileName: L("拖入图片_{0}.png", idx + 1))
                }
            }
        }
        return true
    }

    return false
}

@MainActor
private func loadFileURL(from provider: NSItemProvider) async -> URL? {
    await withCheckedContinuation { continuation in
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                continuation.resume(returning: url)
            } else if let url = item as? URL {
                continuation.resume(returning: url)
            } else if let str = item as? String, let url = URL(string: str) {
                continuation.resume(returning: url)
            } else {
                continuation.resume(returning: nil)
            }
        }
    }
}

@MainActor
private func loadImageData(from provider: NSItemProvider) async -> Data? {
    await withCheckedContinuation { continuation in
        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
            continuation.resume(returning: data)
        }
    }
}
