import Foundation
import CobaltypeCore

/// Cobaltype v2.1.0 CLI subcommands wired directly to `WorkstationService`.
/// Exit codes: 0 = success, 1 = runtime/IO error, 2 = invalid arguments, 3 = infeasible constraints or failed quality audit.
extension CobaltypeCLI {

    // MARK: - 1. redact

    static func runRedact(_ args: [String]) -> Int32 {
        var input: String?
        var output: String?
        var outputDir: String?
        var scanOnly = false
        var autoDetect = true
        var style: RedactionStyle = .solidColor
        var fillColor = RGB8Color(r: 17, g: 34, b: 62)
        var forceSolid = true
        var keywords: [String] = []
        var manualRegions: [PixelCropRect] = []
        var detectFaces = true
        var detectBarcodes = true
        var verify = true
        var inPlace = false
        var metaPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance
        var jsonOutput = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                print("""
                \(L("用法")) cobaltype redact <input> [options]
                  --scan, --scan-only     \(L("仅扫描敏感区域与隐私元数据（不输出修改图像）"))
                  -o, --output <path>     \(L("输出路径"))
                  -d, --out-dir <dir>     \(L("输出目录"))
                  --in-place              \(L("原地覆盖"))
                  --style <mode>          \(L("solid（默认，密钥强制纯色）| mosaic | blur"))
                  --fill <#RRGGBB>        \(L("纯色遮盖颜色（默认 #11223E）"))
                  --allow-non-solid-creds \(L("允许对凭证使用非纯色（不推荐）"))
                  --keywords <a,b>        \(L("逗号分隔的敏感词"))
                  --keyword <text>        \(L("追加自定义敏感词（可重复传入）"))
                  --region <x,y,w,h>      \(L("追加手动脱敏像素区域（可重复传入）"))
                  --no-auto               \(L("关闭自动检测（仅脱敏 --region）"))
                  --no-faces              \(L("关闭人脸检测"))
                  --no-barcodes           \(L("关闭二维码/条码检测"))
                  --no-verify             \(L("跳过导出后二次 OCR 复核"))
                  --metadata-policy <p>   strip_privacy | preserve_provenance | strip_all
                  --json                  \(L("输出结构化 JSON（绝不暴露原始密钥）"))
                """)
                return 0
            case "--scan", "--scan-only": scanOnly = true
            case "-o", "--output":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                output = v
            case "-d", "--out-dir":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outputDir = v
            case "--in-place": inPlace = true
            case "--style":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let s = RedactionStyle.parse(v) else {
                    writeStderr(L("错误：--style 仅支持 solid | mosaic | blur。\n")); return 2
                }
                style = s
            case "--fill":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let c = RGB8Color.parse(v) else {
                    writeStderr(L("错误：--fill 需要 #RRGGBB 颜色值。\n")); return 2
                }
                fillColor = c
            case "--allow-non-solid-creds": forceSolid = false
            case "--keywords":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                keywords += v.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            case "--keyword", "-k":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                keywords.append(v)
            case "--region":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let r = PixelCropRect.parse(v) else {
                    writeStderr(L("错误：--region 格式应为 x,y,width,height。\n")); return 2
                }
                manualRegions.append(r)
            case "--no-auto": autoDetect = false
            case "--no-faces": detectFaces = false
            case "--no-barcodes": detectBarcodes = false
            case "--no-verify": verify = false
            case "--metadata-policy":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let p = MetadataPolicy.parse(v) else {
                    writeStderr(L("错误：无效的 --metadata-policy。\n")); return 2
                }
                metaPolicy = p
            case "--json": jsonOutput = true
            default:
                if args[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", args[i])); return 2 }
                input = args[i]
            }
            i += 1
        }

        guard let input else { writeStderr(L("错误：请指定输入图片路径。\n")); return 2 }
        do {
            let ws = WorkstationService()
            let rep = try ws.redactFile(
                inputPath: input, outputPath: output, outputDir: outputDir, inPlace: inPlace,
                scanOnly: scanOnly, autoDetect: autoDetect, manualRegions: manualRegions,
                scanOptions: PrivacyScanOptions(detectFaces: detectFaces, detectBarcodes: detectBarcodes, customKeywords: keywords),
                redactOptions: PrivacyRedactOptions(defaultStyle: style, fillColor: fillColor, forceSolidForCredentials: forceSolid, metadataPolicy: metaPolicy, runPostExportVerification: verify)
            )
            if jsonOutput {
                printJSON(rep)
            } else {
                print(L("✔ 隐私{0}完成 · 检出 {1} 处区域（隐私元数据：{2}）", scanOnly ? L("扫描") : L("脱敏"), rep.detectedRegions.count, rep.metadataAudit.privacyFields.joined(separator: ", ")))
                for r in rep.detectedRegions {
                    print("  - [\(r.category.displayName)] \(r.maskedPreview)  (\(r.rect.x),\(r.rect.y),\(r.rect.width)×\(r.rect.height))")
                }
                if let out = rep.outputPath { print(L("  输出：{0}", out)) }
                if let ver = rep.verification { print(L("  二次复核：{0}（疑似残留 {1} 处）", ver.status.rawValue, ver.residualRegions.count)) }
                for w in rep.warnings { print("  ⚠ \(w)") }
            }
            return 0
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }

