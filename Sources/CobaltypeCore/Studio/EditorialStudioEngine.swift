import CoreGraphics
import CoreText
import Foundation

/// Curated editorial studio backdrop presets grounded in Cobaltype's Editorial Blue & White aesthetic.
public enum StudioBackdropPreset: String, CaseIterable, Sendable, Codable, Identifiable {
    case editorialBlueWhite = "editorial_blue_white"
    case pureWhite = "pure_white"
    case porcelainGray = "porcelain_gray"
    case midnightDark = "midnight_dark"
    case editorialGrid = "editorial_grid"
    case cobaltGradient = "cobalt_gradient"
    case customSolid = "custom_solid"
    case customGradient = "custom_gradient"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .editorialBlueWhite: return L("蓝白杂志风")
        case .pureWhite: return L("纯白画廊")
        case .porcelainGray: return L("瓷灰建筑")
        case .midnightDark: return L("深蓝夜幕")
        case .editorialGrid: return L("编辑网格")
        case .cobaltGradient: return L("钴蓝渐变")
        case .customSolid: return L("自定义纯色")
        case .customGradient: return L("自定义渐变")
        }
    }

    public var isDarkBackground: Bool {
        self == .midnightDark || self == .cobaltGradient
    }

    public static func parse(_ raw: String) -> StudioBackdropPreset? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "editorial_blue_white", "editorial", "blue_white", "magazine": return .editorialBlueWhite
        case "pure_white", "white": return .pureWhite
        case "porcelain_gray", "porcelain", "gray": return .porcelainGray
        case "midnight_dark", "dark", "midnight": return .midnightDark
        case "editorial_grid", "grid": return .editorialGrid
        case "cobalt_gradient", "gradient", "cobalt": return .cobaltGradient
        case "custom_solid", "solid": return .customSolid
        case "custom_gradient": return .customGradient
        default: return nil
        }
    }
}

/// Frame chrome around the featured screenshot or product image.
public enum StudioChromeStyle: String, CaseIterable, Sendable, Codable, Identifiable {
    case borderless = "borderless"
    case macOSWindow = "macos_window"
    case productShowcase = "product_showcase"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .borderless: return L("简洁无边框")
        case .macOSWindow: return L("macOS 窗口")
        case .productShowcase: return L("产品展示框")
        }
    }

    public static func parse(_ raw: String) -> StudioChromeStyle? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "none", "borderless", "clean": return .borderless
        case "macos", "macos_window", "window": return .macOSWindow
        case "showcase", "product", "product_showcase": return .productShowcase
        default: return nil
        }
    }
}

/// Vertical/horizontal content alignment inside the framed stage.
public enum StudioContentAlignment: String, CaseIterable, Sendable, Codable, Identifiable {
    case center = "center"
    case top = "top"
    case bottom = "bottom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .center: return L("居中")
        case .top: return L("靠上")
        case .bottom: return L("靠下")
        }
    }
}

/// Serializable Editorial Studio design template (importable/exportable as JSON).
public struct StudioTemplate: Equatable, Hashable, Sendable, Codable, Identifiable {
    public var id: String
    public var name: String
    public var backdrop: StudioBackdropPreset
    public var customBackgroundColor: RGB8Color?
    public var customGradientEndColor: RGB8Color?
    public var chromeStyle: StudioChromeStyle
    public var windowTitle: String?

    /// Explicit canvas width/height (`nil` = adaptive to source image + padding + header/footer).
    public var canvasWidth: Int?
    public var canvasHeight: Int?
    /// Optional target aspect ratio (`width / height`, e.g. `16/9`, `4/3`, `1/1`).
    public var aspectRatio: Double?
    public var alignment: StudioContentAlignment

    /// Padding around the artwork in pixels (scaled proportionally for huge images when adaptive).
    public var padding: Int
    public var cornerRadius: Double
    /// Restrained ambient shadow intensity in `[0, 1]`.
    public var shadowIntensity: Double
    public var borderWidth: Double
    public var borderColor: RGB8Color?

