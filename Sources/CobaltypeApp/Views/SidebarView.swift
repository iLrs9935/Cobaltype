import CobaltypeCore
import SwiftUI

/// Pure `#FFFFFF` studio sidebar inspired by dinggao.design `/library`:
/// 10pt rounded-rect `#F5F5F7` active rows, surgical `5.5pt` `#38BDF8` sky active dot,
/// `1px` hairlines, and crisp `4-5pt` tags instead of capsules.
struct SidebarView: View {
    @Bindable var viewModel: WorkspaceViewModel
    var useScrollView: Bool = true
    @State private var hoveredItemID: UUID?
    @State private var hoveredModule: AppToolModule?
    @Namespace private var toolHighlightNamespace

    var body: some View {
        VStack(spacing: 0) {
            // Grouped Editorial Tool Navigation (CORE / STUDIO / AUDIT & FLOW)
            Group {
                if useScrollView {
                    ScrollView {
                        toolNavigationStack
                    }
                    .frame(maxHeight: 440)
                } else {
                    toolNavigationStack
                }
            }

            HairlineDivider()

            // Queue Header
            HStack(spacing: 6) {
                Text(L("QUEUE · 队列"))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(CobaltypeTheme.inkMuted)

                if !viewModel.items.isEmpty {
                    Text("\(viewModel.items.count)")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(CobaltypeTheme.controlTray)
                        )
                }

                Spacer()

                Button {
                    viewModel.openFilePicker()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                        .frame(width: 24, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(CobaltypeTheme.controlTray)
                        )
                }
                .buttonStyle(.plain)
                .help(L("导入图片 (⌘O)"))

                CompactResetButton(isVisible: !viewModel.items.isEmpty, helpText: L("清空队列")) {
                    viewModel.clearAllItems()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            // Queue List
            if viewModel.items.isEmpty {
                VStack(spacing: 5) {
                    Spacer()
                    Text(L("暂无图片"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(CobaltypeTheme.inkMuted)
                    Text(L("⌘O 导入或拖入画布"))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.inkMuted.opacity(0.75))
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else if useScrollView {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(viewModel.items) { item in
                            queueRow(for: item)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 12)
                }
            } else {
                VStack(spacing: 4) {
                    ForEach(viewModel.items) { item in
                        queueRow(for: item)
                    }
                }
                .padding(.horizontal, 10)
                Spacer(minLength: 0)
            }

            if viewModel.items.count > 1 {
                HairlineDivider()
                batchSummaryBar
            }
        }
        .background(CobaltypeTheme.chromeBackground)
    }

    private var toolNavigationStack: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(ToolModuleGroup.allCases) { group in
                VStack(alignment: .leading, spacing: 2) {
                    Text(L(group.rawValue))
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .tracking(0.6)
                        .foregroundStyle(CobaltypeTheme.inkMuted)
                        .padding(.horizontal, 14)
                        .padding(.top, group == .core ? 12 : 4)
                        .padding(.bottom, 3)

                    ForEach(group.modules) { module in
                        let isActive = viewModel.activeModule == module
                        let isHovered = hoveredModule == module

                        Button {
                            withAnimation(CobaltypeTheme.tabSlideSpring) {
                                viewModel.activeModule = module
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: module.systemImage)
                                    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                                    .foregroundStyle(isActive ? CobaltypeTheme.editorialCobaltInk : CobaltypeTheme.inkSecondary)
                                    .frame(width: 17)

                                Text(L(module.rawValue))
                                    .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                                    .foregroundStyle(isActive ? CobaltypeTheme.editorialCobaltInk : CobaltypeTheme.inkSecondary)
                                    .lineLimit(1)

                                Spacer()

                                if isActive {
                                    Circle()
                                        .fill(CobaltypeTheme.editorialCobalt)
                                        .frame(width: 5, height: 5)
                                }
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background {
                                if isActive {
                                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                                        .fill(CobaltypeTheme.editorialIceTint)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                                                .strokeBorder(CobaltypeTheme.editorialIceBorder, lineWidth: 0.85)
                                        )
                                        .matchedGeometryEffect(id: "activeSidebarRow", in: toolHighlightNamespace)
                                } else if isHovered {
                                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                                        .fill(CobaltypeTheme.controlTray.opacity(0.70))
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 10)
                        .onHover { hovering in
                            hoveredModule = hovering ? module : (hoveredModule == module ? nil : hoveredModule)
                        }
                    }
                }
            }
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private func queueRow(for item: WorkspaceImageItem) -> some View {
        let isSelected = viewModel.selectedItem?.id == item.id
        let isHovered = hoveredItemID == item.id

        HStack(spacing: 9) {
            ZStack {
                if item.loaded.info.hasEffectiveAlpha {
                    CheckerboardView(tileSize: 5)
                } else {
                    CobaltypeTheme.controlTray
                }
                Image(nsImage: item.thumbnail)
                    .resizable()
                    .scaledToFill()
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(CobaltypeTheme.hairline, lineWidth: 0.75)
            )

            VStack(alignment: .leading, spacing: 2.5) {
                Text(item.fileName)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(CobaltypeTheme.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                switch item.state {
                case .idle, .compressing:
                    HStack(spacing: 4) {
                        ProgressView().controlSize(.mini).scaleEffect(0.65)
                        Text(L("处理中"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(CobaltypeTheme.inkMuted)
                    }

                case .failed:
                    Text(L("失败"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(CobaltypeTheme.destructiveRed)

                case .completed:
                    if let result = item.result {
                        HStack(spacing: 3) {
                            Text(FormatHelpers.formatBytes(result.originalBytes))
                                .foregroundStyle(CobaltypeTheme.inkMuted)
                            Text("→")
                                .foregroundStyle(CobaltypeTheme.inkMuted)
                            Text(FormatHelpers.formatBytes(result.compressedBytes))
                                .fontWeight(.semibold)
                                .foregroundStyle(result.reachedTarget ? CobaltypeTheme.inkPrimary : CobaltypeTheme.signalOrange)
                        }
                        .font(.system(size: 10.5, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    } else if let op = item.operationResult {
                        Text("\(String(op.outputWidth))×\(String(op.outputHeight)) · \(FormatHelpers.formatBytes(op.outputBytes))")
                            .font(.system(size: 10.5, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(CobaltypeTheme.inkSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                }
            }

            Spacer(minLength: 2)

            if isHovered {
                Button {
                    viewModel.removeItem(item)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                        .frame(width: 20, height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(CobaltypeTheme.controlTrayHover)
                        )
                }
                .buttonStyle(.plain)
                .help(L("移除"))
            } else if case .completed = item.state {
                if let result = item.result {
                    SavingsBadge(ratio: result.savingsRatio)
                } else if let op = item.operationResult {
                    NeutralFormatTag(text: op.outputFormat.displayName)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                .fill(isSelected ? CobaltypeTheme.editorialIceTint : (isHovered ? CobaltypeTheme.controlTray.opacity(0.65) : Color.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                .strokeBorder(isSelected ? CobaltypeTheme.editorialIceBorder : Color.clear, lineWidth: 0.85)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(CobaltypeTheme.snapSpring) {
                viewModel.selectedItemID = item.id
            }
        }
        .onHover { hovering in
            hoveredItemID = hovering ? item.id : (hoveredItemID == item.id ? nil : hoveredItemID)
        }
        .contextMenu {
            Button(L("导出此图片…")) {
                viewModel.selectedItemID = item.id
                viewModel.exportSelectedImage()
            }
            .disabled(item.exportData(for: viewModel.activeModule) == nil)

            Button(L("复制处理结果")) {
                viewModel.selectedItemID = item.id
                viewModel.copyCompressedToClipboard()
            }
            .disabled(item.exportData(for: viewModel.activeModule) == nil)

            if let url = item.sourceURL {
                Button(L("在访达中显示原图")) {
                    viewModel.revealInFinder(url)
                }
            }

            Divider()

            Button(L("重新处理")) { viewModel.processItem(item) }
            Button(L("移除"), role: .destructive) { viewModel.removeItem(item) }
        }
    }

    private var batchSummaryBar: some View {
        let orig = viewModel.totalOriginalBytes
        let comp = viewModel.totalCompressedBytes
        let ratio = orig > 0 ? Double(orig - comp) / Double(orig) : 0

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(L("TOTAL · 总计"))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
                Spacer()
                if ratio > 0.005 {
                    SavingsBadge(ratio: ratio)
                }
            }
            HStack(spacing: 4) {
                Text(FormatHelpers.formatBytes(orig))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
                Text("→")
                    .foregroundStyle(CobaltypeTheme.inkMuted)
                Text(FormatHelpers.formatBytes(comp))
                    .fontWeight(.semibold)
                    .foregroundStyle(CobaltypeTheme.inkPrimary)
            }
            .font(.system(size: 11.5, design: .monospaced))
            .monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(CobaltypeTheme.chromeBackground)
    }
}