    // MARK: - 2. cutout

    static func runCutout(_ args: [String]) -> Int32 {
        var input: String?
        var output: String?
        var detectOnly = false
        var instances: [Int]?
        var background: CutoutBackground = .transparent
        var edgeShift = 0.0
        var edgeFeather = 0.0
        var trim = false
        var maskOnly = false
        var format: ImageFormat?
        var jsonOutput = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                print("""
                \(L("用法")) cobaltype cutout <input> [options]
                  --detect, --detect-only \(L("仅检测前景主体实例编号与包围盒"))
                  -o, --output <path>     \(L("输出路径"))
                  --instances <1,2>       \(L("指定前景主体实例编号（默认全部主体）"))
                  --bg <spec>             \(L("transparent（默认）| #RRGGBB | gradient:#C1,#C2,135 | 背景图路径"))
                  --edge-shift <px>       \(L("蒙版边缘内缩/外扩（-12 ~ 12）"))
                  --feather <px>          \(L("蒙版边缘羽化半径（0 ~ 24）"))
                  --trim                  \(L("自动裁切外部透明留白"))
                  --mask-only             \(L("仅导出灰度 Alpha 蒙版"))
                  -f, --format <fmt>      \(L("输出格式（png / heic / avif / jpeg / tiff）"))
                  --json                  \(L("输出 JSON"))
                """)
                return 0
            case "--detect", "--detect-only": detectOnly = true
            case "-o", "--output":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                output = v
            case "--instances":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                instances = v.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            case "--bg":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                let low = v.lowercased()
                if low == "transparent" || low == "none" {
                    background = .transparent
                } else if low.hasPrefix("gradient:") {
                    let parts = v.dropFirst("gradient:".count).split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
                    if parts.count >= 2, let c1 = RGB8Color.parse(parts[0]), let c2 = RGB8Color.parse(parts[1]) {
                        background = .linearGradient(start: c1, end: c2, angleDegrees: parts.count >= 3 ? (Double(parts[2]) ?? 135) : 135)
                    } else { writeStderr(L("错误：无效 gradient 参数。\n")); return 2 }
                } else if let c = RGB8Color.parse(v) {
                    background = .solidColor(c)
                } else {
                    background = .customImagePath(v)
                }
            case "--edge-shift":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let d = Double(v) else { return 2 }
                edgeShift = d
            case "--feather":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let d = Double(v) else { return 2 }
                edgeFeather = d
            case "--trim": trim = true
            case "--mask-only": maskOnly = true
            case "-f", "--format":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let f = try? ImageProcessingService.parseOutputFormat(v) else { return 2 }
                format = f
            case "--json": jsonOutput = true
            default:
                if args[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", args[i])); return 2 }
                input = args[i]
            }
            i += 1
        }

        guard let input else { writeStderr(L("错误：请指定输入图片路径。\n")); return 2 }
        do {
            let rep = try WorkstationService().cutoutFile(
                inputPath: input, outputPath: output, detectOnly: detectOnly,
                options: SubjectCutoutOptions(instanceIndices: instances, background: background, edgeShift: edgeShift, edgeFeather: edgeFeather, trimTransparentBounds: trim, exportMaskOnly: maskOnly, outputFormat: format)
            )
            if jsonOutput { printJSON(rep) }
            else {
                print(L("✔ 主体{0}完成 · 检出 {1} 个主体 · {2}×{3}", detectOnly ? L("检测") : L("抠图"), rep.detectedInstances.count, rep.width, rep.height))
                if let out = rep.outputPath { print(L("  输出：{0}", out)) }
            }
            return 0
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }

    // MARK: - 3. studio