    // Optional editorial typography metadata
    public var issueBadge: String?
    public var title: String?
    public var subtitle: String?
    public var brandName: String?
    public var caption: String?
    public var logoImagePath: String?
    public var fontFamily: String

    // Output encoding preferences
    public var outputFormat: ImageFormat?
    public var quality: Double
    public var metadataPolicy: MetadataPolicy

    public init(
        id: String = UUID().uuidString,
        name: String = L("蓝白杂志精装"),
        backdrop: StudioBackdropPreset = .editorialBlueWhite,
        customBackgroundColor: RGB8Color? = nil,
        customGradientEndColor: RGB8Color? = nil,
        chromeStyle: StudioChromeStyle = .macOSWindow,
        windowTitle: String? = nil,
        canvasWidth: Int? = nil,
        canvasHeight: Int? = nil,
        aspectRatio: Double? = nil,
        alignment: StudioContentAlignment = .center,
        padding: Int = 72,
        cornerRadius: Double = 14.0,
        shadowIntensity: Double = 0.22,
        borderWidth: Double = 1.0,
        borderColor: RGB8Color? = nil,
        issueBadge: String? = nil,
        title: String? = nil,
        subtitle: String? = nil,
        brandName: String? = nil,
        caption: String? = nil,
        logoImagePath: String? = nil,
        fontFamily: String = "Helvetica Neue",
        outputFormat: ImageFormat? = .png,
        quality: Double = 0.94,
        metadataPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance
    ) {
        self.id = id
        self.name = name
        self.backdrop = backdrop
        self.customBackgroundColor = customBackgroundColor
        self.customGradientEndColor = customGradientEndColor
        self.chromeStyle = chromeStyle
        self.windowTitle = windowTitle
        self.canvasWidth = canvasWidth
        self.canvasHeight = canvasHeight
        self.aspectRatio = aspectRatio
        self.alignment = alignment
        self.padding = max(0, min(400, padding))
        self.cornerRadius = max(0, min(64, cornerRadius))
        self.shadowIntensity = max(0.0, min(1.0, shadowIntensity))
        self.borderWidth = max(0.0, min(8.0, borderWidth))
        self.borderColor = borderColor
        self.issueBadge = issueBadge
        self.title = title
        self.subtitle = subtitle
        self.brandName = brandName
        self.caption = caption
        self.logoImagePath = logoImagePath
        self.fontFamily = fontFamily
        self.outputFormat = outputFormat
        self.quality = max(0.1, min(1.0, quality))
        self.metadataPolicy = metadataPolicy
    }

    public func toJSONString() throws -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return String(decoding: try enc.encode(self), as: UTF8.self)
    }

    public static func fromJSON(_ data: Data) throws -> StudioTemplate {
        try JSONDecoder().decode(StudioTemplate.self, from: data)
    }

    /// Curated built-in Editorial Studio templates for docs, README, X posts, and product showcases.
    public static var builtInPresets: [StudioTemplate] { [
        StudioTemplate(
            id: "editorial_release",
            name: L("蓝白杂志 · 窗口精装"),
            backdrop: .editorialBlueWhite,
            chromeStyle: .macOSWindow,
            padding: 80,
            cornerRadius: 14,
            shadowIntensity: 0.20,
            borderWidth: 1.0,
            issueBadge: "COBALTYPE · STUDIO",
            brandName: "Cobaltype"
        ),
        StudioTemplate(
            id: "readme_clean",
            name: L("README · 极简纯白"),
            backdrop: .pureWhite,
            chromeStyle: .borderless,
            padding: 56,
            cornerRadius: 12,
            shadowIntensity: 0.14,
            borderWidth: 1.0
        ),
        StudioTemplate(
            id: "x_post_16x9",
            name: L("X / 社交卡片 (16:9)"),
            backdrop: .editorialGrid,
            chromeStyle: .macOSWindow,
            aspectRatio: 16.0 / 9.0,
            padding: 72,
            cornerRadius: 14,
            shadowIntensity: 0.22,
            borderWidth: 1.0
        ),
        StudioTemplate(
            id: "product_showcase",
            name: L("产品精装 · 瓷灰画册"),
            backdrop: .porcelainGray,
            chromeStyle: .productShowcase,
            padding: 84,
            cornerRadius: 16,
            shadowIntensity: 0.24,
            borderWidth: 1.2
        ),
        StudioTemplate(
            id: "midnight_code",
            name: L("深蓝夜幕 · 代码/暗色 UI"),
            backdrop: .midnightDark,
            chromeStyle: .macOSWindow,
            padding: 76,
            cornerRadius: 14,
            shadowIntensity: 0.38,
            borderWidth: 1.0
        ),
        StudioTemplate(
            id: "cobalt_hero",
            name: L("钴蓝渐变 · 封面主图"),
            backdrop: .cobaltGradient,
            chromeStyle: .productShowcase,
            aspectRatio: 16.0 / 9.0,
            padding: 84,
            cornerRadius: 16,
            shadowIntensity: 0.30,
            borderWidth: 1.0
        )
    ] }
}

