import CoreGraphics
import Foundation

public enum ImageOperationError: Error, LocalizedError, Sendable {
    case invalidDimensions(String)
    case invalidCropRect(String)
    case unsupportedOutputFormat(ImageFormat)
    case processingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidDimensions(let msg): return L("无效尺寸参数：{0}", msg)
        case .invalidCropRect(let msg): return L("无效裁剪区域：{0}", msg)
        case .unsupportedOutputFormat(let fmt): return L("不支持导出为 {0} 格式。", fmt.displayName)
        case .processingFailed(let msg): return L("图片处理失败：{0}", msg)
        }
    }
}

/// Core engine executing Resize, Format Conversion, and Crop/Rotate/Flip operations
/// with ICC color-profile preservation, alpha safety, and optimal lossless PNG encoding.
public struct ImageOperationsEngine: Sendable {
    public init() {}

    // MARK: - 1. Resize

    public func resize(loaded: LoadedImage, options: ResizeOptions) throws -> ImageOperationResult {
        let start = CFAbsoluteTimeGetCurrent()
        let srcW = loaded.info.width
        let srcH = loaded.info.height
        let hasAlpha = loaded.info.hasEffectiveAlpha

        let plan = try computeResizePlan(
            srcWidth: srcW,
            srcHeight: srcH,
            mode: options.mode,
            preventUpscaling: options.preventUpscaling
        )

        var workingPixels = loaded.rgbaPixels
        var workingW = srcW
        var workingH = srcH
        var workingCG = loaded.cgImage

        // If `fill` mode requires center-cropping after proportional scaling:
        if let preScaleW = plan.scaleWidth, let preScaleH = plan.scaleHeight,
           (preScaleW != srcW || preScaleH != srcH) {
            guard let scaled = ImageResizer.resize(
                rgbaPixels: workingPixels,
                srcWidth: workingW,
                srcHeight: workingH,
                dstWidth: preScaleW,
                dstHeight: preScaleH,
                colorSpace: loaded.colorSpace,
                hasAlpha: hasAlpha
            ) else {
                throw ImageOperationError.processingFailed(L("Lanczos 缩放执行失败。"))
            }
            workingPixels = scaled.rgbaPixels
            workingW = scaled.width
            workingH = scaled.height
            workingCG = scaled.cgImage
        }

        if let crop = plan.centerCrop {
            let cropped = cropStraightRGBA(
                workingPixels,
                width: workingW,
                height: workingH,
                rect: crop
            )
            workingPixels = cropped
            workingW = crop.width
            workingH = crop.height
            guard let cg = ImageLoader.makeCGImage(
                rgbaPixels: workingPixels,
                width: workingW,
                height: workingH,
                colorSpace: loaded.colorSpace,
                hasAlpha: hasAlpha
            ) else {
                throw ImageOperationError.processingFailed(L("构建裁剪图像失败。"))
            }
            workingCG = cg
        }

        let targetFmt = resolveOutputFormat(requested: options.outputFormat, source: loaded.info.format, hasAlpha: hasAlpha)
        let data = try encodeSurface(
            cgImage: workingCG,
            rgbaPixels: workingPixels,
            width: workingW,
            height: workingH,
            loaded: loaded,
            format: targetFmt,
            quality: options.quality,
            backgroundColor: .white,
            stripMetadata: options.stripMetadata
        )

        let elapsed = CFAbsoluteTimeGetCurrent() - start
        let summary = (workingW == srcW && workingH == srcH)
            ? L("保持原尺寸（{0} × {1}）", workingW, workingH)
            : L("Lanczos 高质量缩放：{0}×{1} → {2}×{3}", srcW, srcH, workingW, workingH)

        return ImageOperationResult(
            operation: "resize",
            outputData: data,
            outputFormat: targetFmt,
            originalBytes: loaded.info.byteCount,
            outputBytes: data.count,
            originalWidth: srcW,
            originalHeight: srcH,
            outputWidth: workingW,
            outputHeight: workingH,
            summary: summary,
            elapsedSeconds: elapsed
        )
    }

    // MARK: - 2. Format Conversion

