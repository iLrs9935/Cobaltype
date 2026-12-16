import CobaltypeCore
import SwiftUI

/// Inspector panels for all 8 Cobaltype v2.0 Workstation modules, strictly adhering to
/// DESIGN_SPEC.md's Editorial Blue & White palette, 1px architectural hairlines, and crisp 6-8pt rounded rects.
struct WorkstationInspectorViews: View {
    @Bindable var viewModel: WorkspaceViewModel
    let module: AppToolModule

    private let twoColumns = [
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl),
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl)
    ]

    private let threeColumns = [
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl),
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl),
        GridItem(.flexible(), spacing: CobaltypeTheme.gapControl)
    ]

    var body: some View {
        switch module {
        case .privacyRedact:
            privacyRedactInspector
        case .subjectCutout:
            subjectCutoutInspector
        case .editorialStudio:
            editorialStudioInspector
        case .platformPack:
            platformPackInspector
        case .frameInspector:
            frameInspectorPanel
        case .qualityLab:
            qualityLabInspector
        case .aiForensics:
            aiForensicsInspector
        case .recipeEngine:
            recipeEngineInspector
        default:
            EmptyView()
        }
    }

    // MARK: - Module 5: Privacy Redact Inspector

    @ViewBuilder
    private var privacyRedactInspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                overline(L("PRIVACY REDACT · 本地脱敏"))
                Spacer()
                if viewModel.redactIsScanning {
                    ProgressView().controlSize(.mini)
                }
            }

            StudioButton(style: .outline, height: .standard, fillWidth: true) {
                viewModel.scanPrivacyForSelected()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "text.viewfinder").font(.system(size: 12))
                    Text(L("重新执行本地 OCR 与人脸扫描")).font(.system(size: 12, weight: .semibold))
                }
            }
            .disabled(viewModel.selectedItem == nil || viewModel.redactIsScanning)

            StudioSegmentedControl(
                options: RedactionStyle.allCases,
                selection: Binding(
                    get: { viewModel.redactStyle },
                    set: { viewModel.redactStyle = $0; viewModel.applyRedactionForSelected() }
                ),
                height: 32
            ) { style in
                switch style {
                case .solidColor: return L("纯色覆盖")
                case .mosaic: return L("马赛克")
                case .blur: return L("模糊 (弱)")
                }
            }

            StudioToggleRow(
                L("敏感凭证强制不可逆纯色覆盖"),
                tooltip: L("API Key / 密码 / 私钥默认使用实心纯色覆盖，避免模糊/马赛克被逆向还原"),
                isOn: Binding(
                    get: { viewModel.redactForceSolidCredentials },
                    set: { viewModel.redactForceSolidCredentials = $0; viewModel.applyRedactionForSelected() }
                )
            )

            VStack(alignment: .leading, spacing: 5) {
                Text(L("自定义敏感词（逗号分隔）"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
                TextField(L("如：内部代号, ProjectX"), text: $viewModel.redactCustomKeywordsText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                            .fill(CobaltypeTheme.controlTray)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                            .strokeBorder(CobaltypeTheme.hairline, lineWidth: 0.75)
                    )
                    .onSubmit {
                        viewModel.scanPrivacyForSelected()
                    }
            }
        }
        .wsSection()

        HairlineDivider()

        // Detected Regions Checklist
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                overline(L("DETECTED · 检出区域 ({0})", viewModel.redactRegions.count))
                Spacer()
                Text(L("选中 {0}", viewModel.redactRegions.filter(\.selected).count))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
            }

            if viewModel.redactRegions.isEmpty {
                Text(L("当前未自动检出敏感区域；可直接在左侧画布拖拽框选手动脱敏区域。"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
            } else {
                ForEach(viewModel.redactRegions) { region in
                    HStack(spacing: 8) {
                        Button {
                            viewModel.toggleRedactRegion(id: region.id)
                        } label: {
                            Image(systemName: region.selected ? "checkmark.square.fill" : "square")
                                .font(.system(size: 14))
                                .foregroundStyle(region.selected ? CobaltypeTheme.editorialCobalt : CobaltypeTheme.inkMuted)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 1.5) {
                            HStack(spacing: 5) {
                                Text(region.category.displayName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(CobaltypeTheme.inkPrimary)
                                if region.category.requiresIrreversibleSolidByDefault {
                                    Text(L("实心"))
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(CobaltypeTheme.destructiveRed)
                                }
                            }
                            Text(region.maskedPreview)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(CobaltypeTheme.inkSecondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Button {
                            viewModel.removeRedactRegion(id: region.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5))
                                .foregroundStyle(CobaltypeTheme.inkMuted)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusInnerTile, style: .continuous)
                            .fill(region.selected ? CobaltypeTheme.editorialIceTint.opacity(0.6) : CobaltypeTheme.controlTray.opacity(0.6))
                    )
                }
            }
        }
        .wsSection()

        if let ver = viewModel.lastRedactVerification {
            HairlineDivider()
            VStack(alignment: .leading, spacing: 6) {
                overline(L("POST-EXPORT AUDIT · 二次复核"))
                HStack(spacing: 6) {
                    Circle()
                        .fill(ver.status == .verifiedNoResidualDetected ? CobaltypeTheme.signalGreen : CobaltypeTheme.signalOrange)
                        .frame(width: 6.5, height: 6.5)
                    Text(ver.status == .verifiedNoResidualDetected ? L("二次复核未发现明显残留") : (ver.status == .suspectedResidual ? L("检测到 {0} 处疑似残留，请人工复查", ver.residualRegions.count) : L("二次复核无法完整确认")))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                }
                Text(ver.disclaimer)
                    .font(.system(size: 10.5))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
            }
            .wsSection()
        }
    }

    // MARK: - Module 6: Subject Cutout Inspector

    @ViewBuilder
    private var subjectCutoutInspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                overline(L("SUBJECT CUTOUT · 智能主体抠图"))
                Spacer()
                if viewModel.cutoutIsProcessing {
                    ProgressView().controlSize(.mini)
                }
            }

            StudioButton(style: .outline, height: .standard, fillWidth: true) {
                viewModel.detectAndRunCutout()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "person.and.background.dotted").font(.system(size: 12))
                    Text(L("重新检测前景实例")).font(.system(size: 12, weight: .semibold))
                }
            }
            .disabled(viewModel.selectedItem == nil || viewModel.cutoutIsProcessing)

            if let err = viewModel.cutoutErrorMessage {
                Text(err)
                    .font(.system(size: 11.5))
                    .foregroundStyle(CobaltypeTheme.destructiveRed)
            }

            if !viewModel.cutoutInstances.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("前景实例（共 {0} 个）", viewModel.cutoutInstances.count))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                    LazyVGrid(columns: threeColumns, spacing: CobaltypeTheme.gapControl) {
                        ForEach(viewModel.cutoutInstances) { inst in
                            let selected = viewModel.cutoutSelectedInstanceIDs.contains(inst.index)
                            StudioButton(style: selected ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                                viewModel.toggleCutoutInstance(inst.index)
                            } label: {
                                Text(L("主体 #{0}", inst.index))
                                    .font(.system(size: 11, weight: selected ? .semibold : .medium, design: .monospaced))
                            }
                        }
                    }
                }
            }
        }
        .wsSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 10) {
            overline(L("BACKGROUND · 背景替换"))
            LazyVGrid(columns: twoColumns, spacing: CobaltypeTheme.gapControl) {
                ForEach(CutoutBackgroundPreset.allCases) { bg in
                    let active = viewModel.cutoutBackgroundPreset == bg
                    StudioButton(style: active ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                        viewModel.cutoutBackgroundPreset = bg
                    } label: {
                        Text(L(bg.rawValue))
                            .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                    }
                }
            }

            StudioToggleRow(L("自动裁切透明边距"), isOn: $viewModel.cutoutTrimTransparent)
        }
        .wsSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 10) {
            overline(L("EDGE & BRUSH · 边缘与修补"))

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(L("边缘收缩 / 扩张"))
                        .font(.system(size: 12))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                    Spacer()
                    Text(String(format: "%+.1f px", viewModel.cutoutEdgeShift))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                }
                PrecisionFaderSlider(value: $viewModel.cutoutEdgeShift, range: -8...8, step: 0.5)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(L("边缘羽化"))
                        .font(.system(size: 12))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                    Spacer()
                    Text(String(format: "%.1f px", viewModel.cutoutEdgeFeather))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                }
                PrecisionFaderSlider(value: $viewModel.cutoutEdgeFeather, range: 0...8, step: 0.5)
            }

            StudioButton(style: .outline, height: .compact, fillWidth: true) {
                viewModel.runCutoutForSelected()
            } label: {
                Text(L("应用边缘精修参数")).font(.system(size: 11.5, weight: .semibold))
            }

            StudioSegmentedControl(
                options: CutoutBrushTool.allCases,
                selection: $viewModel.cutoutBrushTool,
                height: 30
            ) { L($0.rawValue) }

            if !viewModel.cutoutBrushStrokes.isEmpty {
                StudioButton(style: .tile, height: .compact, fillWidth: true) {
                    viewModel.clearCutoutBrushStrokes()
                } label: {
                    Text(L("撤销手动笔触 ({0})", viewModel.cutoutBrushStrokes.count))
                        .font(.system(size: 11.5))
                }
            }
        }
        .wsSection()
    }

    // MARK: - Module 7: Editorial Studio Inspector

    @ViewBuilder
    private var editorialStudioInspector: some View {
        VStack(alignment: .leading, spacing: 10) {
            overline(L("PRESETS · 杂志风精装模板"))
            LazyVGrid(columns: twoColumns, spacing: CobaltypeTheme.gapControl) {
                ForEach(StudioTemplate.builtInPresets) { preset in
                    let active = viewModel.studioTemplate.backdrop == preset.backdrop && viewModel.studioTemplate.chromeStyle == preset.chromeStyle
                    StudioButton(style: active ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                        viewModel.studioTemplate = preset
                    } label: {
                        Text(preset.name)
                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                            .lineLimit(1)
                    }
                }
            }

            StudioSegmentedControl(
                options: StudioChromeStyle.allCases,
                selection: $viewModel.studioTemplate.chromeStyle,
                height: 30
            ) { $0.displayName }
        }
        .wsSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 10) {
            overline(L("GEOMETRY · 留白与外观"))

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(L("智能留白 (Padding)"))
                        .font(.system(size: 12))
                    Spacer()
                    Text("\(viewModel.studioTemplate.padding) px")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                }
                PrecisionFaderSlider(
                    value: Binding(
                        get: { Double(viewModel.studioTemplate.padding) },
                        set: { viewModel.studioTemplate.padding = Int($0.rounded()) }
                    ),
                    range: 16...180,
                    step: 4
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(L("内容圆角"))
                        .font(.system(size: 12))
                    Spacer()
                    Text("\(Int(viewModel.studioTemplate.cornerRadius)) pt")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                }
                PrecisionFaderSlider(value: $viewModel.studioTemplate.cornerRadius, range: 0...28, step: 2)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(L("克制阴影强度"))
                        .font(.system(size: 12))
                    Spacer()
                    Text("\(Int((viewModel.studioTemplate.shadowIntensity * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                }
                PrecisionFaderSlider(value: $viewModel.studioTemplate.shadowIntensity, range: 0...0.6, step: 0.02)
            }
        }
        .wsSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 8) {
            overline(L("EDITORIAL COPY · 杂志刊头与说明"))
            studioTextField(L("刊号 / 标签"), placeholder: "ISSUE 01 · MACOS", text: Binding(
                get: { viewModel.studioTemplate.issueBadge ?? "" },
                set: { viewModel.studioTemplate.issueBadge = $0.isEmpty ? nil : $0 }
            ))
            studioTextField(L("主标题"), placeholder: L("输入作品标题"), text: Binding(
                get: { viewModel.studioTemplate.title ?? "" },
                set: { viewModel.studioTemplate.title = $0.isEmpty ? nil : $0 }
            ))
            studioTextField(L("副标题"), placeholder: L("精炼副标题说明"), text: Binding(
                get: { viewModel.studioTemplate.subtitle ?? "" },
                set: { viewModel.studioTemplate.subtitle = $0.isEmpty ? nil : $0 }
            ))
            studioTextField(L("品牌角标"), placeholder: "COBALTYPE STUDIO", text: Binding(
                get: { viewModel.studioTemplate.brandName ?? "" },
                set: { viewModel.studioTemplate.brandName = $0.isEmpty ? nil : $0 }
            ))

            HStack(spacing: CobaltypeTheme.gapControl) {
                StudioButton(style: .outline, height: .compact, fillWidth: true) {
                    viewModel.importStudioTemplateJSON()
                } label: {
                    Text(L("导入模板 JSON")).font(.system(size: 11.5, weight: .medium))
                }
                StudioButton(style: .outline, height: .compact, fillWidth: true) {
                    viewModel.exportStudioTemplateJSON()
                } label: {
                    Text(L("导出模板 JSON")).font(.system(size: 11.5, weight: .medium))
                }
            }
            .padding(.top, 4)
        }
        .wsSection()
    }

    // MARK: - Module 8: Platform Pack Inspector

    @ViewBuilder
    private var platformPackInspector: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                overline(L("PLATFORM PACK · 多规格并行导出"))
                Spacer()
                Text(L("已选 {0}", viewModel.selectedPlatformPresetIDs.count))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
            }

            Text(L("基于 Vision 主体感知智能裁剪，单图并行生成多平台规格资产（支持自定义 JSON 覆盖）。"))
                .font(.system(size: 11.5))
                .foregroundStyle(CobaltypeTheme.inkSecondary)

            ForEach(viewModel.platformCatalog.presets) { spec in
                let selected = viewModel.selectedPlatformPresetIDs.contains(spec.id)
                Button {
                    viewModel.togglePlatformPreset(spec.id)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: selected ? "checkmark.square.fill" : "square")
                            .font(.system(size: 13.5))
                            .foregroundStyle(selected ? CobaltypeTheme.editorialCobalt : CobaltypeTheme.inkMuted)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(spec.name)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(CobaltypeTheme.inkPrimary)
                                .lineLimit(1)
                            Text("\(spec.platform) · \(spec.width)×\(spec.height) · \(spec.format.displayName)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(CobaltypeTheme.inkMuted)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusInnerTile, style: .continuous)
                            .fill(selected ? CobaltypeTheme.editorialIceTint : CobaltypeTheme.controlTray.opacity(0.55))
                    )
                }
                .buttonStyle(.plain)
            }

            StudioButton(style: .primary, height: .medium, fillWidth: true) {
                viewModel.exportPlatformPackToFolder()
            } label: {
                Text(viewModel.isExportingPack ? L("正在并行导出…") : L("并行导出所选平台规格 ({0})", viewModel.selectedPlatformPresetIDs.count))
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .disabled(viewModel.selectedItem == nil || viewModel.selectedPlatformPresetIDs.isEmpty || viewModel.isExportingPack)
        }
        .wsSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 10) {
            overline(L("APP ICONS · MACOS 与 WEB 图标"))
            Text(L("一键生成全套 macOS AppIcon.iconset、AppIcon.icns 以及 Web Favicon (16/32/180/192/512px)。"))
                .font(.system(size: 11.5))
                .foregroundStyle(CobaltypeTheme.inkSecondary)

            StudioButton(style: .outline, height: .medium, fillWidth: true) {
                viewModel.generateAppIconsToFolder()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "app.dashed").font(.system(size: 12))
                    Text(L("生成 macOS AppIcon.icns + Web 图标")).font(.system(size: 12, weight: .semibold))
                }
            }
            .disabled(viewModel.selectedItem == nil || viewModel.isExportingPack)

            if let rep = viewModel.lastPlatformPackReport {
                Text(L("上次导出：成功 {0}/{1} 项 · 耗时 {2} ms", rep.succeededCount, rep.totalPresets, rep.elapsedMs))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(CobaltypeTheme.signalGreen)
            }
        }
        .wsSection()
    }

    // MARK: - Module 9: Frame Inspector Panel

    @ViewBuilder
    private var frameInspectorPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            overline(L("ANIMATION · 动态图像信息"))

            if let rep = viewModel.animReport {
                infoKV(L("容器格式"), rep.format.uppercased())
                infoKV(L("画布尺寸"), "\(rep.canvasWidth) × \(rep.canvasHeight) px")
                infoKV(L("总帧数"), L("{0} 帧{1}", rep.frameCount, rep.hasPartialFrames ? L("（含局部合帧）") : ""))
                infoKV(L("原始时长"), String(format: "%.2f s · %.1f FPS", rep.totalDurationSeconds, rep.averageFPS))
                infoKV(L("循环次数"), rep.loopCount == 0 ? L("无限循环") : L("{0} 次", rep.loopCount))
            } else {
                Text(L("载入 GIF / APNG / Animated WebP 后自动解析完整合帧时间轴。"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
            }
        }
        .wsSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 10) {
            overline(L("PLAYBACK & EDIT · 播放与帧编辑"))

            HStack(spacing: CobaltypeTheme.gapControl) {
                ForEach([0.25, 0.5, 1.0, 2.0], id: \.self) { spd in
                    let active = abs(viewModel.animPlaybackSpeed - spd) < 0.01
                    StudioButton(style: active ? .selectedTile : .tile, height: .compact, fillWidth: true) {
                        viewModel.animPlaybackSpeed = spd
                    } label: {
                        Text("\(String(format: spd == 0.25 ? "%.2gx" : "%.1gx", spd))")
                            .font(.system(size: 11, weight: active ? .semibold : .medium, design: .monospaced))
                    }
                }
            }

            StudioToggleRow(L("循环播放"), isOn: $viewModel.animLoop)

            let cur = viewModel.animCurrentFrame
            let isMarked = viewModel.animDeletedFrames.contains(cur)
            StudioButton(style: isMarked ? .selectedTile : .outline, height: .compact, fillWidth: true) {
                if isMarked {
                    viewModel.animDeletedFrames.remove(cur)
                } else {
                    viewModel.animDeletedFrames.insert(cur)
                }
            } label: {
                Text(isMarked ? L("取消删除第 #{0} 帧", cur) : L("标记删除当前帧 (#{0})", cur))
                    .font(.system(size: 11.5, weight: .medium))
            }
            .disabled((viewModel.animReport?.frameCount ?? 0) <= 1)
        }
        .wsSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 8) {
            overline(L("EXPORT · 提取与重新编码"))
            StudioButton(style: .outline, height: .standard, fillWidth: true) {
                viewModel.exportAnimationContactSheet()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.grid.3x3").font(.system(size: 11.5))
                    Text(L("生成 Contact Sheet 总览图")).font(.system(size: 12, weight: .semibold))
                }
            }
            .disabled(viewModel.selectedItem == nil)

            HStack(spacing: CobaltypeTheme.gapControl) {
                StudioButton(style: .tile, height: .compact, fillWidth: true) {
                    viewModel.exportEditedAnimationToDisk(asAPNG: false)
                } label: {
                    Text(L("重编码 GIF")).font(.system(size: 11.5, weight: .medium))
                }
                StudioButton(style: .tile, height: .compact, fillWidth: true) {
                    viewModel.exportEditedAnimationToDisk(asAPNG: true)
                } label: {
                    Text(L("重编码 APNG")).font(.system(size: 11.5, weight: .medium))
                }
            }
            .disabled(viewModel.selectedItem == nil)
        }
        .wsSection()
    }

    // MARK: - Module 10: Quality Lab Inspector

    @ViewBuilder
    private var qualityLabInspector: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                overline(L("QUALITY LAB · 质量审核参数"))
                Spacer()
                if viewModel.qualityIsAnalyzing {
                    ProgressView().controlSize(.mini)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(L("差异热力图增益"))
                        .font(.system(size: 12))
                    Spacer()
                    Text("\(Int(viewModel.qualityHeatmapGain))×")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                }
                PrecisionFaderSlider(value: $viewModel.qualityHeatmapGain, range: 1...20, step: 1)
            }

            StudioToggleRow(
                L("评估 Vision OCR 文字保留率"),
                tooltip: L("对比原图与处理后图像的文字识别一致率及文字区域锐度保留"),
                isOn: $viewModel.qualityEvaluateOCR
            )

            StudioButton(style: .outline, height: .standard, fillWidth: true) {
                viewModel.runQualityLabForSelected()
            } label: {
                Text(L("重新执行质量与热力图分析")).font(.system(size: 12, weight: .semibold))
            }
            .disabled(viewModel.selectedItem == nil || viewModel.qualityIsAnalyzing)
        }
        .wsSection()

        if let rep = viewModel.qualityReport {
            HairlineDivider()
            VStack(alignment: .leading, spacing: 6) {
                overline(L("DIAGNOSTICS · 详细审核报告"))
                infoKV(L("分辨率对齐"), rep.alignmentMode.displayName)
                infoKV(L("原图 → 输出"), "\(rep.referenceWidth)×\(rep.referenceHeight) → \(rep.candidateWidth)×\(rep.candidateHeight)")
                infoKV(L("体积变化"), "\(FormatHelpers.formatBytes(rep.referenceBytes)) → \(FormatHelpers.formatBytes(rep.candidateBytes))")
                infoKV(L("保真定级"), rep.fidelityLabel)
                infoKV("SSIM / PSNR", "\(String(format: "%.4f", rep.ssim)) / \(rep.psnrDb.map { String(format: "%.1fdB", $0) } ?? "∞")")
                infoKV(L("最大通道色差"), "\(rep.maxColorDeltaRGB) / 255")
                infoKV(L("高失真像素占比"), String(format: "%.2f%%", rep.highDistortionPixelPercent))
                infoKV(L("色彩配置"), "\(friendlyColorSpace(rep.referenceColorProfile)) → \(friendlyColorSpace(rep.candidateColorProfile))")
                infoKV(L("位深 / 广色域"), "\(rep.referenceBitsPerComponent)b → \(rep.candidateBitsPerComponent)b\(rep.wideGamutLost ? L(" (广色域降级)") : "")")
                if let ocr = rep.ocrMetrics {
                    infoKV(L("OCR 文字保留"), String(format: L("%.1f%% (%d→%d字)"), ocr.characterRetentionRatio * 100, ocr.referenceCharCount, ocr.candidateCharCount))
                }
            }
            .wsSection()
        }
    }

    // MARK: - Module 11: AI Forensics Inspector

    @ViewBuilder
    private var aiForensicsInspector: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                overline(L("AI FORENSICS · 审核配置"))
                Spacer()
                if viewModel.forensicsIsAuditing {
                    ProgressView().controlSize(.mini)
                }
            }

            StudioToggleRow(L("检测可见 AI 水印文字 (OCR)"), isOn: $viewModel.forensicsRunWatermarkOCR)
            StudioToggleRow(L("计算 Accelerate/vDSP 辅助统计"), isOn: $viewModel.forensicsRunStats)
            StudioToggleRow(
                L("允许联机校验 C2PA 吊销状态"),
                tooltip: L("默认严格完全离线；仅开启此项时允许 c2pa-rs 联机检查证书信任链"),
                isOn: $viewModel.forensicsAllowOnline
            )

            StudioButton(style: .primary, height: .standard, fillWidth: true) {
                viewModel.runForensicsForSelected()
            } label: {
                Text(L("重新执行来源与凭证审核")).font(.system(size: 12, weight: .semibold))
            }
            .disabled(viewModel.selectedItem == nil || viewModel.forensicsIsAuditing)
        }
        .wsSection()

        if let rep = viewModel.forensicsReport {
            HairlineDivider()
            VStack(alignment: .leading, spacing: 6) {
                overline(L("COVERAGE · 检测覆盖范围"))
                ForEach(rep.detectionCoverage, id: \.self) { item in
                    Text("✓ \(item)")
                        .font(.system(size: 11))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                }
                Text(L("耗时：{0} ms", rep.elapsedMs))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(CobaltypeTheme.inkMuted)
                    .padding(.top, 2)
            }
            .wsSection()
        }
    }

    // MARK: - Module 12: Recipe Engine Inspector

    @ViewBuilder
    private var recipeEngineInspector: some View {
        VStack(alignment: .leading, spacing: 10) {
            overline(L("TEMPLATES · 内置生产配方"))

            ForEach(Recipe.builtInTemplates) { tpl in
                let active = viewModel.activeRecipe.id == tpl.id
                StudioButton(style: active ? .selectedTile : .tile, height: .medium, fillWidth: true) {
                    viewModel.selectBuiltInRecipe(tpl)
                } label: {
                    HStack {
                        Text(tpl.name)
                            .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                            .lineLimit(1)
                        Spacer()
                        Text(L("{0}步", tpl.steps.count))
                            .font(.system(size: 10.5, design: .monospaced))
                            .opacity(0.75)
                    }
                }
            }

            HStack(spacing: CobaltypeTheme.gapControl) {
                StudioButton(style: .outline, height: .compact, fillWidth: true) {
                    viewModel.importRecipeJSON()
                } label: {
                    Text(L("导入 JSON")).font(.system(size: 11.5, weight: .medium))
                }
                StudioButton(style: .outline, height: .compact, fillWidth: true) {
                    viewModel.exportRecipeJSON()
                } label: {
                    Text(L("导出 JSON")).font(.system(size: 11.5, weight: .medium))
                }
            }
        }
        .wsSection()

        HairlineDivider()

        VStack(alignment: .leading, spacing: 10) {
            overline(L("EXECUTION · 预演与执行"))

            StudioButton(style: .outline, height: .compact, fillWidth: true) {
                viewModel.refreshRecipeDryRun()
            } label: {
                Text(L("刷新 Dry-Run 执行计划")).font(.system(size: 11.5, weight: .medium))
            }

            StudioButton(style: .primary, height: .medium, fillWidth: true) {
                viewModel.runActiveRecipeOnSelected()
            } label: {
                Text(viewModel.isRunningRecipe ? L("正在执行流水线…") : L("运行当前内存级流水线"))
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .disabled(viewModel.selectedItem == nil || viewModel.isRunningRecipe)

            if let rep = viewModel.recipeExecutionReport {
                infoKV(L("执行状态"), rep.status.uppercased())
                infoKV(L("总耗时"), "\(rep.elapsedMs) ms")
                if let fb = rep.finalBytes {
                    infoKV(L("体积变化"), "\(FormatHelpers.formatBytes(rep.originalBytes)) → \(FormatHelpers.formatBytes(fb))")
                }
            }
        }
        .wsSection()
    }

    // MARK: - Helpers

    private func friendlyColorSpace(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "sRGB" }
        switch raw {
        case "kCGColorSpaceDisplayP3": return "Display P3"
        case "kCGColorSpaceSRGB": return "sRGB"
        case "kCGColorSpaceExtendedSRGB": return "Extended sRGB"
        case "kCGColorSpaceExtendedLinearSRGB": return "Linear sRGB"
        case "kCGColorSpaceITUR_2100_PQ": return "HDR PQ (BT.2100)"
        case "kCGColorSpaceITUR_2100_HLG": return "HDR HLG (BT.2100)"
        default: return raw.replacingOccurrences(of: "kCGColorSpace", with: "")
        }
    }

    private func overline(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(0.6)
            .foregroundStyle(CobaltypeTheme.inkMuted)
    }

    private func infoKV(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(key)
                .font(.system(size: 11))
                .foregroundStyle(CobaltypeTheme.inkMuted)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(CobaltypeTheme.inkPrimary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func studioTextField(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(CobaltypeTheme.inkMuted)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .frame(height: 30)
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
}

private extension View {
    func wsSection() -> some View {
        self
            .padding(.horizontal, CobaltypeTheme.sectionPadH)
            .padding(.vertical, CobaltypeTheme.sectionPadV)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
