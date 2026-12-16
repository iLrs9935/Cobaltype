import CobaltypeCore
import SwiftUI

/// Root native macOS studio workbench matching dinggao.design's crisp 3-column geometry:
/// pure `#FFFFFF` Sidebar | 1px hairline | `#F8F9FB` Stage | 1px hairline | pure `#FFFFFF` Inspector.
struct MainWindowView: View {
    @AppStorage(CobaltypeLanguage.preferenceKey) private var language = CobaltypeLanguage.system
    @Bindable var viewModel: WorkspaceViewModel
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(viewModel: viewModel)
                .navigationSplitViewColumnWidth(min: 224, ideal: 244, max: 280)
        } detail: {
            HStack(spacing: 0) {
                ZStack {
                    if let selected = viewModel.selectedItem {
                        switch viewModel.activeModule {
                        case .transform:
                            CropTransformCanvas(viewModel: viewModel, item: selected)
                        case .privacyRedact:
                            PrivacyRedactCanvas(viewModel: viewModel, item: selected)
                        case .subjectCutout:
                            SubjectCutoutCanvas(viewModel: viewModel, item: selected)
                        case .frameInspector:
                            FrameInspectorCanvas(viewModel: viewModel, item: selected)
                        case .qualityLab:
                            QualityLabCanvas(viewModel: viewModel, item: selected)
                        case .aiForensics:
                            ForensicsDossierView(viewModel: viewModel, item: selected)
                        case .recipeEngine:
                            RecipePipelineView(viewModel: viewModel, item: selected)
                        default:
                            ImageCompareCanvas(viewModel: viewModel, item: selected)
                        }
                    } else {
                        DropZoneView(viewModel: viewModel)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle()
                    .fill(CobaltypeTheme.hairline)
                    .frame(width: 1)

                InspectorPanelView(viewModel: viewModel)
            }
            .overlay(alignment: .bottom) {
                if let toast = viewModel.toast {
                    toastView(toast)
                        .padding(.bottom, 70)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(CobaltypeTheme.snapSpring, value: viewModel.toast)
        }
        .navigationTitle(windowTitle)
        .navigationSubtitle(windowSubtitle)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Picker(L("语言"), selection: $language) {
                        ForEach(CobaltypeLanguage.allCases, id: \.self) { choice in
                            Text(choice.name).tag(choice)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label(L("语言"), systemImage: "globe")
                }
                .help(CobaltypeLanguage.menuTitle)

                Button {
                    viewModel.openFilePicker()
                } label: {
                    Label(L("导入"), systemImage: "plus")
                }
                .help(L("导入图片 (⌘O)"))

                Button {
                    viewModel.pasteFromClipboard()
                } label: {
                    Label(L("粘贴"), systemImage: "doc.on.clipboard")
                }
                .help(L("从剪贴板粘贴图片 (⌘V)"))

                if viewModel.items.count > 1 {
                    Button {
                        viewModel.exportAllImages()
                    } label: {
                        Label(L("批量导出"), systemImage: "square.and.arrow.down.on.square")
                    }
                    .disabled(viewModel.completedCount == 0)
                    .help(L("批量导出全部图片 (⇧⌘E)"))
                }
            }
        }
        .alert(L("操作提示"), isPresented: Binding(
            get: { viewModel.errorAlertMessage != nil },
            set: { if !$0 { viewModel.errorAlertMessage = nil } }
        )) {
            Button(L("好"), role: .cancel) {
                viewModel.errorAlertMessage = nil
            }
        } message: {
            Text(viewModel.errorAlertMessage ?? "")
        }
    }

    private var windowTitle: String {
        if let item = viewModel.selectedItem {
            return item.fileName
        }
        return L("Cobaltype · 钴印")
    }

    private var windowSubtitle: String {
        if let item = viewModel.selectedItem {
            let info = item.loaded.info
            let base = "\(String(info.width)) × \(String(info.height)) · \(FormatHelpers.formatBytes(info.byteCount))"
            if let res = item.result {
                return "\(base) → \(FormatHelpers.formatBytes(res.compressedBytes))"
            }
            if let op = item.operationResult {
                return "\(base) → \(String(op.outputWidth)) × \(String(op.outputHeight)) · \(FormatHelpers.formatBytes(op.outputBytes))"
            }
            return base
        }
        return L(viewModel.activeModule.rawValue)
    }

    private func toastView(_ toast: ToastBanner) -> some View {
        FloatingCanvasHUD {
            Image(systemName: toast.systemImage)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(CobaltypeTheme.signalBlue)

            Text(toast.message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(CobaltypeTheme.inkPrimary)

            if let url = toast.revealURL {
                Button(L("在访达中显示")) {
                    viewModel.revealInFinder(url)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(CobaltypeTheme.signalBlue)
                .padding(.horizontal, 6)
            }
        }
    }
}