    static func runStudio(_ args: [String]) -> Int32 {
        var input: String?
        var output: String?
        var templatePath: String?
        var template = StudioTemplate()
        var jsonOutput = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                print("""
                \(L("用法")) cobaltype studio <input> [options]
                  -o, --output <path>     \(L("输出路径"))
                  --template <file.json>  \(L("从 JSON 设计模板加载"))
                  --preset <name>         editorial_blue_white | pure_white | porcelain_gray | midnight_dark | editorial_grid | cobalt_gradient
                  --chrome <style>        macos_window | borderless | product_showcase
                  --window-title <text>   \(L("macOS 窗口标题文字"))
                  --aspect <w:h>          \(L("目标画布比例（如 16:9、4:3、1:1）"))
                  --padding <px>          \(L("留白像素（默认 72）"))
                  --radius <px>           \(L("圆角半径（默认 14）"))
                  --shadow <0..1>         \(L("阴影强度（默认 0.22）"))
                  --badge <text>          \(L("顶部编号/角标"))
                  --title <text>          \(L("杂志风主标题"))
                  --subtitle <text>       \(L("副标题"))
                  --brand <text>          \(L("底部品牌名"))
                  --caption <text>        \(L("底部右侧说明文字"))
                  --logo <path>           \(L("可选 Logo 图片路径"))
                  -f, --format <fmt>      png | jpeg | heic | avif
                  --json                  \(L("输出 JSON"))
                """)
                return 0
            case "-o", "--output":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                output = v
            case "--template":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                templatePath = v
            case "--preset":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let p = StudioBackdropPreset.parse(v) else { return 2 }
                template.backdrop = p
            case "--chrome":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let c = StudioChromeStyle.parse(v) else { return 2 }
                template.chromeStyle = c
            case "--window-title":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                template.windowTitle = v
            case "--aspect":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let ar = AspectRatioPreset.parseRatio(v) else { return 2 }
                template.aspectRatio = ar
            case "--padding":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(v) else { return 2 }
                template.padding = n
            case "--radius":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let d = Double(v) else { return 2 }
                template.cornerRadius = d
            case "--shadow":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let d = Double(v) else { return 2 }
                template.shadowIntensity = d
            case "--badge":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                template.issueBadge = v
            case "--title":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                template.title = v
            case "--subtitle":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                template.subtitle = v
            case "--brand":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                template.brandName = v
            case "--caption":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                template.caption = v
            case "--logo":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                template.logoImagePath = v
            case "-f", "--format":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let f = try? ImageProcessingService.parseOutputFormat(v) else { return 2 }
                template.outputFormat = f
            case "--json": jsonOutput = true
            default:
                if args[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", args[i])); return 2 }
                input = args[i]
            }
            i += 1
        }

        guard let input else { writeStderr(L("错误：请指定输入图片路径。\n")); return 2 }
        do {
            if let tp = templatePath {
                let loadedTpl = try StudioTemplate.fromJSON(try Data(contentsOf: URL(fileURLWithPath: (tp as NSString).expandingTildeInPath)))
                template = loadedTpl
            }
            let rep = try WorkstationService().renderStudioFile(inputPath: input, outputPath: output, template: template)
            if jsonOutput { printJSON(rep) }
            else {
                print(L("✔ 杂志风精装完成 · {0}×{1} · {2} · {3} ms", rep.width, rep.height, rep.formattedSize, rep.elapsedMs))
                print(L("  输出：{0}", rep.outputPath))
            }
            return 0
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }

    // MARK: - 4. smart-crop

    static func runSmartCrop(_ args: [String]) -> Int32 {
        var input: String?
        var output: String?
        var detectOnly = false
        var aspect = 1.0
        var width: Int?
        var height: Int?
        var priority: SmartCropPriority = .balanced
        var anchorX: Double?
        var anchorY: Double?
        var fallback: ExtremeAspectFallbackStrategy = .autoSafe
        var format: ImageFormat?
        var jsonOutput = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                print("""
                \(L("用法")) cobaltype smart-crop <input> [options]
                  --detect, --detect-only \(L("仅返回检测到的视觉焦点区域"))
                  --aspect <w:h>        \(L("目标宽高比（如 1:1、16:9、3:4、9:16）"))
                  -w, --width <px>      \(L("可选输出宽度"))
                  -H, --height <px>     \(L("可选输出高度"))
                  --priority <mode>     balanced | faces_first | foreground_subject | text_first | saliency
                  --anchor <x,y>        \(L("手动焦点锚点（归一化 0..1，如 0.5,0.35）"))
                  --fallback <mode>     \(L("auto_safe（默认）| force_crop | pad_canvas | extend_backdrop"))
                  -f, --format <fmt>    \(L("输出格式"))
                  -o, --output <path>   \(L("输出路径"))
                  --json                \(L("输出 JSON"))
                """)
                return 0
            case "--detect", "--detect-only": detectOnly = true
            case "--aspect":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let ar = AspectRatioPreset.parseRatio(v) else { return 2 }
                aspect = ar
            case "-w", "--width":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(v) else { return 2 }
                width = n
            case "-H", "--height":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(v) else { return 2 }
                height = n
            case "--priority":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let p = SmartCropPriority.parse(v) else { return 2 }
                priority = p
            case "--anchor":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                let parts = v.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                guard parts.count == 2 else { return 2 }
                anchorX = parts[0]; anchorY = parts[1]
            case "--fallback":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let fb = ExtremeAspectFallbackStrategy.parse(v) else { return 2 }
                fallback = fb
            case "-f", "--format":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let f = try? ImageProcessingService.parseOutputFormat(v) else { return 2 }
                format = f
            case "-o", "--output":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                output = v
            case "--json": jsonOutput = true
            default:
                if args[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", args[i])); return 2 }
                input = args[i]
            }
            i += 1
        }

        guard let input else { writeStderr(L("错误：请指定输入图片路径。\n")); return 2 }
        do {
            let rep = try WorkstationService().smartCropFile(
                inputPath: input, outputPath: output, detectOnly: detectOnly,
                options: SmartCropOptions(targetAspectRatio: aspect, targetWidth: width, targetHeight: height, priority: priority, manualAnchorX: anchorX, manualAnchorY: anchorY, fallbackStrategy: fallback, outputFormat: format)
            )
            if jsonOutput { printJSON(rep) }
            else {
                print(L("✔ 智能裁剪完成 · 策略：{0} · {1}×{2} · 检出 {3} 个视觉焦点", rep.appliedStrategy ?? "detect", rep.outputWidth, rep.outputHeight, rep.detectedRegions.count))
                if let out = rep.outputPath { print(L("  输出：{0}", out)) }
            }
            return 0
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }

    // MARK: - 5. pack

    static func runPack(_ args: [String]) async -> Int32 {
        var input: String?
        var outDir: String?
        var presetIds: [String] = []
        var appIcons = false
        var includeWebIcons = true
        var customConfig: String?
        var listPresets = false
        var jsonOutput = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                print("""
                \(L("用法")) cobaltype pack <input> -d <output_dir> [options]
                  --list-presets          \(L("列出全部可用平台预设规格"))
                  --presets <id1,id2>     \(L("指定逗号分隔的预设 ID（如 xiaohongshu_3x4,wechat_cover,x_post_16x9,og_image）"))
                  --app-icons             \(L("生成 macOS AppIcon (.iconset + AppIcon.icns) 及网站图标包"))
                  --no-web-icons          \(L("仅生成 macOS AppIcon（不含 web favicons）"))
                  --config <file.json>    \(L("加载自定义平台预设 JSON 配置文件"))
                  -d, --out-dir <dir>     \(L("输出目录"))
                  --json                  \(L("输出 JSON"))
                """)
                return 0
            case "--list-presets": listPresets = true
            case "--presets":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                presetIds = v.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            case "--app-icons": appIcons = true
            case "--no-web-icons": includeWebIcons = false
            case "--config":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                customConfig = v
            case "-d", "--out-dir":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outDir = v
            case "--json": jsonOutput = true
            default:
                if args[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", args[i])); return 2 }
                input = args[i]
            }
            i += 1
        }

        do {
            if listPresets {
                let cat = try PlatformPresetCatalog.loadEffective(customConfigPath: customConfig)
                if jsonOutput { printJSON(cat) }
                else {
                    print(L("可用平台预设（{0} 项）：", cat.presets.count))
                    for p in cat.presets {
                        print("  \(p.id.padding(toLength: 20, withPad: " ", startingAt: 0)) \(p.width)×\(p.height) \(p.format.displayName)  [\(p.platform)] \(p.name)")
                    }
                }
                return 0
            }
            guard let input, let outDir else { writeStderr(L("错误：请指定输入图片路径与 -d 输出目录。\n")); return 2 }
            let ws = WorkstationService()
            if appIcons {
                let rep = try await CobaltypeBlockingExecutor.run { [includeWebIcons] in
                    try ws.generateAppIcons(inputPath: input, outputDir: outDir, includeWebIcons: includeWebIcons, buildICNS: true)
                }
                if jsonOutput { printJSON(rep) }
                else { print(L("✔ 图标包生成完成（{0} 个文件） · icns: {1}", rep.generatedFiles.count, rep.icnsPath ?? L("未生成"))) }
            } else {
                let rep = try await ws.exportPlatformPack(inputPath: input, presetIds: presetIds, outputDir: outDir, customConfigPath: customConfig)
                if jsonOutput { printJSON(rep) }
                else {
                    print(L("✔ 多规格资产包导出完成：成功 {0}/{1} · {2} ms", rep.succeededCount, rep.totalPresets, rep.elapsedMs))
                    for item in rep.items {
                        print("  - [\(item.presetId)] \(item.width)×\(item.height) · \(item.formattedSize) · \(item.outputPath)")
                    }
                }
            }
            return 0
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }

    // MARK: - 6. optimize

    static func runOptimize(_ args: [String]) -> Int32 {
        var input: String?
        var output: String?
        var maxBytes: Int?
        var minW: Int?
        var minH: Int?
        var exactW: Int?
        var exactH: Int?
        var minSSIM: Double?
        var minPSNR: Double?
        var formats: [ImageFormat]?
        var preserveAlpha = true
        var allowResizing = true
        var priority: OptimizationPriority = .balanced
        var contentAware = false
        var metaPolicy: MetadataPolicy = .stripAllExceptColorAndProvenance
        var jsonOutput = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                print("""
                \(L("用法")) cobaltype optimize <input> [options]
                  --max-size <size>       \(L("硬约束最大体积（如 300KB、1.5MB）"))
                  --min-width <px>        \(L("硬约束最低宽度"))
                  --min-height <px>       \(L("硬约束最低高度"))
                  --exact-width <px>      \(L("精确宽度"))
                  --exact-height <px>     \(L("精确高度"))
                  --min-ssim <0..1>       \(L("硬约束最低 SSIM（如 0.96）"))
                  --min-psnr <dB>         \(L("硬约束最低 PSNR（如 38）"))
                  --formats <f1,f2>       \(L("允许的输出格式列表（如 heic,jpeg,png）"))
                  --no-resize             \(L("禁止缩放分辨率"))
                  --allow-drop-alpha      \(L("允许放弃透明通道"))
                  --priority <mode>       balanced | max_quality | min_size | preserve_resolution | text_and_edges
                  --content-aware         \(L("开启内容感知压缩（保护文字/人脸/主体/技术线条）"))
                  --metadata-policy <p>   keep_all | strip_privacy | preserve_provenance | strip_all
                  -o, --output <path>     \(L("输出路径（仅当硬约束全部可满足时写入）"))
                  --json                  \(L("输出 JSON（含 Pareto 前沿与冲突诊断）"))
                """)
                return 0
            case "--max-size", "-t":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let b = try? ByteSizeParser.parse(v) else { return 2 }
                maxBytes = b
            case "--min-width":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(v) else { return 2 }
                minW = n
            case "--min-height":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(v) else { return 2 }
                minH = n
            case "--exact-width":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(v) else { return 2 }
                exactW = n
            case "--exact-height":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(v) else { return 2 }
                exactH = n
            case "--min-ssim":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let d = Double(v) else { return 2 }
                minSSIM = d
            case "--min-psnr":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let d = Double(v) else { return 2 }
                minPSNR = d
            case "--formats":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                let parsed = v.split(separator: ",").compactMap { try? ImageProcessingService.parseOutputFormat(String($0)) }
                if parsed.isEmpty { return 2 }
                formats = parsed
            case "--no-resize": allowResizing = false
            case "--allow-drop-alpha": preserveAlpha = false
            case "--priority":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let p = OptimizationPriority.parse(v) else { return 2 }
                priority = p
            case "--content-aware": contentAware = true
            case "--metadata-policy":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let p = MetadataPolicy.parse(v) else { return 2 }
                metaPolicy = p
            case "-o", "--output":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                output = v
            case "--json": jsonOutput = true
            default:
                if args[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", args[i])); return 2 }
                input = args[i]
            }
            i += 1
        }