    public func convert(loaded: LoadedImage, options: ConvertOptions) throws -> ImageOperationResult {
        let start = CFAbsoluteTimeGetCurrent()
        let fmt = options.targetFormat
        guard fmt.canEncodeNatively else {
            throw ImageOperationError.unsupportedOutputFormat(fmt)
        }

        let data = try encodeSurface(
            cgImage: loaded.cgImage,
            rgbaPixels: loaded.rgbaPixels,
            width: loaded.info.width,
            height: loaded.info.height,
            loaded: loaded,
            format: fmt,
            quality: options.quality,
            backgroundColor: options.backgroundColor,
            stripMetadata: options.stripMetadata
        )

        let elapsed = CFAbsoluteTimeGetCurrent() - start
        var detail = "\(loaded.info.format.displayName) → \(fmt.displayName)"
        if fmt.supportsLossyQuality {
            detail += String(format: L("（品质 %.0f%%）"), options.quality * 100)
        } else if fmt == .png {
            detail += L("（Zlib-9 无损优化）")
        }
        if !fmt.supportsAlpha && loaded.info.hasEffectiveAlpha {
            detail += L(" · 透明底填充 {0}", options.backgroundColor.hexString)
        }

        return ImageOperationResult(
            operation: "convert",
            outputData: data,
            outputFormat: fmt,
            originalBytes: loaded.info.byteCount,
            outputBytes: data.count,
            originalWidth: loaded.info.width,
            originalHeight: loaded.info.height,
            outputWidth: loaded.info.width,
            outputHeight: loaded.info.height,
            summary: detail,
            elapsedSeconds: elapsed
        )
    }

    // MARK: - 3. Crop, Rotate & Flip

    /// Preview pixel dimensions AFTER rotation & flipping (before cropping).
    public static func postRotateDimensions(width: Int, height: Int, rotation: RotationAngle) -> (width: Int, height: Int) {
        switch rotation {
        case .deg90, .deg270:
            return (height, width)
        case .deg0, .deg180:
            return (width, height)
        }
    }

    /// Compute the centered pixel crop rectangle for an aspect ratio (`width / height`).
    public static func centeredCropRect(imageWidth: Int, imageHeight: Int, aspectRatio: Double) -> PixelCropRect {
        let w = Double(imageWidth)
        let h = Double(imageHeight)
        let currentRatio = w / max(1.0, h)
        let cropW: Int
        let cropH: Int
        if currentRatio > aspectRatio {
            cropH = imageHeight
            cropW = max(1, min(imageWidth, Int((h * aspectRatio).rounded())))
        } else {
            cropW = imageWidth
            cropH = max(1, min(imageHeight, Int((w / aspectRatio).rounded())))
        }
        let x = max(0, (imageWidth - cropW) / 2)
        let y = max(0, (imageHeight - cropH) / 2)
        return PixelCropRect(x: x, y: y, width: cropW, height: cropH)
    }

    /// Generate a rotated & flipped preview `CGImage` (without applying crop) for interactive GUI crop overlay.
    public func makeRotatedFlippedCGImage(
        loaded: LoadedImage,
        rotation: RotationAngle,
        flipHorizontal: Bool,
        flipVertical: Bool
    ) -> CGImage? {
        if rotation == .deg0 && !flipHorizontal && !flipVertical {
            return loaded.cgImage
        }
        let (pixels, w, h) = applyRotateAndFlip(
            rgbaPixels: loaded.rgbaPixels,
            width: loaded.info.width,
            height: loaded.info.height,
            rotation: rotation,
            flipHorizontal: flipHorizontal,
            flipVertical: flipVertical
        )
        return ImageLoader.makeCGImage(
            rgbaPixels: pixels,
            width: w,
            height: h,
            colorSpace: loaded.colorSpace,
            hasAlpha: loaded.info.hasEffectiveAlpha
        )
    }

