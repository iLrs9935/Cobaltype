import AppKit
import CobaltypeCore
import SwiftUI

// MARK: - 1. Privacy Redact Interactive Canvas

struct PrivacyRedactCanvas: View {
    @Bindable var viewModel: WorkspaceViewModel
    let item: WorkspaceImageItem

    @State private var dragStart: CGPoint?
    @State private var dragCurrent: CGPoint?

    var body: some View {
        let displayImage = (viewModel.redactShowRedactedPreview ? item.compressedPreview : nil) ?? item.originalPreview
        let imgW = CGFloat(max(1, item.loaded.info.width))
        let imgH = CGFloat(max(1, item.loaded.info.height))

        ZStack {
            CobaltypeTheme.stageBackground

            GeometryReader { geo in
                let pad: CGFloat = 34
                let availW = max(120, geo.size.width - pad * 2)
                let availH = max(120, geo.size.height - pad * 2 - 54)
                let scale = min(availW / imgW, availH / imgH)
                let fitW = imgW * scale
                let fitH = imgH * scale

                ZStack {
                    ZStack(alignment: .topLeading) {
                        if item.loaded.info.hasEffectiveAlpha {
                            CheckerboardView(tileSize: 10)
                        } else {
                            CobaltypeTheme.elevatedSurface
                        }

                        Image(nsImage: displayImage)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: fitW, height: fitH)

                        // Interactive bounding boxes overlay (shown in annotation mode)
                        if !viewModel.redactShowRedactedPreview {
                            ForEach(viewModel.redactRegions) { region in
                                let rx = CGFloat(region.rect.x) * scale
                                let ry = CGFloat(region.rect.y) * scale
                                let rw = max(10, CGFloat(region.rect.width) * scale)
                                let rh = max(10, CGFloat(region.rect.height) * scale)
                                let borderColor = region.selected
                                    ? (region.category.requiresIrreversibleSolidByDefault ? CobaltypeTheme.destructiveRed : CobaltypeTheme.editorialCobalt)
                                    : CobaltypeTheme.inkMuted

                                ZStack(alignment: .topLeading) {
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(borderColor.opacity(region.selected ? 0.16 : 0.05))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                .strokeBorder(borderColor, style: StrokeStyle(lineWidth: region.selected ? 1.5 : 1.0, dash: region.selected ? [] : [4, 3]))
                                        )
                                        .frame(width: rw, height: rh)

                                    Text("\(region.category.displayName)")
                                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(CobaltypeTheme.inkInverse)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                .fill(borderColor)
                                        )
                                        .offset(y: -16)
                                }
                                .position(x: rx + rw / 2, y: ry + rh / 2)
                                .onTapGesture {
                                    viewModel.toggleRedactRegion(id: region.id)
                                }
                            }

                            // Active drag-to-draw manual box preview
                            if let s = dragStart, let c = dragCurrent {
                                let x = min(s.x, c.x)
                                let y = min(s.y, c.y)
                                let w = abs(c.x - s.x)
                                let h = abs(c.y - s.y)
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(CobaltypeTheme.editorialCobalt.opacity(0.18))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .strokeBorder(CobaltypeTheme.editorialCobalt, lineWidth: 1.5)
                                    )
                                    .frame(width: max(2, w), height: max(2, h))
                                    .position(x: x + w / 2, y: y + h / 2)
                            }
                        }
                    }
                    .frame(width: fitW, height: fitH)
                    .clipShape(RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous)
                            .strokeBorder(CobaltypeTheme.hairlineStrong, lineWidth: 1)
                    )
                    .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.06), radius: 14, y: 4)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 6, coordinateSpace: .local)
                            .onChanged { value in
                                guard !viewModel.redactShowRedactedPreview else { return }
                                dragStart = CGPoint(
                                    x: max(0, min(fitW, value.startLocation.x)),
                                    y: max(0, min(fitH, value.startLocation.y))
                                )
                                dragCurrent = CGPoint(
                                    x: max(0, min(fitW, value.location.x)),
                                    y: max(0, min(fitH, value.location.y))
                                )
                            }
                            .onEnded { _ in
                                defer { dragStart = nil; dragCurrent = nil }
                                guard let s = dragStart, let c = dragCurrent else { return }
                                let pxX = Int((min(s.x, c.x) / scale).rounded(.down))
                                let pxY = Int((min(s.y, c.y) / scale).rounded(.down))
                                let pxW = Int((abs(c.x - s.x) / scale).rounded(.up))
                                let pxH = Int((abs(c.y - s.y) / scale).rounded(.up))
                                if pxW >= 8 && pxH >= 8 {
                                    viewModel.addManualRedactRegion(PixelCropRect(x: pxX, y: pxY, width: pxW, height: pxH))
                                }
                            }
                    )
                }
                .frame(width: geo.size.width, height: geo.size.height - 44)
            }

            // Floating HUD (Capsule strictly reserved for floating canvas overlay)
            VStack {
                Spacer()
                FloatingCanvasHUD {
                    StudioButton(
                        style: !viewModel.redactShowRedactedPreview ? .selectedTile : .tile,
                        height: .compact,
                        cornerRadius: 12
                    ) {
                        viewModel.redactShowRedactedPreview = false
                    } label: {
                        Text(L("标注选区 ({0})", viewModel.redactRegions.filter(\.selected).count))
                            .font(.system(size: 11.5, weight: .semibold))
                    }

                    StudioButton(
                        style: viewModel.redactShowRedactedPreview ? .selectedTile : .tile,
                        height: .compact,
                        cornerRadius: 12
                    ) {
                        viewModel.redactShowRedactedPreview = true
                    } label: {
                        Text(L("脱敏成片"))
                            .font(.system(size: 11.5, weight: .semibold))
                    }

                    Divider().frame(height: 16)

                    Text(L("点击框切换 · 拖拽框选新增"))
                        .font(.system(size: 11))
                        .foregroundStyle(CobaltypeTheme.inkMuted)
                        .padding(.horizontal, 4)
                }
                .padding(.bottom, 16)
            }
        }
    }
}

