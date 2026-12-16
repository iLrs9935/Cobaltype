import CobaltypeCore
import SwiftUI

/// Flat, architectural `#FFFFFF` workbench inspector modeled directly after `dinggao.design`:
/// 1px hairline section dividers (zero nested floating boxes), crisp `6-8pt` rounded-rect controls,
/// monochrome `#111111` ink primary CTA (`#0284C7` on hover), precision studio fader sliders,
/// and surgical `#38BDF8` micro-signals.
struct InspectorPanelView: View {
    @Bindable var viewModel: WorkspaceViewModel
    var useScrollView: Bool = true
    @State private var targetText: String = "500"
    @State private var showTechnicalDetails: Bool = false
    @FocusState private var isTargetFieldFocused: Bool

    private let threeColumns = [
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl),
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl),
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl)
    ]

    private let twoColumns = [
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl),
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl)
    ]

    var body: some View {
        VStack(spacing: 0) {
            if useScrollView {
                ScrollView {
                    inspectorStack
                }
            } else {
                inspectorStack
                Spacer(minLength: 0)
            }

            HairlineDivider()
            exportFooter
        }
        .frame(width: 324)
        .background(CobaltypeTheme.chromeBackground)
        .onAppear {
            syncTargetTextFromModel()
        }
        .onChange(of: viewModel.targetSizeValue) { _, _ in
            if !isTargetFieldFocused {
                syncTargetTextFromModel()
            }
        }
        .onChange(of: viewModel.targetSizeUnit) { _, _ in
            syncTargetTextFromModel()
        }
    }

    private var inspectorStack: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch viewModel.activeModule {
            case .compress:
                compressInspectorContent
            case .resize:
                resizeInspectorContent
            case .convert:
                convertInspectorContent
            case .transform:
                transformInspectorContent
            default:
                WorkstationInspectorViews(viewModel: viewModel, module: viewModel.activeModule)
            }
        }
    }

    // MARK: - Module 1: Compress

    @ViewBuilder
    private var compressInspectorContent: some View {
        // Section 1: Mode & Target Size
        VStack(alignment: .leading, spacing: 12) {
            StudioSegmentedControl(
                options: CompressionMode.allCases,
                selection: $viewModel.mode,
                height: 32
            ) { $0.displayName }

            if viewModel.mode == .targetSize {
                HStack {
                    sectionLabel(L("TARGET · 目标大小"))
                    Spacer()
                    if let item = viewModel.selectedItem {
                        Text(L("原图 {0}", FormatHelpers.formatBytes(item.loaded.info.byteCount)))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(CobaltypeTheme.inkMuted)
                            .monospacedDigit()
                    }
                }
                .padding(.top, 2)

                // Aligned 38pt rounded-rect input + 38pt KB/MB segmented tray
                HStack(spacing: CobaltypeTheme.gapControl) {
                    HStack(spacing: 6) {
                        TextField("500", text: $targetText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 18, weight: .semibold, design: .monospaced))
                            .foregroundStyle(CobaltypeTheme.inkPrimary)
                            .monospacedDigit()
                            .focused($isTargetFieldFocused)
                            .onChange(of: targetText) { _, newValue in
                                let cleaned = newValue.replacingOccurrences(of: ",", with: ".")
                                if let parsed = Double(cleaned), parsed > 0,
                                   abs(parsed - viewModel.targetSizeValue) > 0.0001 {
                                    viewModel.targetSizeValue = parsed
                                }
                            }
                            .onSubmit {
                                commitTargetText()
                                viewModel.recompressAllNow()
                            }

                        CompactResetButton(
                            isVisible: isTargetFieldFocused && !targetText.isEmpty && targetText != "500",
                            helpText: L("恢复默认 500")
                        ) {
                            viewModel.targetSizeValue = 500
                            syncTargetTextFromModel()
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                            .fill(CobaltypeTheme.controlTray)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                            .strokeBorder(
                                isTargetFieldFocused ? CobaltypeTheme.signalBlue : CobaltypeTheme.hairline,
                                lineWidth: isTargetFieldFocused ? 1.25 : 0.75
                            )
                    )

                    StudioSegmentedControl(
                        options: SizeUnit.allCases,
                        selection: $viewModel.targetSizeUnit,
                        height: 38
                    ) { L($0.rawValue) }
                    .frame(width: 92)
                }

                // Crisp 8pt rounded-rect preset tiles (zero capsules!)
                LazyVGrid(columns: threeColumns, spacing: CobaltypeTheme.gapControl) {
                    ForEach(SizePreset.defaults) { preset in
                        let isActive = viewModel.targetSizeUnit == preset.unit
                            && abs(viewModel.targetSizeValue - preset.value) < 0.01
                        StudioButton(
                            style: isActive ? .selectedTile : .tile,
                            height: .compact,
                            fillWidth: true
                        ) {
                            isTargetFieldFocused = false
                            viewModel.applyPreset(preset)
                            syncTargetTextFromModel()
                        } label: {
                            Text(preset.label)
                                .font(.system(size: 11.5, weight: isActive ? .semibold : .medium, design: .monospaced))
                                .monospacedDigit()
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Circle()
                        .fill(CobaltypeTheme.signalGreen)
                        .frame(width: 6, height: 6)
                    Text(L("严格 100% 像素无损 · 零画质损失"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                        .fill(CobaltypeTheme.signalGreenTint)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                        .strokeBorder(CobaltypeTheme.signalGreen.opacity(0.22), lineWidth: 0.75)
                )
            }
        }
        .studioSection()

        HairlineDivider()

        // Section 2: Compression Options
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel(L("OPTIONS · 参数"))

            HStack {
                Text(L("输出格式"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(CobaltypeTheme.inkPrimary)
                Spacer()
                Picker("", selection: $viewModel.formatPolicy) {
                    Text(L("保持原格式")).tag(OutputFormatPolicy.keepOriginal)
                    Text(L("智能最优")).tag(OutputFormatPolicy.smartAuto)
                    Divider()
                    ForEach(ImageFormat.outputFormats) { fmt in
                        Text(fmt.displayName).tag(OutputFormatPolicy.fixed(fmt))
                    }
                }
                .labelsHidden()
                .frame(width: 172)
            }
            .frame(height: 30)

            if viewModel.mode == .targetSize {
                StudioToggleRow(
                    L("允许智能缩放"),
                    tooltip: L("仅当原尺寸无法维持高画质时，自动采用 Lanczos 算法缩放"),
                    isOn: $viewModel.allowResizing
                )
            }

            HStack {
                Text(L("来源元数据"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(CobaltypeTheme.inkPrimary)
                Spacer()
                Picker("", selection: $viewModel.metadataPolicy) {
                    ForEach(MetadataPolicy.allCases) { p in
                        Text(p.displayName).tag(p)
                    }
                }
                .labelsHidden()
                .frame(width: 172)
            }
            .frame(height: 30)

            if viewModel.mode == .targetSize {
                StudioToggleRow(
                    L("多目标约束优化 (Smart Optimizer)"),
                    tooltip: L("硬约束求解 + Pareto 非支配前沿，无法满足时诚实给出冲突与折中建议"),
                    isOn: $viewModel.useSmartOptimizer
                )

                if viewModel.useSmartOptimizer {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(L("最低 SSIM 硬约束"))
                                .font(.system(size: 12))
                                .foregroundStyle(CobaltypeTheme.inkSecondary)
                            Spacer()
                            Text(String(format: "%.2f", viewModel.optimizerMinSSIM))
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                        }
                        PrecisionFaderSlider(value: $viewModel.optimizerMinSSIM, range: 0.85...0.99, step: 0.01)
                    }
                }

                StudioToggleRow(
                    L("内容感知压缩（文字与线条保真）"),
                    tooltip: L("识别文字、人脸、主体与技术线条，以加权 SSIM 优化固定体积预算下的关键细节"),
                    isOn: $viewModel.useContentAwareCompression
                )

                if let imp = viewModel.lastImportanceSummary, viewModel.useContentAwareCompression {
                    Text(L("文字区 {0} · 人脸 {1} · 高权重像素 {2}", imp.textRegionCount, imp.faceRegionCount, String(format: "%.1f%%", imp.highValuePixelPercent)))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                }

                StudioToggleRow(
                    L("限制最大边长"),
                    tooltip: L("输出图像最长边不超过指定像素"),
                    isOn: $viewModel.enableMaxLongEdge
                )

            }
            if viewModel.mode == .targetSize && viewModel.enableMaxLongEdge {
                HStack(spacing: CobaltypeTheme.gapControl) {
                    ForEach([1280, 1920, 2560, 3840], id: \.self) { edge in
                        let active = viewModel.maxLongEdgePixels == edge
                        StudioButton(style: active ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                            viewModel.maxLongEdgePixels = edge
                        } label: {
                            Text("\(String(edge))")
                                .font(.system(size: 11, weight: active ? .semibold : .medium, design: .monospaced))
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        .studioSection()

        if let item = viewModel.selectedItem {
            HairlineDivider()
            compressionResultSection(for: item)
        }
    }

    // MARK: - Module 2: Resize

    @ViewBuilder
    private var resizeInspectorContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            StudioSegmentedControl(
                options: ResizeInputKind.allCases,
                selection: $viewModel.resizeKind,
                height: 32
            ) { L($0.rawValue) }

            switch viewModel.resizeKind {
            case .dimensions:
                HStack(spacing: CobaltypeTheme.gapControl) {
                    dimensionInput(title: L("宽 (px)"), value: Binding(
                        get: { viewModel.resizeWidth },
                        set: { viewModel.updateResizeWidth($0) }
                    ))

                    StudioButton(
                        style: viewModel.resizeLockAspect ? .selectedTile : .tile,
                        height: .standard
                    ) {
                        viewModel.resizeLockAspect.toggle()
                    } label: {
                        Image(systemName: viewModel.resizeLockAspect ? "link" : "link.badge.plus")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.top, 17)
                    .help(viewModel.resizeLockAspect ? L("已锁定纵横比") : L("自由纵横比"))

                    dimensionInput(title: L("高 (px)"), value: Binding(
                        get: { viewModel.resizeHeight },
                        set: { viewModel.updateResizeHeight($0) }
                    ))
                }

                if viewModel.resizeLockAspect {
                    StudioSegmentedControl(
                        options: ResizeFitMode.allCases,
                        selection: $viewModel.resizeFitMode,
                        height: 30
                    ) { $0.displayName }
                }

                sectionLabel(L("PRESETS · 常用尺寸"))
                    .padding(.top, 4)

                LazyVGrid(columns: twoColumns, spacing: CobaltypeTheme.gapControl) {
                    ForEach(DimensionPreset.defaults) { preset in
                        let active = viewModel.resizeWidth == preset.width && viewModel.resizeHeight == preset.height
                        StudioButton(style: active ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                            viewModel.applyDimensionPreset(preset)
                        } label: {
                            Text(preset.title)
                                .font(.system(size: 11, weight: active ? .semibold : .medium))
                                .lineLimit(1)
                        }
                    }
                }

            case .percentage:
                HStack {
                    sectionLabel(L("SCALE · 缩放比例"))
                    Spacer()
                    Text("\(Int(viewModel.resizePercent.rounded()))%")
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.signalBlue)
                        .monospacedDigit()
                }

                PrecisionFaderSlider(value: $viewModel.resizePercent, range: 10...200, step: 5)

                HStack(spacing: CobaltypeTheme.gapControl) {
                    ForEach([25.0, 50.0, 75.0, 150.0], id: \.self) { pct in
                        let active = abs(viewModel.resizePercent - pct) < 0.5
                        StudioButton(style: active ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                            viewModel.resizePercent = pct
                        } label: {
                            Text("\(Int(pct))%")
                                .font(.system(size: 11.5, weight: active ? .semibold : .medium, design: .monospaced))
                                .monospacedDigit()
                        }
                    }
                }

            case .maxEdge:
                HStack {
                    sectionLabel(L("MAX EDGE · 最长边"))
                    Spacer()
                    HStack(spacing: 4) {
                        TextField("1920", value: $viewModel.resizeMaxEdge, format: .number)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(width: 68)
                        Text("px")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(CobaltypeTheme.inkMuted)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                            .fill(CobaltypeTheme.controlTray)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                            .strokeBorder(CobaltypeTheme.hairline, lineWidth: 0.75)
                    )
                }

                HStack(spacing: CobaltypeTheme.gapControl) {
                    ForEach([1080, 1920, 2560, 3840], id: \.self) { edge in
                        let active = viewModel.resizeMaxEdge == edge
                        StudioButton(style: active ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                            viewModel.resizeMaxEdge = edge
                        } label: {
                            Text("\(String(edge))")
                                .font(.system(size: 11.5, weight: active ? .semibold : .medium, design: .monospaced))
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        .studioSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 10) {
            sectionLabel(L("OUTPUT · 输出选项"))
            StudioToggleRow(L("不放大原图"), tooltip: L("原图尺寸小于目标时保持原尺寸"), isOn: $viewModel.resizePreventUpscaling)
            optionalFormatAndQualitySection(
                selectedFormat: $viewModel.resizeOutputFormat,
                quality: $viewModel.resizeQuality
            )
            StudioToggleRow(L("精简元信息"), tooltip: L("始终保留 ICC 色域与方向"), isOn: $viewModel.stripMetadata)
        }
        .studioSection()

        if let item = viewModel.selectedItem {
            HairlineDivider()
            operationResultSection(for: item)
        }
    }

    // MARK: - Module 3: Convert

    @ViewBuilder
    private var convertInspectorContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel(L("FORMAT · 目标格式"))

            LazyVGrid(columns: twoColumns, spacing: CobaltypeTheme.gapControl) {
                ForEach(ImageFormat.convertibleOutputFormats) { fmt in
                    let active = viewModel.convertTargetFormat == fmt
                    StudioButton(style: active ? .selectedTile : .tile, height: .medium, fillWidth: true) {
                        viewModel.convertTargetFormat = fmt
                    } label: {
                        HStack {
                            Text(fmt.displayName)
                                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                            Spacer()
                            Text(formatShortTag(fmt))
                                .font(.system(size: 10.5))
                                .opacity(active ? 0.78 : 0.60)
                        }
                    }
                }
            }
        }
        .studioSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 12) {
            sectionLabel(L("ENCODING · 编码参数"))

            if viewModel.convertTargetFormat.supportsLossyQuality {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(L("品质"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(CobaltypeTheme.inkPrimary)
                        Spacer()
                        Text("\(Int((viewModel.convertQuality * 100).rounded()))%")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(CobaltypeTheme.signalBlue)
                            .monospacedDigit()
                    }
                    PrecisionFaderSlider(value: $viewModel.convertQuality, range: 0.10...1.0, step: 0.01)
                }
            }

            if !viewModel.convertTargetFormat.supportsAlpha {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("透明底填充"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                    HStack(spacing: CobaltypeTheme.gapControl) {
                        bgSwatch(label: L("纯白"), color: .white)
                        bgSwatch(label: L("纯黑"), color: .black)
                        bgSwatch(label: L("浅灰"), color: .neutralGray)
                    }
                }
            }

            StudioToggleRow(L("精简元信息"), tooltip: L("始终保留 ICC 色域与方向"), isOn: $viewModel.stripMetadata)
        }
        .studioSection()

        if let item = viewModel.selectedItem {
            HairlineDivider()
            operationResultSection(for: item)
        }
    }

    // MARK: - Module 4: Crop & Rotate

    @ViewBuilder
    private var transformInspectorContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionLabel(L("ORIENTATION · 旋转与翻转"))
                Spacer()
                Text(viewModel.transformRotation.displayName)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
            }

            HStack(spacing: CobaltypeTheme.gapControl) {
                StudioButton(style: .tile, height: .compact, fillWidth: true) {
                    viewModel.rotateLeft()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "rotate.left").font(.system(size: 11.5))
                        Text(L("左转 90°")).font(.system(size: 12, weight: .medium))
                    }
                }

                StudioButton(style: .tile, height: .compact, fillWidth: true) {
                    viewModel.rotateRight()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "rotate.right").font(.system(size: 11.5))
                        Text(L("右转 90°")).font(.system(size: 12, weight: .medium))
                    }
                }
            }

            HStack(spacing: CobaltypeTheme.gapControl) {
                StudioButton(style: viewModel.transformFlipH ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                    viewModel.transformFlipH.toggle()
                } label: {
                    Text(L("水平翻转")).font(.system(size: 12, weight: .medium))
                }

                StudioButton(style: viewModel.transformFlipV ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                    viewModel.transformFlipV.toggle()
                } label: {
                    Text(L("垂直翻转")).font(.system(size: 12, weight: .medium))
                }
            }
        }
        .studioSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionLabel(L("CROP · 裁剪比例"))
                Spacer()
                CompactResetButton(
                    isVisible: !viewModel.normalizedCrop.isFullImage,
                    helpText: L("恢复整图")
                ) {
                    viewModel.transformAspectPreset = .free
                    viewModel.normalizedCrop = .full
                }
            }

            LazyVGrid(columns: threeColumns, spacing: CobaltypeTheme.gapControl) {
                ForEach([AspectRatioPreset.square, .r4x3, .r3x4, .r3x2, .r16x9, .r9x16]) { preset in
                    let active = viewModel.transformAspectPreset == preset
                    StudioButton(style: active ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                        viewModel.selectAspectPreset(active ? .free : preset)
                    } label: {
                        Text(preset.displayName)
                            .font(.system(size: 11.5, weight: active ? .semibold : .medium, design: .monospaced))
                    }
                }
            }

            if let item = viewModel.selectedItem {
                let dims = ImageOperationsEngine.postRotateDimensions(
                    width: item.loaded.info.width,
                    height: item.loaded.info.height,
                    rotation: viewModel.transformRotation
                )
                let rect = viewModel.normalizedCrop.toPixelRect(imageWidth: dims.width, imageHeight: dims.height)
                HStack {
                    Text(viewModel.transformAspectPreset == .free ? L("自由选区") : L("比例 {0}", viewModel.transformAspectPreset.rawValue))
                        .foregroundStyle(CobaltypeTheme.inkMuted)
                    Spacer()
                    Text("\(String(rect.width)) × \(String(rect.height)) px")
                        .fontWeight(.semibold)
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                }
                .font(.system(size: 11.5, design: .monospaced))
                .monospacedDigit()
                .padding(.top, 2)

                StudioButton(style: .outline, height: .compact, fillWidth: true) {
                    viewModel.applySmartCropToSelected()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "viewfinder").font(.system(size: 11.5))
                        Text(L("Vision 主体感知智能构图")).font(.system(size: 11.5, weight: .semibold))
                    }
                }
                .padding(.top, 4)

                if let note = viewModel.lastSmartCropNote {
                    Text(note)
                        .font(.system(size: 10.5))
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                }
            }
        }
        .studioSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 10) {
            sectionLabel(L("OUTPUT · 输出选项"))
            optionalFormatAndQualitySection(
                selectedFormat: $viewModel.transformOutputFormat,
                quality: $viewModel.transformQuality
            )
            StudioToggleRow(L("精简元信息"), tooltip: L("始终保留 ICC 色域与方向"), isOn: $viewModel.stripMetadata)
        }
        .studioSection()

        if let item = viewModel.selectedItem {
            HairlineDivider()
            operationResultSection(for: item)
        }
    }

    // MARK: - Result Sections (Flat, Crisp, Zero Clutter)

    @ViewBuilder
    private func compressionResultSection(for item: WorkspaceImageItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel(L("OUTPUT · 压缩结果"))

            if let res = item.result {
                HStack(alignment: .center, spacing: 7) {
                    Text(FormatHelpers.formatBytes(res.compressedBytes))
                        .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(res.reachedTarget ? CobaltypeTheme.inkPrimary : CobaltypeTheme.signalOrange)

                    SavingsBadge(ratio: res.savingsRatio)
                    Spacer()
                    FidelityBadge(tier: res.fidelityTier)
                }

                SizeComparisonBar(
                    originalBytes: res.originalBytes,
                    compressedBytes: res.compressedBytes,
                    targetBytes: res.targetBytes,
                    reachedTarget: res.reachedTarget
                )

                if !res.reachedTarget {
                    HStack(spacing: CobaltypeTheme.gapControl) {
                        if !viewModel.allowResizing {
                            StudioButton(style: .outline, height: .compact, fillWidth: true) {
                                viewModel.allowResizing = true
                            } label: {
                                Text(L("开启智能缩放")).font(.system(size: 11.5, weight: .medium))
                            }
                        }
                        if viewModel.formatPolicy != .smartAuto {
                            StudioButton(style: .outline, height: .compact, fillWidth: true) {
                                viewModel.formatPolicy = .smartAuto
                            } label: {
                                Text(L("切换智能格式")).font(.system(size: 11.5, weight: .medium))
                            }
                        }
                    }
                }

                DisclosureGroup(isExpanded: $showTechnicalDetails) {
                    VStack(spacing: 5) {
                        detailRow(L("策略"), value: res.strategy.summary)
                        detailRow(
                            L("保真"),
                            value: res.qualityReport.isPixelLossless
                                ? L("100% 像素一致")
                                : "\(FormatHelpers.formatSSIM(res.qualityReport)) · \(FormatHelpers.formatPSNR(res.qualityReport))"
                        )
                        detailRow(L("规格"), value: "\(String(res.outputWidth)) × \(String(res.outputHeight)) · \(res.outputFormat.displayName)")
                        detailRow(L("耗时"), value: FormatHelpers.formatElapsed(res.elapsedSeconds))
                    }
                    .padding(.top, 6)
                } label: {
                    Text(L("技术详情"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(CobaltypeTheme.inkMuted)
                }
            } else if case .failed(let msg) = item.state {
                Label(msg, systemImage: "exclamationmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(CobaltypeTheme.destructiveRed)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在优化…"))
                        .font(.system(size: 12))
                        .foregroundStyle(CobaltypeTheme.inkMuted)
                }
            }
        }
        .studioSection()
    }

    @ViewBuilder
    private func operationResultSection(for item: WorkspaceImageItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("RESULT · 输出摘要"))

            if let op = item.operationResult {
                HStack(alignment: .center, spacing: 7) {
                    Text(FormatHelpers.formatBytes(op.outputBytes))
                        .font(.system(size: 20, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                        .monospacedDigit()
                    if op.sizeDeltaRatio > 0.005 {
                        SavingsBadge(ratio: op.sizeDeltaRatio)
                    }
                    Spacer()
                    Text("\(String(op.outputWidth)) × \(String(op.outputHeight))")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                        .monospacedDigit()
                }

                Text(op.summary)
                    .font(.system(size: 11.5))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
            } else if case .failed(let msg) = item.state {
                Label(msg, systemImage: "exclamationmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(CobaltypeTheme.destructiveRed)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在处理…"))
                        .font(.system(size: 12))
                        .foregroundStyle(CobaltypeTheme.inkMuted)
                }
            }
        }
        .studioSection()
    }

    // MARK: - Shared Helpers

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(0.6)
            .foregroundStyle(CobaltypeTheme.inkMuted)
    }

    private func dimensionInput(title: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(CobaltypeTheme.inkMuted)
            TextField("", value: value, format: .number)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(CobaltypeTheme.inkPrimary)
                .monospacedDigit()
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                        .fill(CobaltypeTheme.controlTray)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                        .strokeBorder(CobaltypeTheme.hairline, lineWidth: 0.75)
                )
        }
    }

    @ViewBuilder
    private func optionalFormatAndQualitySection(
        selectedFormat: Binding<ImageFormat?>,
        quality: Binding<Double>
    ) -> some View {
        HStack {
            Text(L("输出格式"))
                .font(.system(size: 12.5))
                .foregroundStyle(CobaltypeTheme.inkPrimary)
            Spacer()
            Picker("", selection: selectedFormat) {
                Text(L("保持原格式")).tag(Optional<ImageFormat>.none)
                Divider()
                ForEach(ImageFormat.convertibleOutputFormats) { fmt in
                    Text(fmt.displayName).tag(Optional<ImageFormat>.some(fmt))
                }
            }
            .labelsHidden()
            .frame(width: 172)
        }
        .frame(height: 30)

        let effectiveFmt = selectedFormat.wrappedValue ?? viewModel.selectedItem?.loaded.info.format ?? .jpeg
        if effectiveFmt.supportsLossyQuality {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L("品质"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                    Spacer()
                    Text("\(Int((quality.wrappedValue * 100).rounded()))%")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.signalBlue)
                        .monospacedDigit()
                }
                PrecisionFaderSlider(value: quality, range: 0.10...1.0, step: 0.01)
            }
        }
    }

    private func bgSwatch(label: String, color: RGB8Color) -> some View {
        let active = viewModel.convertBackgroundColor == color
        return StudioButton(style: active ? .selectedTile : .tile, height: .compact, fillWidth: true) {
            viewModel.convertBackgroundColor = color
        } label: {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(red: Double(color.r) / 255, green: Double(color.g) / 255, blue: Double(color.b) / 255))
                    .frame(width: 10, height: 10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .strokeBorder(CobaltypeTheme.inkPrimary.opacity(0.22), lineWidth: 0.75)
                    )
                Text(label)
                    .font(.system(size: 11.5, weight: active ? .semibold : .medium))
            }
        }
    }

    private func detailRow(_ label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(CobaltypeTheme.inkMuted)
                .frame(minWidth: 34, alignment: .leading)
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(CobaltypeTheme.inkSecondary)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    // Crisp 40pt monochrome #111111 primary CTA + 36pt outlined secondary buttons (8pt rounded rects!)
    private var exportFooter: some View {
        VStack(spacing: CobaltypeTheme.gapControl) {
            StudioButton(style: .primary, height: .cta, fillWidth: true) {
                viewModel.exportSelectedImage()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 13, weight: .medium))
                    Text(L("导出图片"))
                        .font(.system(size: 13.5, weight: .semibold))
                }
            }
            .disabled(viewModel.selectedItem?.exportData(for: viewModel.activeModule) == nil)
            .keyboardShortcut("s", modifiers: .command)

            HStack(spacing: CobaltypeTheme.gapControl) {
                StudioButton(style: .outline, height: .medium, fillWidth: true) {
                    viewModel.copyCompressedToClipboard()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.doc").font(.system(size: 11.5))
                        Text(L("复制")).font(.system(size: 12.5, weight: .medium))
                    }
                }
                .disabled(viewModel.selectedItem?.exportData(for: viewModel.activeModule) == nil)

                if viewModel.items.count > 1 {
                    StudioButton(style: .outline, height: .medium, fillWidth: true) {
                        viewModel.exportAllImages()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder").font(.system(size: 11.5))
                            Text(L("全部导出 ({0})", viewModel.completedCount))
                                .font(.system(size: 12.5, weight: .medium))
                                .monospacedDigit()
                        }
                    }
                    .disabled(viewModel.completedCount == 0)
                }
            }
        }
        .padding(.horizontal, CobaltypeTheme.sectionPadH)
        .padding(.vertical, 14)
        .background(CobaltypeTheme.chromeBackground)
    }

    // MARK: - Utilities

    private func formatShortTag(_ fmt: ImageFormat) -> String {
        switch fmt {
        case .png: return L("无损")
        case .jpeg: return L("通用")
        case .heic: return L("高效")
        case .avif: return L("极小")
        case .tiff: return L("印刷")
        case .bmp: return L("位图")
        default: return ""
        }
    }

    private func syncTargetTextFromModel() {
        let v = viewModel.targetSizeValue
        if v.truncatingRemainder(dividingBy: 1) == 0 {
            targetText = String(Int(v))
        } else {
            targetText = String(format: "%.2f", v).replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
        }
    }

    private func commitTargetText() {
        let cleaned = targetText.replacingOccurrences(of: ",", with: ".")
        if let parsed = Double(cleaned), parsed > 0 {
            viewModel.targetSizeValue = parsed
        }
        syncTargetTextFromModel()
    }
}

private extension View {
    func studioSection() -> some View {
        self
            .padding(.horizontal, CobaltypeTheme.sectionPadH)
            .padding(.vertical, CobaltypeTheme.sectionPadV)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