/// Output produced by `EditorialStudioEngine`.
public struct EditorialStudioResult: Sendable {
    public let outputData: Data
    public let outputFormat: ImageFormat
    public let rgbaPixels: [UInt8]
    public let width: Int
    public let height: Int
    public let templateName: String
    public let provenanceAdvisory: ProvenanceImpactAdvisory
    public let elapsedSeconds: Double
}

/// CoreGraphics + CoreText high-resolution Editorial Studio renderer turning raw screenshots & product shots
/// into publication-grade visual assets matching Cobaltype's Editorial Blue & White design system.
public struct EditorialStudioEngine: Sendable {
    public init() {}

    public func render(
        loaded: LoadedImage,
        template: StudioTemplate,
        logoData: Data? = nil
    ) throws -> EditorialStudioResult {
        let start = CFAbsoluteTimeGetCurrent()
        let srcW = Double(loaded.info.width)
        let srcH = Double(loaded.info.height)
        let scaleRef = max(0.75, min(2.4, max(srcW, srcH) / 1200.0))

        let pad = Double(template.padding)
        let titleBarH: Double = (template.chromeStyle == .macOSWindow) ? (36.0 * scaleRef) : 0.0
        let hasHeader = !(template.issueBadge ?? "").isEmpty || !(template.title ?? "").isEmpty || !(template.subtitle ?? "").isEmpty
        let hasFooter = !(template.brandName ?? "").isEmpty || !(template.caption ?? "").isEmpty || logoData != nil || template.logoImagePath != nil

        let headerH: Double = hasHeader ? (computeHeaderHeight(template: template, scale: scaleRef)) : 0.0
        let footerH: Double = hasFooter ? (48.0 * scaleRef) : 0.0

        // Frame natural dimensions around source artwork
        let frameNaturalW = srcW
        let frameNaturalH = srcH + titleBarH

        // Compute final canvas size (explicit > aspectRatio > adaptive)
        let canvasW: Int
        let canvasH: Int

        if let cw = template.canvasWidth, let ch = template.canvasHeight, cw >= 64, ch >= 64 {
            canvasW = cw
            canvasH = ch
        } else if let cw = template.canvasWidth, cw >= 64 {
            let ratio = template.aspectRatio ?? ((frameNaturalW + pad * 2) / max(1, frameNaturalH + pad * 2 + headerH + footerH))
            canvasW = cw
            canvasH = max(64, Int((Double(cw) / ratio).rounded()))
        } else if let ch = template.canvasHeight, ch >= 64 {
            let ratio = template.aspectRatio ?? ((frameNaturalW + pad * 2) / max(1, frameNaturalH + pad * 2 + headerH + footerH))
            canvasH = ch
            canvasW = max(64, Int((Double(ch) * ratio).rounded()))
        } else {
            var natW = frameNaturalW + pad * 2.0
            var natH = frameNaturalH + pad * 2.0 + headerH + footerH
            if let aspect = template.aspectRatio, aspect > 0.1 {
                let current = natW / max(1, natH)
                if current < aspect {
                    natW = natH * aspect
                } else {
                    natH = natW / aspect
                }
            }
            canvasW = max(64, Int(natW.rounded()))
            canvasH = max(64, Int(natH.rounded()))
        }

        let cs = loaded.colorSpace
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        guard let ctx = CGContext(
            data: nil,
            width: canvasW,
            height: canvasH,
            bitsPerComponent: 8,
            bytesPerRow: canvasW * 4,
            space: cs,
            bitmapInfo: bitmapInfo.rawValue
        ) else {
            throw ImageOperationError.processingFailed(L("创建精装画布失败。"))
        }

        ctx.interpolationQuality = .high
        ctx.setShouldAntialias(true)
        ctx.setAllowsAntialiasing(true)

        let W = Double(canvasW)
        let H = Double(canvasH)

        // 1. Draw editorial backdrop
        drawBackdrop(in: ctx, width: W, height: H, template: template, colorSpace: cs, scale: scaleRef)

        // 2. Compute safe artwork stage rect inside canvas (CoreGraphics bottom-left origin!)
        let usableTop = H - pad - headerH
        let usableBottom = pad + footerH
        let usableH = max(32.0, usableTop - usableBottom)
        let usableW = max(32.0, W - pad * 2.0)

        let fitScale = min(usableW / max(1, frameNaturalW), usableH / max(1, frameNaturalH), 1.0)
        let drawFrameW = frameNaturalW * fitScale
        let drawFrameH = frameNaturalH * fitScale
        let drawTitleBarH = titleBarH * fitScale
        let drawArtH = drawFrameH - drawTitleBarH
        let drawX = (W - drawFrameW) * 0.5
        let drawY: Double
        switch template.alignment {
        case .center:
            drawY = usableBottom + (usableH - drawFrameH) * 0.5
        case .top:
            drawY = usableTop - drawFrameH
        case .bottom:
            drawY = usableBottom
        }

        let frameRect = CGRect(x: drawX, y: drawY, width: drawFrameW, height: drawFrameH)
        let cornerR = min(template.cornerRadius * scaleRef * fitScale, min(drawFrameW, drawFrameH) * 0.25)

        // 3. Draw restrained ambient editorial shadow behind the frame
        if template.shadowIntensity > 0.005 {
            ctx.saveGState()
            let shadowPath = CGPath(roundedRect: frameRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
            let alpha = CGFloat(template.shadowIntensity * (template.backdrop.isDarkBackground ? 0.55 : 0.24))
            let shadowColor = CGColor(colorSpace: cs, components: [0.067, 0.133, 0.243, alpha])!
            ctx.setShadow(offset: CGSize(width: 0, height: -14.0 * scaleRef), blur: 32.0 * scaleRef, color: shadowColor)
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            ctx.addPath(shadowPath)
            ctx.fillPath()
            ctx.restoreGState()
        }

        // Optional Product Showcase outer plinth accent
        if template.chromeStyle == .productShowcase {
            let plinthPad = 8.0 * scaleRef
            let plinthRect = frameRect.insetBy(dx: -plinthPad, dy: -plinthPad)
            let plinthPath = CGPath(roundedRect: plinthRect, cornerWidth: cornerR + 4, cornerHeight: cornerR + 4, transform: nil)
            ctx.saveGState()
            if template.backdrop.isDarkBackground {
                ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.06)
                ctx.setStrokeColor(red: 0.58, green: 0.77, blue: 0.99, alpha: 0.22)
            } else {
                ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.78)
                ctx.setStrokeColor(red: 0.118, green: 0.337, blue: 0.773, alpha: 0.16)
            }
            ctx.setLineWidth(1.0 * scaleRef)
            ctx.addPath(plinthPath)
            ctx.drawPath(using: .fillStroke)
            ctx.restoreGState()
        }