        guard let input else { writeStderr(L("错误：请指定输入图片路径。\n")); return 2 }
        do {
            let constraints = OptimizationConstraints(
                maxBytes: maxBytes, minWidth: minW, minHeight: minH, exactWidth: exactW, exactHeight: exactH,
                minSSIM: minSSIM, minPSNR: minPSNR, allowedFormats: formats,
                preserveAlpha: preserveAlpha, allowResizing: allowResizing,
                metadataPolicy: metaPolicy, priority: priority
            )
            let rep = try WorkstationService().optimizeFile(inputPath: input, outputPath: output, contentAware: contentAware, constraints: constraints)
            if jsonOutput { printJSON(rep) }
            else if rep.status == .feasible, let sel = rep.selected {
                print(L("✔ 约束求解成功 · {0} · {1} · {2}×{3} · SSIM {4} · Pareto 前沿 {5} 个", sel.format.uppercased(), sel.formattedSize, sel.width, sel.height, String(format: "%.4f", sel.ssim), rep.paretoFront.count))
                if let out = rep.outputPath { print(L("  输出：{0}", out)) }
            } else {
                print(L("✘ 硬约束无法同时满足（未暗中妥协写入）："))
                for v in rep.violations { print(L("  - [{0}] 要求 {1}，最佳仅达 {2}：{3}", v.constraint, v.required, v.bestAchieved, v.explanation)) }
                for c in rep.compromiseSuggestions { print(L("  → 可选折中：{0}", c.summary)) }
            }
            return rep.status == .feasible ? 0 : 3
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }

    // MARK: - 7. quality