// MARK: - 2. Subject Cutout Interactive Canvas

struct SubjectCutoutCanvas: View {
    @Bindable var viewModel: WorkspaceViewModel
    let item: WorkspaceImageItem

    var body: some View {
        let displayImage: NSImage = {
            switch viewModel.cutoutViewMode {
            case .result:
                return item.compressedPreview ?? item.originalPreview
            case .mask:
                return viewModel.cutoutMaskPreview ?? item.originalPreview
            case .original:
                return item.originalPreview
            }
        }()

        ZStack {
            CobaltypeTheme.stageBackground

            GeometryReader { geo in
                let pad: CGFloat = 34
                let imgW = max(1, displayImage.size.width)
                let imgH = max(1, displayImage.size.height)
                let availW = max(120, geo.size.width - pad * 2)
                let availH = max(120, geo.size.height - pad * 2 - 54)
                let scale = min(availW / imgW, availH / imgH)
                let fitW = imgW * scale
                let fitH = imgH * scale

                ZStack {
                    ZStack {
                        CheckerboardView(tileSize: 10)
                        Image(nsImage: displayImage)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: fitW, height: fitH)
                    }
                    .frame(width: fitW, height: fitH)
                    .clipShape(RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous)
                            .strokeBorder(CobaltypeTheme.hairlineStrong, lineWidth: 1)
                    )
                    .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.06), radius: 14, y: 4)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onEnded { value in
                                guard viewModel.cutoutBrushTool != .none else { return }
                                let nx = max(0, min(1, Double(value.location.x / max(1, fitW))))
                                let ny = max(0, min(1, Double(value.location.y / max(1, fitH))))
                                viewModel.appendCutoutBrushStroke(x: nx, y: ny)
                            }
                    )
                }
                .frame(width: geo.size.width, height: geo.size.height - 44)
            }

            VStack {
                Spacer()
                FloatingCanvasHUD {
                    FloatingHUDSegmentedControl(
                        options: CutoutCanvasViewMode.allCases,
                        selection: $viewModel.cutoutViewMode
                    ) { L($0.rawValue) }

                    if viewModel.cutoutBrushTool != .none {
                        Divider().frame(height: 16)
                        Text(L("点击画布以{0}", L(viewModel.cutoutBrushTool.rawValue)))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.bottom, 16)
            }
        }
    }
}