    public func transform(loaded: LoadedImage, options: TransformOptions) throws -> ImageOperationResult {
        let start = CFAbsoluteTimeGetCurrent()
        let origW = loaded.info.width
        let origH = loaded.info.height

        // Step 1 & 2: Exact bit-preserving Rotate -> Flip on straight RGBA8 pixels (zero interpolation blur!)
        var (pixels, w, h) = applyRotateAndFlip(
            rgbaPixels: loaded.rgbaPixels,
            width: origW,
            height: origH,
            rotation: options.rotation,
            flipHorizontal: options.flipHorizontal,
            flipVertical: options.flipVertical
        )

        var actions: [String] = []
        if options.rotation != .deg0 {
            actions.append(L("旋转 {0}°", options.rotation.rawValue))
        }
        if options.flipHorizontal { actions.append(L("水平翻转")) }
        if options.flipVertical { actions.append(L("垂直翻转")) }

        // Step 3: Crop (explicit pixel rect takes priority over centered aspect ratio)
        let resolvedCrop: PixelCropRect?
        if let explicit = options.cropRect {
            let cx = max(0, min(w - 1, explicit.x))
            let cy = max(0, min(h - 1, explicit.y))
            let cw = min(w - cx, explicit.width)
            let ch = min(h - cy, explicit.height)
            guard cw > 0, ch > 0 else {
                throw ImageOperationError.invalidCropRect(L("裁剪区域超出图片边界 ({0}×{1})。", w, h))
            }
            resolvedCrop = PixelCropRect(x: cx, y: cy, width: cw, height: ch)
        } else if let ratio = options.centeredAspectRatio, ratio > 0 {
            resolvedCrop = Self.centeredCropRect(imageWidth: w, imageHeight: h, aspectRatio: ratio)
        } else {
            resolvedCrop = nil
        }

        if let crop = resolvedCrop, !(crop.x == 0 && crop.y == 0 && crop.width == w && crop.height == h) {
            pixels = cropStraightRGBA(pixels, width: w, height: h, rect: crop)
            w = crop.width
            h = crop.height
            actions.append(L("裁剪 {0}×{1}", w, h))
        }

        guard let outCG = ImageLoader.makeCGImage(
            rgbaPixels: pixels,
            width: w,
            height: h,
            colorSpace: loaded.colorSpace,
            hasAlpha: loaded.info.hasEffectiveAlpha
        ) else {
            throw ImageOperationError.processingFailed(L("无法创建变换后的图像。"))
        }

        let targetFmt = resolveOutputFormat(
            requested: options.outputFormat,
            source: loaded.info.format,
            hasAlpha: loaded.info.hasEffectiveAlpha
        )
        let data = try encodeSurface(
            cgImage: outCG,
            rgbaPixels: pixels,
            width: w,
            height: h,
            loaded: loaded,
            format: targetFmt,
            quality: options.quality,
            backgroundColor: .white,
            stripMetadata: options.stripMetadata
        )

        let elapsed = CFAbsoluteTimeGetCurrent() - start
        let summary = actions.isEmpty ? L("原样输出（{0} × {1}）", w, h) : actions.joined(separator: " · ")

        return ImageOperationResult(
            operation: "transform",
            outputData: data,
            outputFormat: targetFmt,
            originalBytes: loaded.info.byteCount,
            outputBytes: data.count,
            originalWidth: origW,
            originalHeight: origH,
            outputWidth: w,
            outputHeight: h,
            summary: summary,
            elapsedSeconds: elapsed
        )
    }

    // MARK: - Internal Helpers

    private struct ResizePlan {
        let scaleWidth: Int?
        let scaleHeight: Int?
        let centerCrop: PixelCropRect?
    }