    static func runQuality(_ args: [String]) -> Int32 {
        var positional: [String] = []
        var align: ResolutionAlignmentMode = .strictExactOnly
        var evaluateOCR = false
        var heatmapPath: String?
        var gain = 6.0
        var minSSIM: Double?
        var minPSNR: Double?
        var maxBytes: Int?
        var requireSameRes = false
        var jsonOutput = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                print("""
                \(L("用法")) cobaltype quality <reference_image> <candidate_image> [options]
                  --alignment <mode>   \(L("strict_exact（默认）| upscale_candidate | downscale_reference"))
                  --ocr                \(L("开启本地 Vision OCR 文字保留率与文字区清晰度对比"))
                  --heatmap <out.png>  \(L("输出像素差异热力图 PNG"))
                  --gain <factor>      \(L("热力图差异放大倍率（默认 6.0）"))
                  --min-ssim <0..1>    \(L("审核阈值：最低 SSIM"))
                  --min-psnr <dB>      \(L("审核阈值：最低 PSNR"))
                  --max-bytes <size>   \(L("审核阈值：最大体积"))
                  --require-same-res   \(L("审核阈值：要求同分辨率"))
                  --json               \(L("输出结构化 JSON"))
                """)
                return 0
            case "--alignment":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let a = ResolutionAlignmentMode.parse(v) else { return 2 }
                align = a
            case "--ocr": evaluateOCR = true
            case "--heatmap":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                heatmapPath = v
            case "--gain":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let g = Double(v) else { return 2 }
                gain = g
            case "--min-ssim":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let d = Double(v) else { return 2 }
                minSSIM = d
            case "--min-psnr":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let d = Double(v) else { return 2 }
                minPSNR = d
            case "--max-bytes":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag), let b = try? ByteSizeParser.parse(v) else { return 2 }
                maxBytes = b
            case "--require-same-res": requireSameRes = true
            case "--json": jsonOutput = true
            default:
                if args[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", args[i])); return 2 }
                positional.append(args[i])
            }
            i += 1
        }

        guard positional.count == 2 else { writeStderr(L("错误：请指定原图路径与候选图路径。\n")); return 2 }
        let hasThresh = minSSIM != nil || minPSNR != nil || maxBytes != nil || requireSameRes
        let thresholds = hasThresh ? QualityAuditThresholds(minSSIM: minSSIM, minPSNR: minPSNR, maxBytes: maxBytes, requireSameResolution: requireSameRes) : nil

        do {
            let rep = try WorkstationService().auditQualityFiles(
                referencePath: positional[0], candidatePath: positional[1],
                alignment: align, thresholds: thresholds, evaluateOCR: evaluateOCR,
                heatmapOutputPath: heatmapPath, heatmapGain: gain
            )
            if jsonOutput { printJSON(rep) }
            else {
                let c = rep.comparison
                print(L("质量审核：{0} · SSIM {1} · PSNR {2} · MSE {3}", c.fidelityLabel, String(format: "%.4f", c.ssim), c.psnrDb.map { String(format: "%.2f dB", $0) } ?? "∞", c.mse))
                print(L("  边缘保留：{0} · 色彩偏移：{1} · 体积：{2} → {3}", String(format: "%.2f%%", c.edgeSharpnessRetention * 100), c.meanColorDeltaRGB, ByteSizeParser.format(c.referenceBytes), ByteSizeParser.format(c.candidateBytes)))
                if let ocr = c.ocrMetrics {
                    print(L("  OCR 文字保留：{0}（{1} → {2} 字符）", String(format: "%.1f%%", ocr.characterRetentionRatio * 100), ocr.referenceCharCount, ocr.candidateCharCount))
                }
                if let passed = c.auditPassed {
                    print(L("  阈值结论：{0}", passed ? L("✔ 通过") : L("✘ 未通过：{0}", c.failedChecks.joined(separator: "；"))))
                }
            }
            return rep.comparison.auditPassed == false ? 3 : 0
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }

    // MARK: - 8. forensics

    static func runForensics(_ args: [String]) -> Int32 {
        var input: String?
        var allowOnline = false
        var watermarkOCR = true
        var stats = true
        var jsonOutput = false

        var i = 0
        while i < args.count {
            let (flag, _) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                print("""
                \(L("用法")) cobaltype forensics <input> [options]
                  --allow-online      \(L("允许 C2PA 联机 OCSP / 远程 Manifest 校验证书状态（默认严格离线）"))
                  --no-watermark-ocr  \(L("跳过本地 Vision OCR 可见 AI 水印检测"))
                  --no-stats          \(L("跳过 Accelerate/vDSP 辅助统计线索分析"))
                  --json              \(L("输出结构化多证据审核报告 JSON"))
                """)
                return 0
            case "--allow-online": allowOnline = true
            case "--no-watermark-ocr": watermarkOCR = false
            case "--no-stats": stats = false
            case "--json": jsonOutput = true
            default:
                if args[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", args[i])); return 2 }
                input = args[i]
            }
            i += 1
        }

        guard let input else { writeStderr(L("错误：请指定图片路径。\n")); return 2 }
        do {
            let rep = try WorkstationService().auditProvenanceFile(
                path: input,
                options: ForensicsAuditOptions(allowOnlineC2PACertChecks: allowOnline, runVisibleWatermarkOCR: watermarkOCR, runStatisticalClues: stats)
            )
            if jsonOutput { printJSON(rep) }
            else {
                let a = rep.audit
                print(L("来源与 AI 审核报告 · {0}", URL(fileURLWithPath: rep.path).lastPathComponent))
                print(L("  综合结论：{0}", a.conclusionLabels.joined(separator: "；")))
                print(L("  C2PA 凭证：{0} (SDK {1})", a.c2paLayer.statusLabel, a.c2paLayer.c2paSDKVersion))
                if let gen = a.metadataLayer.generatorTool {
                    print(L("  元数据声明（未经密码学验证）：{0} {1}", gen, a.metadataLayer.modelName ?? ""))
                } else if let model = a.metadataLayer.modelName {
                    print("  \(L("模型 / 权重"))  \(model)")
                }
                if let aigc = a.aigcLayer {
                    print("  " + L("C · GB 45438—2025 生成与传播声明"))
                    for record in aigc.records {
                        for field in record.displayFields { print("    \(field.key)  \(field.value)") }
                    }
                    for note in aigc.notices { print("    " + note) }
                }
                for wm in a.watermarkLayer {
                    print(L("  水印 [{0}]：{1} — {2}", wm.detectorId, wm.status.rawValue, wm.note))
                    if let url = wm.manualVerificationURL { print("    " + url) }
                }
            }
            return 0
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }

    // MARK: - 9. frames

    static func runFrames(_ args: [String]) -> Int32 {
        guard let sub = args.first else {
            writeStderr(L("用法：cobaltype frames <inspect|extract|contact-sheet|edit> <input> [options]\n")); return 2
        }
        if sub == "-h" || sub == "--help" {
            print("""
            \(L("用法")) cobaltype frames <inspect|extract|contact-sheet|edit> <input> [options]
              inspect <input> [--json]
              extract <input> -d <out_dir> [--indices 0,5,10 | --range 0.5,2.0 | --interval 0.5] [-f png|jpeg] [--json]
              contact-sheet <input> [-o out.png] [--columns 4] [--max-frames 24] [--max-width 1600] [--json]
              edit <input> [-o out.gif|out.png] [--delete 1,3] [--order 0,2,4] [--speed 2.0] [-f gif|apng] [--json]
            """)
            return 0
        }
        let rest = Array(args.dropFirst())
        var input: String?
        var outPath: String?
        var outDir: String?
        var indices: [Int]?
        var rangePair: (Double, Double)?
        var interval: Double?
        var columns = 4
        var maxFrames = 24
        var maxWidth = 1600
        var deleteIndices: [Int] = []
        var frameOrder: [Int]?
        var speed = 1.0
        var formatRaw: String?
        var jsonOutput = false

        var i = 0
        while i < rest.count {
            let (flag, inlineVal) = splitFlag(rest[i])
            switch flag {
            case "-o", "--output":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag) else { return 2 }
                outPath = v
            case "-d", "--out-dir":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag) else { return 2 }
                outDir = v
            case "--indices":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag) else { return 2 }
                indices = v.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            case "--range":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag) else { return 2 }
                let parts = v.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                guard parts.count == 2 else { return 2 }
                rangePair = (parts[0], parts[1])
            case "--interval":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag), let d = Double(v) else { return 2 }
                interval = d
            case "--columns":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag), let n = Int(v) else { return 2 }
                columns = n
            case "--max-frames":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag), let n = Int(v) else { return 2 }
                maxFrames = n
            case "--max-width":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag), let n = Int(v) else { return 2 }
                maxWidth = n
            case "--delete":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag) else { return 2 }
                deleteIndices = v.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            case "--order":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag) else { return 2 }
                frameOrder = v.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            case "--speed":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag), let d = Double(v) else { return 2 }
                speed = d
            case "-f", "--format":
                guard let v = inlineVal ?? nextValue(rest, index: &i, flag: flag) else { return 2 }
                formatRaw = v
            case "--json": jsonOutput = true
            default:
                if rest[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", rest[i])); return 2 }
                input = rest[i]
            }
            i += 1
        }

        guard let input else { writeStderr(L("错误：请指定动态图片路径。\n")); return 2 }
        let ws = WorkstationService()
        do {
            switch sub.lowercased() {
            case "inspect":
                let rep = try ws.inspectAnimationFile(path: input)
                if jsonOutput { printJSON(rep) }
                else { print(L("✔ {0} · {1}×{2} · {3} 帧 · 总时长 {4}s · 均帧率 {5} fps", rep.format.uppercased(), rep.canvasWidth, rep.canvasHeight, rep.frameCount, rep.totalDurationSeconds, rep.averageFPS)) }
                return 0
            case "contact-sheet":
                let rep = try ws.generateContactSheetFile(inputPath: input, outputPath: outPath, options: ContactSheetOptions(columns: columns, maxFrames: maxFrames, maxSheetWidth: maxWidth), explicitIndices: indices)
                if jsonOutput { printJSON(rep) }
                else { print(L("✔ Contact Sheet 已导出（{0}/{1} 帧，{2}×{3}）：{4}", rep.includedFrameIndices.count, rep.totalSourceFrames, rep.width, rep.height, rep.outputPath)) }
                return 0
            case "extract":
                guard let outDir else { writeStderr(L("错误：extract 需要 -d <out_dir>。\n")); return 2 }
                let sel: FrameSelectionMode
                if let idx = indices, !idx.isEmpty { sel = .indices(idx) }
                else if let (s, e) = rangePair { sel = .timeRange(startSeconds: s, endSeconds: e) }
                else if let iv = interval { sel = .interval(everySeconds: iv) }
                else { sel = .all }
                let fmt = formatRaw.flatMap { try? ImageProcessingService.parseOutputFormat($0) } ?? .png
                let rep = try ws.extractAnimationFrames(inputPath: input, outputDir: outDir, selection: sel, format: fmt)
                if jsonOutput { printJSON(rep) }
                else { print(L("✔ 已导出 {0} 帧至 {1}", rep.exportedCount, rep.outputDir)) }
                return 0
            case "edit":
                let fmt: ImageFormat = (formatRaw?.lowercased() == "apng" || formatRaw?.lowercased() == "png") ? .png : .gif
                let rep = try ws.editAnimationFile(inputPath: input, outputPath: outPath, options: AnimationEditOptions(frameOrder: frameOrder, deleteIndices: deleteIndices, speedMultiplier: speed, outputFormat: fmt))
                if jsonOutput { printJSON(rep) }
                else { print(L("✔ 动态图编辑完成：{0} → {1} 帧 · {2}s · {3}", rep.originalFrameCount, rep.outputFrameCount, rep.totalDurationSeconds, rep.outputPath)) }
                return 0
            default:
                writeStderr(L("错误：未知 frames 子命令 '{0}'。\n", sub)); return 2
            }
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }

    // MARK: - 10. run (Recipe Engine)

    static func runRecipe(_ args: [String]) async -> Int32 {
        var inputs: [String] = []
        var templateId: String?
        var recipePath: String?
        var outPath: String?
        var outDir: String?
        var dryRun = false
        var validateOnly = false
        var listTemplates = false
        var recursive = false
        var jsonOutput = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                print("""
                \(L("用法")) cobaltype run <input...> [--template <id> | --recipe <file.json>] [options]
                  --list-templates       \(L("列出内置配方模板"))
                  --template <id>        \(L("使用内置配方：screenshot_delivery | ecommerce_product | multi_platform_publish | tech_doc_figure"))
                  --recipe <file.json>   \(L("从版本化 JSON 文件加载配方"))
                  --validate             \(L("仅执行预检校验"))
                  --dry-run              \(L("预览执行计划（不实际写入文件）"))
                  -o, --output <path>    \(L("单图输出路径"))
                  -d, --out-dir <dir>    \(L("输出目录（批量模式）"))
                  -r, --recursive        \(L("目录递归处理"))
                  --json                 \(L("输出结构化 JSON"))
                """)
                return 0
            case "--list-templates": listTemplates = true
            case "--template":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                templateId = v
            case "--recipe":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                recipePath = v
            case "--validate": validateOnly = true
            case "--dry-run": dryRun = true
            case "-o", "--output":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outPath = v
            case "-d", "--out-dir":
                guard let v = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outDir = v
            case "-r", "--recursive": recursive = true
            case "--json": jsonOutput = true
            default:
                if args[i].hasPrefix("-") { writeStderr(L("错误：未知参数 {0}\n", args[i])); return 2 }
                inputs.append(args[i])
            }
            i += 1
        }

        if listTemplates {
            if jsonOutput { printJSON(Recipe.builtInTemplates) }
            else {
                for t in Recipe.builtInTemplates {
                    print("  \(t.id.padding(toLength: 24, withPad: " ", startingAt: 0)) \(t.name) — \(t.description ?? "")")
                }
            }
            return 0
        }

        let ws = WorkstationService()
        do {
            let recipe: Recipe
            if let rp = recipePath {
                recipe = try Recipe.fromJSON(try Data(contentsOf: URL(fileURLWithPath: (rp as NSString).expandingTildeInPath)))
            } else if let tid = templateId, let found = Recipe.builtInTemplates.first(where: { $0.id == tid }) {
                recipe = found
            } else {
                writeStderr(L("错误：请通过 --template 或 --recipe 指定配方（运行 --list-templates 查看内置配方）。\n")); return 2
            }

            if validateOnly {
                let rep = try await CobaltypeBlockingExecutor.run { [inputs] in
                    try ws.validateRecipe(recipe, inputPath: inputs.first)
                }
                if jsonOutput { printJSON(rep) } else { print(L("配方校验：{0}（{1} 步骤，{2} 条提示）", rep.valid ? L("✔ 通过") : L("✘ 失败"), rep.stepCount, rep.issues.count)) }
                return rep.valid ? 0 : 2
            }
            if dryRun {
                let plan = try await CobaltypeBlockingExecutor.run { [inputs] in
                    try ws.dryRunRecipe(recipe, inputPath: inputs.first)
                }
                if jsonOutput { printJSON(plan) }
                else {
                    print(L("Dry Run 计划：{0}", plan.recipeName))
                    for s in plan.steps { print("  - [\(s.willExecute ? L("执行") : L("跳过"))] \(s.stepId) (\(s.type))：\(s.summary)") }
                }
                return plan.valid ? 0 : 2
            }

            guard !inputs.isEmpty else { writeStderr(L("错误：请指定至少一个输入图片或目录。\n")); return 2 }
            if inputs.count == 1 && !recursive {
                var isDir: ObjCBool = false
                let path = (inputs[0] as NSString).expandingTildeInPath
                if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), !isDir.boolValue {
                    let rep = try await CobaltypeBlockingExecutor.run { [inputs, outPath, outDir] in
                        try ws.runRecipeFile(recipe: recipe, inputPath: inputs[0], outputPath: outPath, outputDir: outDir)
                    }
                    if jsonOutput { printJSON(rep) }
                    else {
                        print(L("✔ 流水线「{0}」{1} · {2} ms", rep.recipeName, rep.status, rep.elapsedMs))
                        for s in rep.steps { print("  - [\(s.status)] \(s.stepId): \(s.summary) (\(s.elapsedMs) ms)") }
                        if let out = rep.outputPath { print(L("  输出：{0}", out)) }
                    }
                    return rep.status == "failed" ? 1 : 0
                }
            }
            let batch = try await ws.runRecipeBatch(recipe: recipe, inputPaths: inputs, outputDir: outDir, recursive: recursive)
            if jsonOutput { printJSON(batch) }
            else { print(L("✔ 批量流水线完成：成功 {0}/{1} · {2} ms", batch.succeededCount, batch.totalFiles, batch.elapsedMs)) }
            return batch.failedCount > 0 ? 1 : 0
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription)); return 1
        }
    }
}