// MARK: - 3. Frame Inspector Canvas + Timeline Scrubber

struct FrameInspectorCanvas: View {
    @Bindable var viewModel: WorkspaceViewModel
    let item: WorkspaceImageItem

    var body: some View {
        let preview = viewModel.animFramePreview ?? item.originalPreview
        let report = viewModel.animReport
        let frameCount = report?.frameCount ?? 1
        let curIndex = min(max(0, viewModel.animCurrentFrame), max(0, frameCount - 1))
        let frameInfo = (report != nil && curIndex < report!.frames.count) ? report!.frames[curIndex] : nil

        VStack(spacing: 0) {
            // Stage
            ZStack {
                CobaltypeTheme.stageBackground

                GeometryReader { geo in
                    let pad: CGFloat = 28
                    let imgW = max(1, preview.size.width)
                    let imgH = max(1, preview.size.height)
                    let availW = max(100, geo.size.width - pad * 2)
                    let availH = max(100, geo.size.height - pad * 2)
                    let scale = min(availW / imgW, availH / imgH)
                    let fitW = imgW * scale
                    let fitH = imgH * scale

                    ZStack {
                        CheckerboardView(tileSize: 10)
                        Image(nsImage: preview)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: fitW, height: fitH)
                    }
                    .frame(width: fitW, height: fitH)
                    .clipShape(RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous)
                            .strokeBorder(CobaltypeTheme.hairlineStrong, lineWidth: 1)
                    )
                    .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.06), radius: 12, y: 4)
                    .frame(width: geo.size.width, height: geo.size.height)
                }

                if viewModel.animDeletedFrames.contains(curIndex) {
                    VStack {
                        HStack {
                            Text(L("此帧已标记删除（重新编码时剔除）"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(CobaltypeTheme.destructiveRed)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusTag, style: .continuous)
                                        .fill(CobaltypeTheme.elevatedSurface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusTag, style: .continuous)
                                        .strokeBorder(CobaltypeTheme.destructiveRed.opacity(0.35), lineWidth: 1)
                                )
                            Spacer()
                        }
                        .padding(16)
                        Spacer()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HairlineDivider()

            // Crisp Editorial Timeline Transport Bar
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    // Transport Buttons
                    StudioButton(style: .tile, height: .compact) {
                        viewModel.seekAnimationFrame(0)
                    } label: {
                        Image(systemName: "backward.end.fill").font(.system(size: 11))
                    }
                    .help(L("首帧"))

                    StudioButton(style: .tile, height: .compact) {
                        viewModel.seekAnimationFrame(curIndex - 1)
                    } label: {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                    }
                    .help(L("上一帧"))

                    StudioButton(style: .primary, height: .compact) {
                        viewModel.toggleAnimationPlayback()
                    } label: {
                        Image(systemName: viewModel.animIsPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 11))
                            .frame(width: 24)
                    }
                    .disabled(frameCount <= 1)

                    StudioButton(style: .tile, height: .compact) {
                        viewModel.seekAnimationFrame(curIndex + 1)
                    } label: {
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    }
                    .help(L("下一帧"))

                    StudioButton(style: .tile, height: .compact) {
                        viewModel.seekAnimationFrame(frameCount - 1)
                    } label: {
                        Image(systemName: "forward.end.fill").font(.system(size: 11))
                    }
                    .help(L("末帧"))

                    Divider().frame(height: 18)

                    // Frame & Original Timeline Telemetry
                    HStack(spacing: 6) {
                        Text(L("帧 #{0}/{1}", curIndex, max(0, frameCount - 1)))
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(CobaltypeTheme.inkPrimary)
                            .monospacedDigit()
                            .fixedSize(horizontal: true, vertical: false)

                        if let f = frameInfo {
                            NeutralFormatTag(text: String(format: "%.2fs · %.0fms", f.timestampSeconds, f.durationSeconds * 1000))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            if f.isPartialFrame {
                                NeutralFormatTag(text: L("局部 · {0}", f.disposalMethod.rawValue))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    // Quick Frame Actions
                    StudioButton(style: .outline, height: .compact) {
                        viewModel.copyCurrentAnimationFrame()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.on.doc").font(.system(size: 10.5))
                            Text(L("复制帧")).font(.system(size: 11.5, weight: .medium))
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    StudioButton(style: .outline, height: .compact) {
                        viewModel.exportCurrentAnimationFrame()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.arrow.down").font(.system(size: 10.5))
                            Text(L("导出帧")).font(.system(size: 11.5, weight: .medium))
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }

                if frameCount > 1 {
                    PrecisionFaderSlider(
                        value: Binding(
                            get: { Double(viewModel.animCurrentFrame) },
                            set: { viewModel.seekAnimationFrame(Int($0.rounded())) }
                        ),
                        range: 0...Double(frameCount - 1),
                        step: 1
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(CobaltypeTheme.chromeBackground)
        }
    }
}

// MARK: - 4. Quality Lab Canvas (Heatmap / Split / Side-by-Side)

struct QualityLabCanvas: View {
    @Bindable var viewModel: WorkspaceViewModel
    let item: WorkspaceImageItem

    var body: some View {
        VStack(spacing: 0) {
            // Top Editorial Metric Ribbon
            if let rep = viewModel.qualityReport {
                HStack(spacing: 14) {
                    metricChip(label: "SSIM", value: String(format: "%.4f", rep.ssim), accent: rep.ssim >= 0.98 ? CobaltypeTheme.signalGreen : CobaltypeTheme.editorialCobaltInk)
                    metricChip(label: "PSNR", value: rep.psnrDb.map { String(format: "%.2f dB", $0) } ?? "∞ dB", accent: CobaltypeTheme.inkPrimary)
                    metricChip(label: "MSE", value: String(format: "%.2f", rep.mse), accent: CobaltypeTheme.inkSecondary)
                    metricChip(label: L("边缘保留"), value: String(format: "%.1f%%", rep.edgeSharpnessRetention * 100), accent: CobaltypeTheme.editorialCobaltInk)
                    metricChip(label: L("平均色偏"), value: String(format: "%.2f", rep.meanColorDeltaRGB), accent: CobaltypeTheme.inkSecondary)
                    Spacer()
                    Text(rep.fidelityLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(rep.isMathematicalLossless ? CobaltypeTheme.signalGreen : CobaltypeTheme.editorialCobaltInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusTag, style: .continuous)
                                .fill(rep.isMathematicalLossless ? CobaltypeTheme.signalGreenTint : CobaltypeTheme.editorialIceTint)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusTag, style: .continuous)
                                .strokeBorder(rep.isMathematicalLossless ? CobaltypeTheme.signalGreen.opacity(0.28) : CobaltypeTheme.editorialIceBorder, lineWidth: 0.8)
                        )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(CobaltypeTheme.chromeBackground)
                HairlineDivider()
            }

            // Stage
            ZStack {
                CobaltypeTheme.stageBackground

                switch viewModel.qualityViewMode {
                case .heatmap:
                    if let hm = viewModel.qualityHeatmapImage {
                        GeometryReader { geo in
                            let pad: CGFloat = 32
                            let w = max(1, hm.size.width)
                            let h = max(1, hm.size.height)
                            let scale = min((geo.size.width - pad * 2) / w, (geo.size.height - pad * 2 - 50) / h)
                            Image(nsImage: hm)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: w * scale, height: h * scale)
                                .clipShape(RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous)
                                        .strokeBorder(CobaltypeTheme.hairlineStrong, lineWidth: 1)
                                )
                                .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.06), radius: 12, y: 4)
                                .frame(width: geo.size.width, height: geo.size.height - 40)
                        }
                    } else {
                        ProgressView(L("正在生成像素差异热力图…"))
                    }

                case .split:
                    ImageCompareCanvas(viewModel: viewModel, item: item)

                case .sideBySide:
                    HStack(spacing: 16) {
                        sideBySidePane(title: L("REFERENCE · 原图"), image: item.originalPreview)
                        sideBySidePane(title: L("CANDIDATE · 处理后"), image: item.compressedPreview ?? item.originalPreview)
                    }
                    .padding(24)
                    .padding(.bottom, 54)
                }

                VStack {
                    Spacer()
                    FloatingCanvasHUD {
                        FloatingHUDSegmentedControl(
                            options: QualityCanvasViewMode.allCases,
                            selection: $viewModel.qualityViewMode
                        ) { L($0.rawValue) }
                    }
                    .padding(.bottom, 16)
                }
            }
        }
    }

    private func metricChip(label: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(CobaltypeTheme.inkMuted)
            Text(value)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(accent)
                .monospacedDigit()
        }
    }

    private func sideBySidePane(title: String, image: NSImage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(CobaltypeTheme.inkMuted)
            ZStack {
                CobaltypeTheme.elevatedSurface
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous)
                    .strokeBorder(CobaltypeTheme.hairlineStrong, lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 5. AI Forensics Editorial Dossier View

struct ForensicsDossierView: View {
    @Bindable var viewModel: WorkspaceViewModel
    let item: WorkspaceImageItem
    var useScrollView: Bool = true

    var body: some View {
        ZStack {
            CobaltypeTheme.stageBackground

            if useScrollView {
                ScrollView {
                    dossierContent
                        .padding(24)
                }
            } else {
                dossierContent
                    .padding(20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private var dossierContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header Strip
            HStack(alignment: .top, spacing: 16) {
                Image(nsImage: item.thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 74, height: 74)
                    .clipShape(RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                            .strokeBorder(CobaltypeTheme.hairlineStrong, lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 6) {
                    Text(L("AI FORENSICS DOSSIER · 图像来源与内容凭证审核档案"))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)

                    Text(item.fileName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)

                    HStack(spacing: 8) {
                        NeutralFormatTag(text: item.loaded.info.format.displayName)
                        NeutralFormatTag(text: "\(item.loaded.info.width)×\(item.loaded.info.height)")
                        NeutralFormatTag(text: FormatHelpers.formatBytes(item.loaded.info.byteCount))
                        if let rep = viewModel.forensicsReport {
                            let shortVer = rep.c2paLayer.c2paSDKVersion.split(separator: " ").last.map(String.init) ?? rep.c2paLayer.c2paSDKVersion
                            NeutralFormatTag(text: shortVer)
                        }
                    }
                }
                Spacer()
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                    .fill(CobaltypeTheme.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                    .strokeBorder(CobaltypeTheme.hairlineStrong, lineWidth: 1)
            )

            if let rep = viewModel.forensicsReport {
                // Unified Multi-Evidence Conclusions
                dossierSection(overline: L("UNIFIED CONCLUSIONS · 多维综合审核结论")) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(rep.conclusions.enumerated()), id: \.offset) { idx, conclusion in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(conclusionColor(conclusion))
                                    .frame(width: 7, height: 7)
                                Text(idx < rep.conclusionLabels.count ? rep.conclusionLabels[idx] : conclusion.displayName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(CobaltypeTheme.inkPrimary)
                            }
                        }
                    }
                }

                if let aigc = rep.aigcLayer, !aigc.records.isEmpty {
                    declarationSection(aigc)
                }

                // Layer A: Metadata & Editable AI Claims
                dossierSection(overline: L("LAYER A · 文件结构与可编辑元数据声明（非密码学验证）")) {
                    VStack(alignment: .leading, spacing: 6) {
                        kvRow(L("生成工具"), rep.metadataLayer.generatorTool ?? L("未检出"))
                        kvRow(L("模型 / 权重"), rep.metadataLayer.modelName ?? L("未检出"))
                        kvRow("Digital Source Type", rep.metadataLayer.digitalSourceType ?? L("未检出"))
                        kvRow(L("软件标识"), rep.metadataLayer.softwareTag ?? L("未检出"))
                        if let prompt = rep.metadataLayer.promptSummary {
                            kvRow(L("Prompt 摘要"), prompt)
                        }
                        if rep.metadataLayer.hasComfyUIWorkflow {
                            kvRow("ComfyUI Workflow", L("检测到工作流图（{0} 个节点）", rep.metadataLayer.comfyUINodeCount ?? 0), highlight: CobaltypeTheme.editorialCobaltInk)
                        }
                        kvRow(L("隐私元数据风险"), rep.metadataLayer.metadataAudit.privacyFields.isEmpty ? L("无 GPS/设备序列号") : rep.metadataLayer.metadataAudit.privacyFields.joined(separator: ", "))
                    }
                }

                // Layer B: C2PA Content Credentials
                dossierSection(overline: L("LAYER B · C2PA 密码学内容凭证验证")) {
                    VStack(alignment: .leading, spacing: 6) {
                        kvRow(L("验证状态"), rep.c2paLayer.statusLabel, highlight: rep.c2paLayer.status == .invalidTampered ? CobaltypeTheme.destructiveRed : CobaltypeTheme.editorialCobaltInk)
                        kvRow(L("包含 Manifest"), rep.c2paLayer.hasManifest ? L("是（{0}）", rep.c2paLayer.isEmbedded ? L("内嵌") : L("远程")) : L("否"))
                        if let sig = rep.c2paLayer.signatureValid {
                            kvRow(L("密码学签名"), sig ? L("有效") : L("无效 / 已损坏"), highlight: sig ? CobaltypeTheme.signalGreen : CobaltypeTheme.destructiveRed)
                        }
                        if let hash = rep.c2paLayer.assetBindingValid {
                            kvRow(L("资产哈希绑定"), hash ? L("匹配") : L("不匹配（像素/字节被篡改）"), highlight: hash ? CobaltypeTheme.signalGreen : CobaltypeTheme.destructiveRed)
                        }
                        if let issuer = rep.c2paLayer.issuer ?? rep.c2paLayer.signerCommonName {
                            kvRow(L("签发者"), issuer)
                        }
                        if let gen = rep.c2paLayer.claimGenerator {
                            kvRow(L("声明生成器"), gen)
                        }
                        if !rep.c2paLayer.actions.isEmpty {
                            kvRow(L("操作历史"), rep.c2paLayer.actions.map(\.action).joined(separator: " → "))
                        }
                    }
                }

                if let aigc = rep.aigcLayer, aigc.records.isEmpty {
                    declarationSection(aigc)
                }

                let localChecks = rep.watermarkLayer.filter { $0.detectorId != "google_synthid_image" }
                if !localChecks.isEmpty {
                    dossierSection(overline: L("LAYER D · 可见水印与文字线索")) {
                        ForEach(localChecks) { wm in
                            kvRow(wm.detectorName, wm.note)
                        }
                    }
                }

                // Layer E: Auxiliary Statistical Clues
                if let stats = rep.statisticalLayer {
                    dossierSection(overline: L("LAYER E · vDSP 辅助统计")) {
                        VStack(alignment: .leading, spacing: 6) {
                            kvRow(L("高频能量占比"), String(format: "%.4f", stats.highFreqEnergyRatio))
                            kvRow(L("频谱周期指数"), String(format: "%.4f", stats.spectralPeriodicityIndex))
                            kvRow(L("噪声分布均匀度"), String(format: "%.4f", stats.noiseVarianceUniformity))
                            ForEach(stats.observations, id: \.self) { obs in
                                Text("• \(obs)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(CobaltypeTheme.inkSecondary)
                            }
                            Text(stats.disclaimer)
                                .font(.system(size: 11))
                                .foregroundStyle(CobaltypeTheme.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 2)
                        }
                    }
                }

                if let synthID = rep.watermarkLayer.first(where: { $0.detectorId == "google_synthid_image" }) {
                    dossierSection(overline: L("LAYER F · SynthID 手动验证")) {
                        Text(synthID.note)
                            .font(.system(size: 12))
                            .foregroundStyle(CobaltypeTheme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Link(destination: SynthIDWatermarkDetector.verificationURL) {
                            Label(L("打开 Google 官方验证页面"), systemImage: "arrow.up.right.square")
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                }

                // Mandatory Honesty Caveats
                dossierSection(overline: L("DISCLAIMER · 审核边界与诚实说明")) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(rep.caveats, id: \.self) { caveat in
                            Text("· \(caveat)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(CobaltypeTheme.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } else {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(L("正在审核来源声明、签名与水印…"))
                        .font(.system(size: 13))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                }
                .padding(24)
            }
        }
    }

    private func declarationSection(_ report: AIGCMetadataReport) -> some View {
        dossierSection(overline: L("LAYER C · GB 45438—2025 生成与传播声明")) {
            ForEach(Array(report.records.enumerated()), id: \.offset) { index, record in
                if index > 0 { HairlineDivider() }
                ForEach(record.displayFields, id: \.key) { field in
                    kvRow(field.key, field.value)
                }
            }
            ForEach(report.notices, id: \.self) { note in
                Text(note)
                    .font(.system(size: 11.5))
                    .foregroundStyle(CobaltypeTheme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dossierSection<Content: View>(overline: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(overline)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .tracking(0.6)
                .foregroundStyle(CobaltypeTheme.inkMuted)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                .fill(CobaltypeTheme.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                .strokeBorder(CobaltypeTheme.hairline, lineWidth: 1)
        )
    }

    private func kvRow(_ key: String, _ value: String, highlight: Color? = nil) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(key)
                .font(.system(size: 12))
                .foregroundStyle(CobaltypeTheme.inkMuted)
                .frame(width: 132, alignment: .leading)
            Text(value)
                .font(.system(size: 12, weight: highlight != nil ? .semibold : .regular, design: .monospaced))
                .foregroundStyle(highlight ?? CobaltypeTheme.inkPrimary)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    private func conclusionColor(_ c: ForensicsConclusion) -> Color {
        switch c {
        case .trustedC2PAAIGenerated, .trustedC2PAAIEdited: return CobaltypeTheme.editorialCobalt
        case .unverifiedAIMetadataClaim, .supportedWatermarkDetected, .suspiciousStatisticalClues: return CobaltypeTheme.signalOrange
        case .provenanceAnomalyOrIncomplete: return CobaltypeTheme.destructiveRed
        case .noAIEvidenceFound: return CobaltypeTheme.inkSecondary
        case .insufficientDetectionCapability: return CobaltypeTheme.inkMuted
        }
    }
}

// MARK: - 6. Recipe Engine Pipeline Stage View

struct RecipePipelineView: View {
    @Bindable var viewModel: WorkspaceViewModel
    let item: WorkspaceImageItem
    var useScrollView: Bool = true

    var body: some View {
        ZStack {
            CobaltypeTheme.stageBackground

            if useScrollView {
                ScrollView {
                    pipelineContent
                        .padding(24)
                }
            } else {
                pipelineContent
                    .padding(24)
            }
        }
    }

    private var pipelineContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("RECIPE ENGINE · 内存级自动化流水线"))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(CobaltypeTheme.editorialCobaltInk)
                    Text(viewModel.activeRecipe.name)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                    if let desc = viewModel.activeRecipe.description {
                        Text(desc)
                            .font(.system(size: 12))
                            .foregroundStyle(CobaltypeTheme.inkSecondary)
                    }
                }
                Spacer()
                NeutralFormatTag(text: "v\(viewModel.activeRecipe.schemaVersion) · " + L("{0}步", viewModel.activeRecipe.steps.count))
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                    .fill(CobaltypeTheme.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                    .strokeBorder(CobaltypeTheme.hairlineStrong, lineWidth: 1)
            )

            // Step Cards Chain
            ForEach(Array(viewModel.activeRecipe.steps.enumerated()), id: \.element.id) { idx, step in
                let telemetry = viewModel.recipeExecutionReport?.steps.first(where: { $0.stepId == step.id })
                let dryStep = viewModel.recipeDryRunPlan?.steps.first(where: { $0.stepId == step.id })

                HStack(spacing: 12) {
                    Text(String(format: "%02d", idx + 1))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(step.enabled ? CobaltypeTheme.editorialCobaltInk : CobaltypeTheme.inkMuted)
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(step.enabled ? CobaltypeTheme.editorialIceTint : CobaltypeTheme.controlTray)
                        )

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(step.type.displayName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(step.enabled ? CobaltypeTheme.inkPrimary : CobaltypeTheme.inkMuted)
                            NeutralFormatTag(text: step.type.rawValue)
                            if let tel = telemetry {
                                NeutralFormatTag(text: "\(tel.status) · \(tel.elapsedMs)ms")
                            }
                        }
                        if let tel = telemetry {
                            Text(tel.summary)
                                .font(.system(size: 11.5))
                                .foregroundStyle(tel.status == "failed" ? CobaltypeTheme.destructiveRed : CobaltypeTheme.inkSecondary)
                        } else if let dry = dryStep {
                            Text(dry.willExecute ? dry.summary : L("跳过：{0}", dry.skipReason ?? L("未启用")))
                                .font(.system(size: 11.5))
                                .foregroundStyle(CobaltypeTheme.inkSecondary)
                        }
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        StudioButton(style: .tile, height: .compact) {
                            viewModel.moveRecipeStep(index: idx, direction: -1)
                        } label: {
                            Image(systemName: "arrow.up").font(.system(size: 10, weight: .semibold))
                        }
                        .disabled(idx == 0)

                        StudioButton(style: .tile, height: .compact) {
                            viewModel.moveRecipeStep(index: idx, direction: 1)
                        } label: {
                            Image(systemName: "arrow.down").font(.system(size: 10, weight: .semibold))
                        }
                        .disabled(idx == viewModel.activeRecipe.steps.count - 1)

                        StudioToggle(isOn: Binding(
                            get: { step.enabled },
                            set: { _ in viewModel.toggleRecipeStep(id: step.id) }
                        ))
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                        .fill(CobaltypeTheme.elevatedSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                        .strokeBorder(step.enabled ? CobaltypeTheme.hairline : CobaltypeTheme.hairline.opacity(0.5), lineWidth: 1)
                )
            }

            // Resulting Preview if Executed
            if let preview = item.compressedPreview, let rep = viewModel.recipeExecutionReport {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(L("EXECUTION OUTPUT · 流水线成片预览"))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(CobaltypeTheme.inkMuted)
                        Spacer()
                        NeutralFormatTag(text: "\(rep.finalWidth)×\(rep.finalHeight) · \(FormatHelpers.formatBytes(rep.finalBytes ?? 0)) · \(rep.elapsedMs)ms")
                    }
                    Image(nsImage: preview)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 280)
                        .clipShape(RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusControl, style: .continuous)
                                .strokeBorder(CobaltypeTheme.hairline, lineWidth: 1)
                        )
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                        .fill(CobaltypeTheme.elevatedSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: CobaltypeTheme.radiusRow, style: .continuous)
                        .strokeBorder(CobaltypeTheme.hairlineStrong, lineWidth: 1)
                )
            }
        }
    }
}