    private func computeResizePlan(
        srcWidth: Int,
        srcHeight: Int,
        mode: ResizeMode,
        preventUpscaling: Bool
    ) throws -> ResizePlan {
        let sw = Double(srcWidth)
        let sh = Double(srcHeight)

        switch mode {
        case .percentage(let factor):
            guard factor >= 0.01 && factor <= 16.0 else {
                throw ImageOperationError.invalidDimensions(L("缩放比例必须在 1% ~ 1600% 之间。"))
            }
            let effective = preventUpscaling ? min(1.0, factor) : factor
            let w = max(1, Int((sw * effective).rounded()))
            let h = max(1, Int((sh * effective).rounded()))
            return ResizePlan(scaleWidth: w, scaleHeight: h, centerCrop: nil)

        case .maxLongEdge(let maxEdge):
            guard maxEdge <= Int(Int32.max) else { throw ImageOperationError.invalidDimensions(L("尺寸超出范围。")) }
            guard maxEdge >= 16 else {
                throw ImageOperationError.invalidDimensions(L("最长边像素必须 >= 16。"))
            }
            let currentLong = max(srcWidth, srcHeight)
            if preventUpscaling && currentLong <= maxEdge {
                return ResizePlan(scaleWidth: nil, scaleHeight: nil, centerCrop: nil)
            }
            let ratio = Double(maxEdge) / Double(currentLong)
            let w = max(1, Int((sw * ratio).rounded()))
            let h = max(1, Int((sh * ratio).rounded()))
            return ResizePlan(scaleWidth: w, scaleHeight: h, centerCrop: nil)

        case .dimensions(let reqW, let reqH, let fit):
            guard reqW != nil || reqH != nil else {
                throw ImageOperationError.invalidDimensions(L("请至少指定宽度或高度之一。"))
            }
            if let rw = reqW, rw < 1 { throw ImageOperationError.invalidDimensions(L("宽度必须 >= 1。")) }
            if let rh = reqH, rh < 1 { throw ImageOperationError.invalidDimensions(L("高度必须 >= 1。")) }

            guard max(reqW ?? 0, reqH ?? 0) <= Int(Int32.max) else { throw ImageOperationError.invalidDimensions(L("尺寸超出范围。")) }
            switch (reqW, reqH) {
            case (.some(let tw), .none):
                let ratio = Double(tw) / sw
                let effective = preventUpscaling ? min(1.0, ratio) : ratio
                return ResizePlan(
                    scaleWidth: max(1, Int((sw * effective).rounded())),
                    scaleHeight: max(1, Int((sh * effective).rounded())),
                    centerCrop: nil
                )

            case (.none, .some(let th)):
                let ratio = Double(th) / sh
                let effective = preventUpscaling ? min(1.0, ratio) : ratio
                return ResizePlan(
                    scaleWidth: max(1, Int((sw * effective).rounded())),
                    scaleHeight: max(1, Int((sh * effective).rounded())),
                    centerCrop: nil
                )

            case (.some(let tw), .some(let th)):
                switch fit {
                case .stretch:
                    let fw = preventUpscaling ? min(srcWidth, tw) : tw
                    let fh = preventUpscaling ? min(srcHeight, th) : th
                    return ResizePlan(scaleWidth: fw, scaleHeight: fh, centerCrop: nil)

                case .fit:
                    let ratio = min(Double(tw) / sw, Double(th) / sh)
                    let effective = preventUpscaling ? min(1.0, ratio) : ratio
                    return ResizePlan(
                        scaleWidth: max(1, Int((sw * effective).rounded())),
                        scaleHeight: max(1, Int((sh * effective).rounded())),
                        centerCrop: nil
                    )

                case .fill:
                    let ratio = max(Double(tw) / sw, Double(th) / sh)
                    let effective = preventUpscaling ? min(1.0, ratio) : ratio
                    let scaledW = max(1, Int((sw * effective).rounded()))
                    let scaledH = max(1, Int((sh * effective).rounded()))
                    let finalW = min(scaledW, tw)
                    let finalH = min(scaledH, th)
                    let cropX = max(0, (scaledW - finalW) / 2)
                    let cropY = max(0, (scaledH - finalH) / 2)
                    return ResizePlan(
                        scaleWidth: scaledW,
                        scaleHeight: scaledH,
                        centerCrop: PixelCropRect(x: cropX, y: cropY, width: finalW, height: finalH)
                    )
                }

            case (.none, .none):
                return ResizePlan(scaleWidth: nil, scaleHeight: nil, centerCrop: nil)
            }
        }
    }

    /// Exact pixel-copying clockwise rotation + horizontal/vertical flipping in straight RGBA8.
    private func applyRotateAndFlip(
        rgbaPixels: [UInt8],
        width: Int,
        height: Int,
        rotation: RotationAngle,
        flipHorizontal: Bool,
        flipVertical: Bool
    ) -> (pixels: [UInt8], width: Int, height: Int) {
        if rotation == .deg0 && !flipHorizontal && !flipVertical {
            return (rgbaPixels, width, height)
        }

        // Step 1: Exact clockwise rotation
        var curPixels = rgbaPixels
        var curW = width
        var curH = height

        if rotation != .deg0 {
            let (outW, outH) = Self.postRotateDimensions(width: curW, height: curH, rotation: rotation)
            var rotated = [UInt8](repeating: 0, count: outW * outH * 4)

            curPixels.withUnsafeBufferPointer { src in
                rotated.withUnsafeMutableBufferPointer { dst in
                    for y in 0..<curH {
                        for x in 0..<curW {
                            let dx: Int
                            let dy: Int
                            switch rotation {
                            case .deg90:
                                dx = curH - 1 - y
                                dy = x
                            case .deg180:
                                dx = curW - 1 - x
                                dy = curH - 1 - y
                            case .deg270:
                                dx = y
                                dy = curW - 1 - x
                            case .deg0:
                                dx = x
                                dy = y
                            }
                            let sIdx = (y * curW + x) * 4
                            let dIdx = (dy * outW + dx) * 4
                            dst[dIdx]     = src[sIdx]
                            dst[dIdx + 1] = src[sIdx + 1]
                            dst[dIdx + 2] = src[sIdx + 2]
                            dst[dIdx + 3] = src[sIdx + 3]
                        }
                    }
                }
            }
            curPixels = rotated
            curW = outW
            curH = outH
        }

        // Step 2: Horizontal & Vertical flip
        if flipHorizontal || flipVertical {
            var flipped = [UInt8](repeating: 0, count: curW * curH * 4)
            curPixels.withUnsafeBufferPointer { src in
                flipped.withUnsafeMutableBufferPointer { dst in
                    for y in 0..<curH {
                        let dy = flipVertical ? (curH - 1 - y) : y
                        for x in 0..<curW {
                            let dx = flipHorizontal ? (curW - 1 - x) : x
                            let sIdx = (y * curW + x) * 4
                            let dIdx = (dy * curW + dx) * 4
                            dst[dIdx]     = src[sIdx]
                            dst[dIdx + 1] = src[sIdx + 1]
                            dst[dIdx + 2] = src[sIdx + 2]
                            dst[dIdx + 3] = src[sIdx + 3]
                        }
                    }
                }
            }
            curPixels = flipped
        }

        return (curPixels, curW, curH)
    }