        // 4. Clip rounded frame & draw chrome + artwork
        let framePath = CGPath(roundedRect: frameRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
        ctx.saveGState()
        ctx.addPath(framePath)
        ctx.clip()

        // Fill clean white/dark frame background behind transparent screenshots
        if template.backdrop.isDarkBackground {
            ctx.setFillColor(red: 0.08, green: 0.11, blue: 0.18, alpha: 1)
        } else {
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        }
        ctx.fill(frameRect)

        // Draw artwork in bottom portion of frameRect
        let artRect = CGRect(x: drawX, y: drawY, width: drawFrameW, height: drawArtH)
        ctx.draw(loaded.cgImage, in: artRect)

        // Draw macOS window title bar if selected
        if template.chromeStyle == .macOSWindow && drawTitleBarH > 4 {
            let barRect = CGRect(x: drawX, y: drawY + drawArtH, width: drawFrameW, height: drawTitleBarH)
            drawMacOSWindowBar(in: ctx, rect: barRect, title: template.windowTitle, dark: template.backdrop.isDarkBackground, fontFamily: template.fontFamily)
        }
        ctx.restoreGState()

        // 5. Draw crisp architectural hairline border around frame
        if template.borderWidth > 0 {
            ctx.saveGState()
            if let customBorder = template.borderColor {
                ctx.setStrokeColor(red: CGFloat(customBorder.r) / 255, green: CGFloat(customBorder.g) / 255, blue: CGFloat(customBorder.b) / 255, alpha: 1)
            } else if template.backdrop.isDarkBackground {
                ctx.setStrokeColor(red: 0.86, green: 0.92, blue: 1.0, alpha: 0.16)
            } else {
                ctx.setStrokeColor(red: 0.067, green: 0.133, blue: 0.243, alpha: 0.11)
            }
            ctx.setLineWidth(CGFloat(template.borderWidth * scaleRef))
            ctx.addPath(framePath)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 6. Draw Editorial Typography Header (Issue badge + Title + Subtitle)
        if hasHeader {
            drawEditorialHeader(
                in: ctx,
                template: template,
                leftX: pad,
                rightX: W - pad,
                topY: H - pad * 0.72,
                scale: scaleRef
            )
        }

        // 7. Draw Editorial Footer (Optional Logo + Brand Name + Caption)
        if hasFooter {
            drawEditorialFooter(
                in: ctx,
                template: template,
                logoData: logoData,
                leftX: pad,
                rightX: W - pad,
                bottomY: pad * 0.48,
                scale: scaleRef
            )
        }

        guard let renderedCG = ctx.makeImage() else {
            throw ImageOperationError.processingFailed(L("生成精装图像失败。"))
        }

        let rgba = try ImageLoader.extractStraightRGBA8(from: renderedCG, colorSpace: cs)
        let analysis = ImageLoader.analyzeRGBA(rgba)
        let targetFmt = template.outputFormat ?? .png

        let outputData: Data
        if targetFmt == .png {
            let isSRGB = (cs.name as String?) == (CGColorSpace.sRGB as String)
            let chunks = MetadataProcessor.filterPNGTextChunks(loaded.pngTextChunks, policy: template.metadataPolicy)
            guard let png = PNGEncoder.encodeLossless(
                rgbaPixels: rgba,
                width: canvasW,
                height: canvasH,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                isGrayscale: analysis.isGrayscale,
                exactPalette: analysis.exactPalette,
                iccProfileData: loaded.iccProfileData,
                isSRGB: isSRGB,
                preservedTextChunks: chunks
            ) else {
                throw CompressionError.encodingFailed
            }
            outputData = png
        } else {
            guard let enc = ImageIOEncoder.encode(
                cgImage: renderedCG,
                format: targetFmt,
                quality: template.quality,
                hasEffectiveAlpha: analysis.hasEffectiveAlpha,
                backgroundColor: .white,
                preservedProperties: loaded.originalProperties,
                metadataPolicy: template.metadataPolicy
            ) else {
                throw CompressionError.encodingFailed
            }
            outputData = enc
        }

        let advisory = MetadataProcessor.buildProvenanceAdvisory(
            sourceHasC2PA: loaded.info.hasC2PA,
            pixelsOrBitstreamChanged: true,
            policy: template.metadataPolicy,
            preservedDeclarations: loaded.metadataAudit.provenanceFields
        )

        return EditorialStudioResult(
            outputData: outputData,
            outputFormat: targetFmt,
            rgbaPixels: rgba,
            width: canvasW,
            height: canvasH,
            templateName: template.name,
            provenanceAdvisory: advisory,
            elapsedSeconds: CFAbsoluteTimeGetCurrent() - start
        )
    }

    // MARK: - Drawing Primitives

    private func drawBackdrop(
        in ctx: CGContext,
        width: Double,
        height: Double,
        template: StudioTemplate,
        colorSpace: CGColorSpace,
        scale: Double
    ) {
        let rect = CGRect(x: 0, y: 0, width: width, height: height)

        switch template.backdrop {
        case .editorialBlueWhite:
            // Soft glacier porcelain gradient (#F7FAFF -> #ECF2FA) with subtle top editorial cobalt accent line
            drawLinearGradient(in: ctx, rect: rect, colorSpace: colorSpace, top: RGB8Color(r: 248, g: 251, b: 255), bottom: RGB8Color(r: 235, g: 242, b: 251))
            ctx.setFillColor(red: 0.118, green: 0.337, blue: 0.773, alpha: 1.0)
            ctx.fill(CGRect(x: 0, y: height - 3.5 * scale, width: width, height: 3.5 * scale))

        case .pureWhite:
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            ctx.fill(rect)

        case .porcelainGray:
            ctx.setFillColor(red: 0.929, green: 0.949, blue: 0.973, alpha: 1) // #EDF2F8
            ctx.fill(rect)

        case .midnightDark:
            drawLinearGradient(in: ctx, rect: rect, colorSpace: colorSpace, top: RGB8Color(r: 17, g: 27, b: 48), bottom: RGB8Color(r: 10, g: 16, b: 30))

        case .editorialGrid:
            ctx.setFillColor(red: 0.969, green: 0.980, blue: 0.996, alpha: 1)
            ctx.fill(rect)
            let step = max(24.0, (36.0 * scale).rounded())
            ctx.saveGState()
            ctx.setStrokeColor(red: 0.118, green: 0.337, blue: 0.773, alpha: 0.07)
            ctx.setLineWidth(1.0)
            var x = step
            while x < width {
                ctx.move(to: CGPoint(x: x, y: 0))
                ctx.addLine(to: CGPoint(x: x, y: height))
                x += step
            }
            var y = step
            while y < height {
                ctx.move(to: CGPoint(x: 0, y: y))
                ctx.addLine(to: CGPoint(x: width, y: y))
                y += step
            }
            ctx.strokePath()
            ctx.restoreGState()

        case .cobaltGradient:
            drawLinearGradient(in: ctx, rect: rect, colorSpace: colorSpace, top: RGB8Color(r: 23, g: 72, b: 173), bottom: RGB8Color(r: 15, g: 37, b: 84))

        case .customSolid:
            let c = template.customBackgroundColor ?? RGB8Color(r: 244, g: 247, b: 251)
            ctx.setFillColor(red: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: 1)
            ctx.fill(rect)

        case .customGradient:
            let c1 = template.customBackgroundColor ?? RGB8Color(r: 235, g: 242, b: 254)
            let c2 = template.customGradientEndColor ?? RGB8Color(r: 30, g: 86, b: 197)
            drawLinearGradient(in: ctx, rect: rect, colorSpace: colorSpace, top: c1, bottom: c2)
        }
    }

    private func drawLinearGradient(in ctx: CGContext, rect: CGRect, colorSpace: CGColorSpace, top: RGB8Color, bottom: RGB8Color) {
        let cTop = CGColor(colorSpace: colorSpace, components: [CGFloat(top.r) / 255, CGFloat(top.g) / 255, CGFloat(top.b) / 255, 1])!
        let cBot = CGColor(colorSpace: colorSpace, components: [CGFloat(bottom.r) / 255, CGFloat(bottom.g) / 255, CGFloat(bottom.b) / 255, 1])!
        if let grad = CGGradient(colorsSpace: colorSpace, colors: [cTop, cBot] as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: rect.maxX, y: 0), options: [])
        }
    }

    private func drawMacOSWindowBar(in ctx: CGContext, rect: CGRect, title: String?, dark: Bool, fontFamily: String) {
        if dark {
            ctx.setFillColor(red: 0.11, green: 0.15, blue: 0.23, alpha: 1)
        } else {
            ctx.setFillColor(red: 0.969, green: 0.976, blue: 0.988, alpha: 1)
        }
        ctx.fill(rect)

        // Bottom hairline
        ctx.setFillColor(red: dark ? 1 : 0.067, green: dark ? 1 : 0.133, blue: dark ? 1 : 0.243, alpha: dark ? 0.10 : 0.08)
        ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(1, rect.height * 0.03)))

        // Traffic lights
        let dotR = rect.height * 0.17
        let centerY = rect.midY
        let startX = rect.minX + rect.height * 0.55
        let spacing = dotR * 3.1
        let colors: [(CGFloat, CGFloat, CGFloat)] = [
            (0.996, 0.373, 0.337),
            (0.996, 0.737, 0.180),
            (0.157, 0.784, 0.251)
        ]
        for (i, rgb) in colors.enumerated() {
            let cx = startX + Double(i) * spacing
            ctx.setFillColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
            ctx.fillEllipse(in: CGRect(x: cx - dotR, y: centerY - dotR, width: dotR * 2, height: dotR * 2))
        }

        if let title, !title.isEmpty {
            let fontSize = max(10, rect.height * 0.36)
            let textColor = dark
                ? CGColor(srgbRed: 0.85, green: 0.90, blue: 0.97, alpha: 0.85)
                : CGColor(srgbRed: 0.28, green: 0.35, blue: 0.47, alpha: 0.90)
            drawCenteredText(title, in: ctx, centerX: rect.midX, baselineY: rect.midY - fontSize * 0.35, fontName: fontFamily, size: fontSize, color: textColor)
        }
    }

    private func computeHeaderHeight(template: StudioTemplate, scale: Double) -> Double {
        var h = 16.0 * scale
        if !(template.issueBadge ?? "").isEmpty { h += 28.0 * scale }
        if !(template.title ?? "").isEmpty { h += 42.0 * scale }
        if !(template.subtitle ?? "").isEmpty { h += 26.0 * scale }
        return h
    }

    private func drawEditorialHeader(
        in ctx: CGContext,
        template: StudioTemplate,
        leftX: Double,
        rightX: Double,
        topY: Double,
        scale: Double
    ) {
        let dark = template.backdrop.isDarkBackground
        var cursorY = topY

        if let badge = template.issueBadge, !badge.isEmpty {
            let size = 12.0 * scale
            cursorY -= size * 1.4
            let badgeColor = dark
                ? CGColor(srgbRed: 0.58, green: 0.77, blue: 0.99, alpha: 1)
                : CGColor(srgbRed: 0.118, green: 0.337, blue: 0.773, alpha: 1)
            drawText(badge.uppercased(), in: ctx, x: leftX, baselineY: cursorY, fontName: "Menlo-Bold", size: size, color: badgeColor)
            cursorY -= 8.0 * scale
        }

        if let title = template.title, !title.isEmpty {
            let size = 30.0 * scale
            cursorY -= size * 1.08
            let color = dark
                ? CGColor(srgbRed: 0.96, green: 0.98, blue: 1.0, alpha: 1)
                : CGColor(srgbRed: 0.067, green: 0.133, blue: 0.243, alpha: 1)
            drawText(title, in: ctx, x: leftX, baselineY: cursorY, fontName: "\(template.fontFamily)-Bold", size: size, color: color)
            cursorY -= 6.0 * scale
        }

        if let subtitle = template.subtitle, !subtitle.isEmpty {
            let size = 16.0 * scale
            cursorY -= size * 1.1
            let color = dark
                ? CGColor(srgbRed: 0.75, green: 0.82, blue: 0.92, alpha: 0.88)
                : CGColor(srgbRed: 0.278, green: 0.353, blue: 0.471, alpha: 1)
            drawText(subtitle, in: ctx, x: leftX, baselineY: cursorY, fontName: template.fontFamily, size: size, color: color)
        }
        _ = rightX
    }

    private func drawEditorialFooter(
        in ctx: CGContext,
        template: StudioTemplate,
        logoData: Data?,
        leftX: Double,
        rightX: Double,
        bottomY: Double,
        scale: Double
    ) {
        let dark = template.backdrop.isDarkBackground
        var brandX = leftX

        let resolvedLogoData: Data? = logoData ?? template.logoImagePath.flatMap { path in
            try? Data(contentsOf: URL(fileURLWithPath: (path as NSString).expandingTildeInPath))
        }
        if let lData = resolvedLogoData, let lLoaded = try? ImageLoader.load(data: lData) {
            let logoH = 22.0 * scale
            let logoW = logoH * (Double(lLoaded.info.width) / Double(max(1, lLoaded.info.height)))
            ctx.draw(lLoaded.cgImage, in: CGRect(x: brandX, y: bottomY - 3 * scale, width: logoW, height: logoH))
            brandX += logoW + 10.0 * scale
        }

        if let brand = template.brandName, !brand.isEmpty {
            let color = dark
                ? CGColor(srgbRed: 0.94, green: 0.96, blue: 1.0, alpha: 0.92)
                : CGColor(srgbRed: 0.067, green: 0.133, blue: 0.243, alpha: 0.92)
            drawText(brand, in: ctx, x: brandX, baselineY: bottomY + 3 * scale, fontName: "\(template.fontFamily)-Bold", size: 13.5 * scale, color: color)
        }

        if let caption = template.caption, !caption.isEmpty {
            let color = dark
                ? CGColor(srgbRed: 0.70, green: 0.78, blue: 0.89, alpha: 0.82)
                : CGColor(srgbRed: 0.486, green: 0.553, blue: 0.659, alpha: 1)
            drawRightAlignedText(caption, in: ctx, rightX: rightX, baselineY: bottomY + 3 * scale, fontName: "Menlo-Regular", size: 11.5 * scale, color: color)
        }
    }

    private func makeCTLine(_ text: String, fontName: String, size: Double, color: CGColor) -> CTLine {
        let font = CTFontCreateWithName(fontName as CFString, CGFloat(size), nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    }

    private func drawText(_ text: String, in ctx: CGContext, x: Double, baselineY: Double, fontName: String, size: Double, color: CGColor) {
        let line = makeCTLine(text, fontName: fontName, size: size, color: color)
        ctx.textPosition = CGPoint(x: x, y: baselineY)
        CTLineDraw(line, ctx)
    }

    private func drawCenteredText(_ text: String, in ctx: CGContext, centerX: Double, baselineY: Double, fontName: String, size: Double, color: CGColor) {
        let line = makeCTLine(text, fontName: fontName, size: size, color: color)
        let bounds = CTLineGetBoundsWithOptions(line, [])
        ctx.textPosition = CGPoint(x: centerX - bounds.width * 0.5, y: baselineY)
        CTLineDraw(line, ctx)
    }

    private func drawRightAlignedText(_ text: String, in ctx: CGContext, rightX: Double, baselineY: Double, fontName: String, size: Double, color: CGColor) {
        let line = makeCTLine(text, fontName: fontName, size: size, color: color)
        let bounds = CTLineGetBoundsWithOptions(line, [])
        ctx.textPosition = CGPoint(x: rightX - bounds.width, y: baselineY)
        CTLineDraw(line, ctx)
    }
}
