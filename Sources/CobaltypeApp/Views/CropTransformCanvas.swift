import CobaltypeCore
import SwiftUI

/// Interactive precision Crop & Rotate canvas styled after dinggao.design workbenches:
/// `#F8F9FB` stage, crisp 4pt square-rounded crop handles, `#38BDF8` active highlight,
/// and a single floating frosted-glass HUD capsule at the bottom.
struct CropTransformCanvas: View {
    @Bindable var viewModel: WorkspaceViewModel
    let item: WorkspaceImageItem

    @State private var dragStartCrop: NormalizedCropRect?
    @State private var activeHandle: HandleKind?
    @State private var isDropTargeted = false

    private enum HandleKind: Equatable {
        case move
        case topLeft, topRight, bottomLeft, bottomRight
    }

    private var hasEdits: Bool {
        viewModel.transformRotation != .deg0
            || viewModel.transformFlipH
            || viewModel.transformFlipV
            || !viewModel.normalizedCrop.isFullImage
    }

    var body: some View {
        ZStack {
            CobaltypeTheme.stageBackground
                .ignoresSafeArea()

            if viewModel.previewTransformOutput, let finalImg = item.compressedPreview {
                GeometryReader { geo in
                    let imgW = CGFloat(max(1, item.activeOutputWidth ?? Int(finalImg.size.width)))
                    let imgH = CGFloat(max(1, item.activeOutputHeight ?? Int(finalImg.size.height)))
                    let availW = max(120, geo.size.width - 72)
                    let availH = max(120, geo.size.height - 108)
                    let fit = min(availW / imgW, availH / imgH, 1.0)

                    ZStack {
                        if item.loaded.info.hasEffectiveAlpha {
                            CheckerboardView(tileSize: 10)
                        } else {
                            CobaltypeTheme.elevatedSurface
                        }
                        Image(nsImage: finalImg)
                            .resizable()
                            .interpolation(.high)
                    }
                    .frame(width: imgW * fit, height: imgH * fit)
                    .clipShape(RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: CobaltypeTheme.radiusStage, style: .continuous)
                            .strokeBorder(CobaltypeTheme.hairline, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.08), radius: 20, y: 8)
                    .position(x: geo.size.width / 2, y: (geo.size.height - 50) / 2)
                }
            } else {
                let baseImage = item.transformBasePreview ?? item.originalPreview
                let postDims = ImageOperationsEngine.postRotateDimensions(
                    width: item.loaded.info.width,
                    height: item.loaded.info.height,
                    rotation: viewModel.transformRotation
                )

                GeometryReader { geo in
                    let imgW = CGFloat(max(1, postDims.width))
                    let imgH = CGFloat(max(1, postDims.height))
                    let availW = max(120, geo.size.width - 72)
                    let availH = max(120, geo.size.height - 108)
                    let fit = min(availW / imgW, availH / imgH, 1.0)
                    let dispW = imgW * fit
                    let dispH = imgH * fit

                    let crop = viewModel.normalizedCrop
                    let rectX = crop.x * dispW
                    let rectY = crop.y * dispH
                    let rectW = max(16, crop.width * dispW)
                    let rectH = max(16, crop.height * dispH)
                    let pixelRect = crop.toPixelRect(imageWidth: postDims.width, imageHeight: postDims.height)

                    ZStack(alignment: .topLeading) {
                        if item.loaded.info.hasEffectiveAlpha {
                            CheckerboardView(tileSize: 10)
                        } else {
                            CobaltypeTheme.elevatedSurface
                        }

                        Image(nsImage: baseImage)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: dispW, height: dispH)

                        Path { path in
                            path.addRect(CGRect(x: 0, y: 0, width: dispW, height: dispH))
                            path.addRect(CGRect(x: rectX, y: rectY, width: rectW, height: rectH))
                        }
                        .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
                        .allowsHitTesting(false)

                        ZStack {
                            Rectangle()
                                .fill(Color.clear)
                                .contentShape(Rectangle())
                                .gesture(makeDragGesture(handle: .move, dispW: dispW, dispH: dispH, imgW: postDims.width, imgH: postDims.height))

                            Path { path in
                                for step in [1.0 / 3.0, 2.0 / 3.0] {
                                    path.move(to: CGPoint(x: rectW * step, y: 0))
                                    path.addLine(to: CGPoint(x: rectW * step, y: rectH))
                                    path.move(to: CGPoint(x: 0, y: rectH * step))
                                    path.addLine(to: CGPoint(x: rectW, y: rectH * step))
                                }
                            }
                            .stroke(Color.white.opacity(activeHandle != nil ? 0.55 : 0.28), lineWidth: 0.75)
                            .allowsHitTesting(false)

                            Rectangle()
                                .strokeBorder(Color.white, lineWidth: 1.25)
                                .shadow(color: .black.opacity(0.28), radius: 2)
                                .allowsHitTesting(false)

                            // Crisp 5pt monospace coordinate badge
                            VStack {
                                Text("\(String(pixelRect.width)) × \(String(pixelRect.height))")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(CobaltypeTheme.editorialCobalt.opacity(0.90))
                                    )
                                    .padding(.top, 8)
                                Spacer()
                            }
                            .allowsHitTesting(false)
                        }
                        .frame(width: rectW, height: rectH)
                        .offset(x: rectX, y: rectY)

                        // 4 Precision Rounded-Square Corner Handles (radius 3.5pt)
                        cornerHandle(at: CGPoint(x: rectX, y: rectY), kind: .topLeft, dispW: dispW, dispH: dispH, imgW: postDims.width, imgH: postDims.height)
                        cornerHandle(at: CGPoint(x: rectX + rectW, y: rectY), kind: .topRight, dispW: dispW, dispH: dispH, imgW: postDims.width, imgH: postDims.height)
                        cornerHandle(at: CGPoint(x: rectX, y: rectY + rectH), kind: .bottomLeft, dispW: dispW, dispH: dispH, imgW: postDims.width, imgH: postDims.height)
                        cornerHandle(at: CGPoint(x: rectX + rectW, y: rectY + rectH), kind: .bottomRight, dispW: dispW, dispH: dispH, imgW: postDims.width, imgH: postDims.height)
                    }
                    .frame(width: dispW, height: dispH)
                    .shadow(color: .black.opacity(0.08), radius: 20, y: 8)
                    .position(x: geo.size.width / 2, y: (geo.size.height - 50) / 2)
                }
            }

            // Bottom Floating Canvas HUD
            VStack {
                Spacer()
                FloatingCanvasHUD {
                    hudIconAction("rotate.left", title: L("左转")) { viewModel.rotateLeft() }
                    hudIconAction("rotate.right", title: L("右转")) { viewModel.rotateRight() }

                    Rectangle().fill(CobaltypeTheme.hairline).frame(width: 1, height: 16)

                    hudToggleIcon("arrow.left.and.right.righttriangle.left.righttriangle.right", active: viewModel.transformFlipH, help: L("水平翻转")) {
                        viewModel.transformFlipH.toggle()
                    }
                    hudToggleIcon("arrow.up.and.down.righttriangle.up.righttriangle.down", active: viewModel.transformFlipV, help: L("垂直翻转")) {
                        viewModel.transformFlipV.toggle()
                    }

                    Rectangle().fill(CobaltypeTheme.hairline).frame(width: 1, height: 16)

                    Button {
                        withAnimation(CobaltypeTheme.snapSpring) {
                            viewModel.previewTransformOutput.toggle()
                        }
                    } label: {
                        Text(L("预览结果"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(viewModel.previewTransformOutput ? CobaltypeTheme.inkInverse : CobaltypeTheme.inkPrimary)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(
                                Capsule().fill(viewModel.previewTransformOutput ? CobaltypeTheme.editorialCobalt : CobaltypeTheme.controlTray)
                            )
                    }
                    .buttonStyle(.plain)

                    if hasEdits {
                        Button {
                            viewModel.resetTransform()
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(CobaltypeTheme.inkSecondary)
                                .frame(width: 26, height: 26)
                                .background(CobaltypeTheme.controlTray, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help(L("重置"))
                    }
                }
                .padding(.bottom, 16)
            }
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers, viewModel: viewModel)
        }
    }

    private func hudIconAction(_ systemName: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemName).font(.system(size: 11, weight: .medium))
                Text(title).font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(CobaltypeTheme.inkPrimary)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(CobaltypeTheme.controlTray, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func hudToggleIcon(_ systemName: String, active: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(active ? CobaltypeTheme.inkInverse : CobaltypeTheme.inkSecondary)
                .frame(width: 26, height: 26)
                .background(active ? CobaltypeTheme.editorialCobalt : CobaltypeTheme.controlTray, in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func cornerHandle(
        at point: CGPoint,
        kind: HandleKind,
        dispW: CGFloat,
        dispH: CGFloat,
        imgW: Int,
        imgH: Int
    ) -> some View {
        let active = activeHandle == kind
        return RoundedRectangle(cornerRadius: 3.5, style: .continuous)
            .fill(Color.white)
            .frame(width: active ? 15 : 12, height: active ? 15 : 12)
            .overlay(
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .strokeBorder(active ? CobaltypeTheme.editorialCobaltHover : CobaltypeTheme.editorialCobalt, lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.20), radius: active ? 5 : 2, y: 1)
            .animation(CobaltypeTheme.snapSpring, value: active)
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
            .position(point)
            .gesture(makeDragGesture(handle: kind, dispW: dispW, dispH: dispH, imgW: imgW, imgH: imgH))
    }

    private func makeDragGesture(
        handle: HandleKind,
        dispW: CGFloat,
        dispH: CGFloat,
        imgW: Int,
        imgH: Int
    ) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                activeHandle = handle
                let base = dragStartCrop ?? viewModel.normalizedCrop
                if dragStartCrop == nil { dragStartCrop = base }

                let dx = Double(value.translation.width / max(dispW, 1))
                let dy = Double(value.translation.height / max(dispH, 1))
                let minSize = 0.05
                let lockedRatio = viewModel.transformAspectPreset.ratio
                let imgAspect = Double(imgW) / Double(max(1, imgH))

                switch handle {
                case .move:
                    let nx = max(0, min(1.0 - base.width, base.x + dx))
                    let ny = max(0, min(1.0 - base.height, base.y + dy))
                    viewModel.normalizedCrop = NormalizedCropRect(x: nx, y: ny, width: base.width, height: base.height)

                case .bottomRight:
                    var nw = max(minSize, min(1.0 - base.x, base.width + dx))
                    var nh = max(minSize, min(1.0 - base.y, base.height + dy))
                    if let ratio = lockedRatio {
                        nh = nw * imgAspect / ratio
                        if base.y + nh > 1.0 { nh = 1.0 - base.y; nw = nh * ratio / imgAspect }
                    }
                    viewModel.normalizedCrop = NormalizedCropRect(x: base.x, y: base.y, width: nw, height: nh)

                case .topLeft:
                    let right = base.x + base.width
                    let bottom = base.y + base.height
                    var nw = max(minSize, min(right, base.width - dx))
                    var nh = max(minSize, min(bottom, base.height - dy))
                    if let ratio = lockedRatio {
                        nh = nw * imgAspect / ratio
                        if nh > bottom { nh = bottom; nw = nh * ratio / imgAspect }
                    }
                    viewModel.normalizedCrop = NormalizedCropRect(x: right - nw, y: bottom - nh, width: nw, height: nh)

                case .topRight:
                    let bottom = base.y + base.height
                    var nw = max(minSize, min(1.0 - base.x, base.width + dx))
                    var nh = max(minSize, min(bottom, base.height - dy))
                    if let ratio = lockedRatio {
                        nh = nw * imgAspect / ratio
                        if nh > bottom { nh = bottom; nw = nh * ratio / imgAspect }
                    }
                    viewModel.normalizedCrop = NormalizedCropRect(x: base.x, y: bottom - nh, width: nw, height: nh)

                case .bottomLeft:
                    let right = base.x + base.width
                    var nw = max(minSize, min(right, base.width - dx))
                    var nh = max(minSize, min(1.0 - base.y, base.height + dy))
                    if let ratio = lockedRatio {
                        nh = nw * imgAspect / ratio
                        if base.y + nh > 1.0 { nh = 1.0 - base.y; nw = nh * ratio / imgAspect }
                    }
                    viewModel.normalizedCrop = NormalizedCropRect(x: right - nw, y: base.y, width: nw, height: nh)
                }
            }
            .onEnded { _ in
                dragStartCrop = nil
                activeHandle = nil
            }
    }
}
