import CobaltypeCore
import SwiftUI

/// Serene `#F8F9FB` studio stage inspired by dinggao.design workbenches:
/// 14pt framed preview, crisp 6pt corner labels, precision studio split handle,
/// and a single floating frosted-glass HUD capsule at the bottom.
struct ImageCompareCanvas: View {
    @Bindable var viewModel: WorkspaceViewModel
    let item: WorkspaceImageItem

    @State private var panOffset: CGSize = .zero
    @State private var dragStartPan: CGSize = .zero
    @State private var isDraggingSplit: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var lastMagnifyValue: CGFloat = 1.0

    var body: some View {
        ZStack {
            CobaltypeTheme.stageBackground
                .ignoresSafeArea()

            GeometryReader { geo in
                let canvasSize = geo.size
                let baseSize = computeDisplaySize(in: canvasSize)

                ZStack {
                    imageStage(width: baseSize.width, height: baseSize.height)
                        .frame(width: baseSize.width, height: baseSize.height)
                        .shadow(color: .black.opacity(0.07), radius: 20, y: 8)
                        .shadow(color: .black.opacity(0.03), radius: 3, y: 1)
                        .offset(viewModel.isFitToWindow ? .zero : panOffset)
                }
                .frame(width: canvasSize.width, height: canvasSize.height)
                .contentShape(Rectangle())
                .gesture(panGesture)
                .gesture(magnifyGesture)
            }
            .padding(.bottom, 60)
            .onChange(of: item.id) { _, _ in
                panOffset = .zero
                dragStartPan = .zero
            }
            .onChange(of: viewModel.isFitToWindow) { _, isFit in
                if isFit {
                    withAnimation(CobaltypeTheme.snapSpring) {
                        panOffset = .zero
                        dragStartPan = .zero
                    }
                }
            }

            // Processing overlay pill
            VStack {
                if case .compressing(_, let stage) = item.state {
                    FloatingCanvasHUD {
                        ProgressView().controlSize(.small)
                        Text(stage)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(CobaltypeTheme.inkPrimary)
                    }
                    .padding(.top, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            .animation(CobaltypeTheme.snapSpring, value: item.state.isCompressing)

            // Single Floating Canvas HUD (strictly the ONLY capsule bar in the UI)
            VStack {
                Spacer()
                bottomControlBar
                    .padding(.bottom, 16)
            }

            if isDropTargeted {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(CobaltypeTheme.signalSky, lineWidth: 1.5)
                    .background(CobaltypeTheme.signalSky.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(16)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers, viewModel: viewModel)
        }
    }

    // MARK: - Image Stage & Studio Split Handle

    @ViewBuilder
    private func imageStage(width: CGFloat, height: CGFloat) -> some View {
        let origImg = item.originalPreview
        let compImg = item.compressedPreview ?? origImg
        let effectiveMode: CanvasCompareMode = viewModel.showOriginalHold ? .original : viewModel.compareMode

        ZStack {
            if item.loaded.info.hasEffectiveAlpha {
                CheckerboardView(tileSize: 10)
            } else {
                CobaltypeTheme.elevatedSurface
            }

            switch effectiveMode {
            case .original:
                Image(nsImage: origImg)
                    .resizable()
                    .interpolation(zoomInterpolation)
                    .frame(width: width, height: height)
                    .overlay(alignment: .topLeading) {
                        cornerTag(L("原图 · {0}", FormatHelpers.formatBytes(item.loaded.info.byteCount)))
                    }

            case .compressed:
                Image(nsImage: compImg)
                    .resizable()
                    .interpolation(zoomInterpolation)
                    .frame(width: width, height: height)
                    .overlay(alignment: .topTrailing) {
                        if let bytes = item.activeOutputBytes {
                            cornerTag(L("处理后 · {0}", FormatHelpers.formatBytes(bytes)), darkInk: true)
                        }
                    }

            case .splitSlider:
                let splitX = max(0, min(width, width * viewModel.splitPosition))

                Image(nsImage: compImg)
                    .resizable()
                    .interpolation(zoomInterpolation)
                    .frame(width: width, height: height)

                // Left layer: Original (with independent checkerboard so PNG -> JPEG alpha flatten shows clearly)
                ZStack {
                    if item.loaded.info.hasEffectiveAlpha {
                        CheckerboardView(tileSize: 10)
                    } else {
                        CobaltypeTheme.elevatedSurface
                    }
                    Image(nsImage: origImg)
                        .resizable()
                        .interpolation(zoomInterpolation)
                        .frame(width: width, height: height)
                }
                .frame(width: width, height: height)
                .mask(
                    HStack(spacing: 0) {
                        Rectangle().frame(width: splitX)
                        Spacer(minLength: 0)
                    }
                )

                VStack {
                    HStack {
                        if splitX > 96 {
                            cornerTag(L("原图 · {0}", FormatHelpers.formatBytes(item.loaded.info.byteCount)))
                        }
                        Spacer()
                        if (width - splitX) > 106, let bytes = item.activeOutputBytes {
                            cornerTag(L("处理后 · {0}", FormatHelpers.formatBytes(bytes)), darkInk: true)
                        }
                    }
                    Spacer()
                }

                // Precision vertical hairline + Studio Rounded-Rect Split Cap (no fat bubble)
                ZStack {
                    Rectangle()
                        .fill(isDraggingSplit ? CobaltypeTheme.signalSky : Color.white.opacity(0.92))
                        .frame(width: 1.25, height: height)
                        .shadow(color: .black.opacity(0.22), radius: 2)

                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(CobaltypeTheme.elevatedSurface.opacity(0.95))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(
                                    isDraggingSplit ? CobaltypeTheme.signalBlue : CobaltypeTheme.hairlineStrong,
                                    lineWidth: 1
                                )
                        )
                        .overlay(
                            HStack(spacing: 3) {
                                Image(systemName: "chevron.left")
                                Image(systemName: "chevron.right")
                            }
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(isDraggingSplit ? CobaltypeTheme.signalBlue : CobaltypeTheme.inkPrimary)
                        )
                        .frame(width: isDraggingSplit ? 30 : 26, height: isDraggingSplit ? 38 : 34)
                        .shadow(color: .black.opacity(0.14), radius: isDraggingSplit ? 8 : 4, y: 2)
                        .animation(CobaltypeTheme.snapSpring, value: isDraggingSplit)
                }
                .frame(width: 40, height: height)
                .contentShape(Rectangle())
                .position(x: splitX, y: height / 2)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDraggingSplit = true
                            let next = Double(value.location.x / max(width, 1))
                            viewModel.splitPosition = min(0.98, max(0.02, next))
                        }
                        .onEnded { _ in
                            isDraggingSplit = false
                        }
                )
                .onHover { hovering in
                    if hovering { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous)
                .strokeBorder(CobaltypeTheme.hairline, lineWidth: 1)
        )
    }

    /// Crisp 6pt rounded-rect canvas corner tag (porcelain white or editorial cobalt).
    private func cornerTag(_ text: String, darkInk: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(darkInk ? CobaltypeTheme.inkInverse : CobaltypeTheme.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(darkInk ? CobaltypeTheme.editorialCobalt.opacity(0.92) : CobaltypeTheme.hudGlassFill)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(darkInk ? Color.white.opacity(0.18) : CobaltypeTheme.hairline, lineWidth: 0.75)
            )
            .shadow(color: CobaltypeTheme.inkPrimary.opacity(0.08), radius: 4, y: 1.5)
            .padding(12)
    }

    // MARK: - Bottom Floating Canvas HUD

    private var bottomControlBar: some View {
        FloatingCanvasHUD {
            FloatingHUDSegmentedControl(
                options: CanvasCompareMode.allCases,
                selection: $viewModel.compareMode
            ) { L($0.rawValue) }

            // Press-and-hold Original peek
            HStack(spacing: 4) {
                Image(systemName: viewModel.showOriginalHold ? "eye.fill" : "eye")
                    .font(.system(size: 11, weight: .medium))
                Text(L("原图"))
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(viewModel.showOriginalHold ? CobaltypeTheme.inkInverse : CobaltypeTheme.inkSecondary)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(
                Capsule().fill(viewModel.showOriginalHold ? CobaltypeTheme.editorialCobalt : CobaltypeTheme.controlTray)
            )
            .animation(CobaltypeTheme.snapSpring, value: viewModel.showOriginalHold)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in viewModel.showOriginalHold = true }
                    .onEnded { _ in viewModel.showOriginalHold = false }
            )
            .help(L("按住查看原图"))

            Rectangle()
                .fill(CobaltypeTheme.hairline)
                .frame(width: 1, height: 16)

            HStack(spacing: 6) {
                Button { viewModel.zoomOut() } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                        .frame(width: 24, height: 24)
                        .background(CobaltypeTheme.controlTray, in: Circle())
                }
                .buttonStyle(.plain)
                .help(L("缩小 (⌘-)"))

                Menu {
                    Button(L("适应窗口 (⌘0)")) { viewModel.zoomFit() }
                    Button(L("实际像素 100% (⌘1)")) { viewModel.zoomActualPixels() }
                    Divider()
                    Button("50%") { viewModel.isFitToWindow = false; viewModel.zoomScale = 0.5 }
                    Button("200%") { viewModel.isFitToWindow = false; viewModel.zoomScale = 2.0 }
                    Button("400%") { viewModel.isFitToWindow = false; viewModel.zoomScale = 4.0 }
                } label: {
                    Text(viewModel.isFitToWindow ? L("适应") : "\(Int((viewModel.zoomScale * 100).rounded()))%")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(CobaltypeTheme.inkPrimary)
                        .frame(minWidth: 38)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button { viewModel.zoomIn() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(CobaltypeTheme.inkSecondary)
                        .frame(width: 24, height: 24)
                        .background(CobaltypeTheme.controlTray, in: Circle())
                }
                .buttonStyle(.plain)
                .help(L("放大 (⌘+)"))
            }
        }
    }

    // MARK: - Geometry & Gestures

    private var zoomInterpolation: Image.Interpolation {
        (!viewModel.isFitToWindow && viewModel.zoomScale >= 2.0) ? .none : .high
    }

    private func computeDisplaySize(in canvasSize: CGSize) -> CGSize {
        let imgW = CGFloat(max(1, item.loaded.info.width))
        let imgH = CGFloat(max(1, item.loaded.info.height))
        let pad: CGFloat = 60

        if viewModel.isFitToWindow {
            let availW = max(120, canvasSize.width - pad)
            let availH = max(120, canvasSize.height - pad)
            let fitScale = min(availW / imgW, availH / imgH, 1.0)
            return CGSize(width: imgW * fitScale, height: imgH * fitScale)
        } else {
            return CGSize(width: imgW * viewModel.zoomScale, height: imgH * viewModel.zoomScale)
        }
    }

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard !viewModel.isFitToWindow && !isDraggingSplit else { return }
                panOffset = CGSize(
                    width: dragStartPan.width + value.translation.width,
                    height: dragStartPan.height + value.translation.height
                )
            }
            .onEnded { _ in
                guard !viewModel.isFitToWindow && !isDraggingSplit else { return }
                dragStartPan = panOffset
            }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let delta = value.magnification / max(0.01, lastMagnifyValue)
                lastMagnifyValue = value.magnification
                viewModel.isFitToWindow = false
                viewModel.zoomScale = min(8.0, max(0.1, viewModel.zoomScale * delta))
            }
            .onEnded { _ in
                lastMagnifyValue = 1.0
            }
    }
}