    private func cropStraightRGBA(_ rgba: [UInt8], width: Int, height: Int, rect: PixelCropRect) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: rect.width * rect.height * 4)
        let rowBytes = rect.width * 4
        rgba.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for row in 0..<rect.height {
                    let srcOffset = ((rect.y + row) * width + rect.x) * 4
                    let dstOffset = row * rowBytes
                    _ = memcpy(dst.baseAddress!.advanced(by: dstOffset), src.baseAddress!.advanced(by: srcOffset), rowBytes)
                }
            }
        }
        return out
    }

    private func resolveOutputFormat(requested: ImageFormat?, source: ImageFormat, hasAlpha: Bool) -> ImageFormat {
        if let requested, requested.canEncodeNatively {
            return requested
        }
        if source.canEncodeNatively {
            return source
        }
        return hasAlpha ? .png : .jpeg
    }

    private func encodeSurface(
        cgImage: CGImage,
        rgbaPixels: [UInt8],
        width: Int,
        height: Int,
        loaded: LoadedImage,
        format: ImageFormat,
        quality: Double,
        backgroundColor: RGB8Color,
        stripMetadata: Bool,
        metadataPolicy: MetadataPolicy? = nil
    ) throws -> Data {
        let policy = metadataPolicy ?? MetadataPolicy.fromLegacyStripFlag(stripMetadata)
        if format == .png {
            let isSRGB = (loaded.colorSpace.name as String?) == (CGColorSpace.sRGB as String)
            let analysis = quickChannelCheck(rgbaPixels)
            let keptChunks = MetadataProcessor.filterPNGTextChunks(loaded.pngTextChunks, policy: policy)
            if let png = PNGEncoder.encodeLossless(
                rgbaPixels: rgbaPixels,
                width: width,
                height: height,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                isGrayscale: analysis.isGrayscale,
                exactPalette: analysis.exactPalette,
                iccProfileData: loaded.iccProfileData,
                isSRGB: isSRGB,
                preservedTextChunks: keptChunks
            ) {
                return png
            }
        }

        guard let encoded = ImageIOEncoder.encode(
            cgImage: cgImage,
            format: format,
            quality: quality,
            hasEffectiveAlpha: loaded.info.hasEffectiveAlpha,
            backgroundColor: backgroundColor,
            preservedProperties: loaded.originalProperties,
            metadataPolicy: policy
        ) else {
            throw ImageOperationError.processingFailed(L("编码 {0} 失败。", format.displayName))
        }
        return encoded
    }

    private func quickChannelCheck(_ rgba: [UInt8]) -> (hasEffectiveAlpha: Bool, isGrayscale: Bool, exactPalette: [RGBA8]?) {
        var hasAlpha = false
        var isGray = true
        var unique = Set<UInt32>()
        unique.reserveCapacity(260)
        var overflow = false

        let count = rgba.count
        rgba.withUnsafeBufferPointer { ptr in
            var i = 0
            while i + 3 < count {
                let r = ptr[i], g = ptr[i + 1], b = ptr[i + 2], a = ptr[i + 3]
                if a < 255 { hasAlpha = true }
                if isGray && (r != g || g != b) { isGray = false }
                if !overflow {
                    let packed: UInt32 = (a == 0) ? 0 : ((UInt32(r) << 24) | (UInt32(g) << 16) | (UInt32(b) << 8) | UInt32(a))
                    unique.insert(packed)
                    if unique.count > 256 {
                        overflow = true
                        unique.removeAll(keepingCapacity: false)
                    }
                }
                i += 4
            }
        }

        let palette: [RGBA8]? = (!overflow && !unique.isEmpty)
            ? unique.map(RGBA8.init(packed:)).sorted { $0.a != $1.a ? $0.a < $1.a : $0.packed < $1.packed }
            : nil
        return (hasAlpha, isGray, palette)
    }
}
