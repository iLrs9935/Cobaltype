import Foundation
import CobaltypeCore
import CobaltypeMCP

@main
struct CobaltypeCLI {
    static let version = "2.0.0"

    static func main() async {
        var args = Array(CommandLine.arguments.dropFirst())
        if let first = args.first, first == "--lang" || first.hasPrefix("--lang=") {
            let value = first == "--lang" ? args.dropFirst().first : String(first.dropFirst(7))
            guard let value, let language = CobaltypeLanguage(rawValue: value) else {
                writeStderr(L("不支持的语言。请选择 zh-Hans、zh-Hant、en 或 ja。") + "\n")
                exit(2)
            }
            CobaltypeLanguage.useForProcess(language)
            args.removeFirst(first == "--lang" ? 2 : 1)
        }
        let exitCode = await run(args: args)
        exit(exitCode)
    }

    static func run(args: [String]) async -> Int32 {
        guard let first = args.first else {
            printMainHelp()
            return 0
        }

        switch first {
        case "-h", "--help", "help":
            if args.count >= 2 {
                let command = args[1]
                if !["help", "-h", "--help"].contains(command) {
                    return await run(args: [command, "--help"])
                }
                printMainHelp()
            } else {
                printMainHelp()
            }
            return 0

        case "-v", "--version", "version":
            print("cobaltype \(version)")
            return 0

        case "compress", "c":
            return await runCompress(Array(args.dropFirst()))

        case "resize", "r":
            return await runResize(Array(args.dropFirst()))

        case "convert", "cv":
            return await runConvert(Array(args.dropFirst()))

        case "transform", "crop", "t":
            return await runTransform(Array(args.dropFirst()))

        case "inspect", "i", "info":
            return await CobaltypeBlockingExecutor.runNonThrowing { runInspect(Array(args.dropFirst())) }

        case "formats":
            return await CobaltypeBlockingExecutor.runNonThrowing { runFormats(Array(args.dropFirst())) }

        case "redact":
            return await CobaltypeBlockingExecutor.runNonThrowing { runRedact(Array(args.dropFirst())) }

        case "cutout":
            return await CobaltypeBlockingExecutor.runNonThrowing { runCutout(Array(args.dropFirst())) }

        case "studio", "frame":
            return await CobaltypeBlockingExecutor.runNonThrowing { runStudio(Array(args.dropFirst())) }

        case "smart-crop", "smartcrop":
            return await CobaltypeBlockingExecutor.runNonThrowing { runSmartCrop(Array(args.dropFirst())) }

        case "pack":
            return await runPack(Array(args.dropFirst()))

        case "optimize", "opt":
            return await CobaltypeBlockingExecutor.runNonThrowing { runOptimize(Array(args.dropFirst())) }

        case "quality", "compare", "audit":
            return await CobaltypeBlockingExecutor.runNonThrowing { runQuality(Array(args.dropFirst())) }

        case "forensics", "verify", "provenance":
            return await CobaltypeBlockingExecutor.runNonThrowing { runForensics(Array(args.dropFirst())) }

        case "frames", "anim":
            return await CobaltypeBlockingExecutor.runNonThrowing { runFrames(Array(args.dropFirst())) }

        case "run", "pipeline", "recipe":
            return await runRecipe(Array(args.dropFirst()))

        case "mcp":
            if args.dropFirst().contains(where: { $0 == "-h" || $0 == "--help" }) {
                printMCPHelp()
                return 0
            }
            let server = CobaltypeMCPServer()
            await server.runStdio()
            return 0

        default:
            writeStderr(L("错误：未知命令 '{0}'。运行 'cobaltype --help' 查看用法。\n", first))
            return 2
        }
    }

    // MARK: - 1. compress

    private static func runCompress(_ args: [String]) async -> Int32 {
        var inputs: [String] = []
        var targetRaw: String?
        var losslessOnly = false
        var formatRaw = "original"
        var outputPath: String?
        var outputDir: String?
        var suffix = "_compressed"
        var inPlace = false
        var allowResizing = true
        var stripMetadata = true
        var maxLongEdge: Int?
        var recursive = false
        var jobs = ProcessInfo.processInfo.activeProcessorCount
        var strictTarget = false
        var jsonOutput = false
        var quiet = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                printCompressHelp()
                return 0
            case "-t", "--target":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                targetRaw = val
            case "--lossless":
                losslessOnly = true
            case "-f", "--format":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                formatRaw = val
            case "-o", "--output":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outputPath = val
            case "-d", "--out-dir", "--output-dir":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outputDir = val
            case "--suffix":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                suffix = val
            case "--in-place", "--overwrite":
                inPlace = true
            case "--no-resize":
                allowResizing = false
            case "--keep-metadata":
                stripMetadata = false
            case "--max-edge":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let px = Int(val), px >= 32 else {
                    writeStderr(L("错误：--max-edge 需要 >= 32 的整数像素值。\n"))
                    return 2
                }
                maxLongEdge = px
            case "-r", "--recursive":
                recursive = true
            case "-j", "--jobs":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(val), n >= 1 else {
                    writeStderr(L("错误：--jobs 需要 >= 1 的整数。\n"))
                    return 2
                }
                jobs = n
            case "--strict-target":
                strictTarget = true
            case "--json":
                jsonOutput = true
            case "-q", "--quiet":
                quiet = true
            case "--":
                inputs.append(contentsOf: args[(i + 1)...])
                i = args.count
            default:
                if args[i].hasPrefix("-") {
                    writeStderr(L("错误：未知选项 '{0}'。运行 'cobaltype compress --help' 查看帮助。\n", args[i]))
                    return 2
                }
                inputs.append(args[i])
            }
            i += 1
        }

        guard !inputs.isEmpty else {
            writeStderr(L("错误：请指定至少一个输入图片文件或目录。\n"))
            return 2
        }
        if losslessOnly && targetRaw != nil {
            writeStderr(L("错误：--lossless 与 --target 不能同时指定。\n"))
            return 2
        }

        let mode: CompressionMode
        let targetBytes: Int
        if let raw = targetRaw {
            do {
                targetBytes = try ByteSizeParser.parse(raw)
                guard targetBytes >= 512 else { throw CompressionError.invalidTargetSize }
                mode = .targetSize
            } catch {
                writeStderr(L("错误：{0}\n", error.localizedDescription))
                return 2
            }
        } else {
            mode = .losslessOnly
            targetBytes = 500 * 1024
        }

        let formatPolicy: OutputFormatPolicy
        do {
            formatPolicy = try ImageProcessingService.parseFormatPolicy(formatRaw)
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription))
            return 2
        }

        let options = CompressionOptions(
            mode: mode,
            targetBytes: targetBytes,
            formatPolicy: formatPolicy,
            stripMetadata: stripMetadata,
            allowResizing: allowResizing,
            maxLongEdge: maxLongEdge
        )

        let service = ImageProcessingService()
        if isSingleFileInput(inputs) {
            do {
                let report = try await CobaltypeBlockingExecutor.run { [inputs, outputPath, outputDir, suffix, inPlace] in
                    try service.compressFile(
                        inputPath: inputs[0],
                        outputPath: outputPath,
                        outputDir: outputDir,
                        suffix: suffix,
                        inPlace: inPlace,
                        options: options
                    )
                }
                if jsonOutput {
                    printJSON(report)
                } else if !quiet {
                    printSingleCompressionReport(report)
                }
                return (strictTarget && !report.reachedTarget) ? 3 : 0
            } catch {
                emitError(error.localizedDescription, jsonOutput: jsonOutput)
                return 1
            }
        } else {
            if outputPath != nil {
                writeStderr(L("错误：批量处理多个文件或目录时，请使用 --out-dir 而不是 --output。\n"))
                return 2
            }
            do {
                let batch = try await service.compressBatch(
                    inputPaths: inputs,
                    outputDir: outputDir,
                    suffix: suffix,
                    recursive: recursive,
                    inPlace: inPlace,
                    maxConcurrency: jobs,
                    options: options
                )
                if jsonOutput {
                    printJSON(batch)
                } else if !quiet {
                    printBatchCompressionReport(batch)
                }
                if batch.failedCount > 0 { return 1 }
                if strictTarget && batch.reachedTargetCount < batch.succeededCount { return 3 }
                return 0
            } catch {
                emitError(error.localizedDescription, jsonOutput: jsonOutput)
                return 1
            }
        }
    }

    // MARK: - 2. resize

    private static func runResize(_ args: [String]) async -> Int32 {
        var inputs: [String] = []
        var width: Int?
        var height: Int?
        var scale: Double?
        var maxEdge: Int?
        var fitRaw = "fit"
        var preventUpscaling = false
        var formatRaw: String?
        var quality = 0.92
        var outputPath: String?
        var outputDir: String?
        var suffix = "_resized"
        var inPlace = false
        var stripMetadata = true
        var recursive = false
        var jobs = ProcessInfo.processInfo.activeProcessorCount
        var jsonOutput = false
        var quiet = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                printResizeHelp()
                return 0
            case "-w", "--width":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let px = Int(val), px >= 1 else {
                    writeStderr(L("错误：--width 需要 >= 1 的整数。\n"))
                    return 2
                }
                width = px
            case "-H", "--height":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let px = Int(val), px >= 1 else {
                    writeStderr(L("错误：--height 需要 >= 1 的整数。\n"))
                    return 2
                }
                height = px
            case "-s", "--scale":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                let cleaned = val.hasSuffix("%") ? String(val.dropLast()) : val
                guard let num = Double(cleaned), num > 0 else {
                    writeStderr(L("错误：无效的缩放比例 '{0}'。示例：0.5 或 50%。\n", val))
                    return 2
                }
                scale = val.hasSuffix("%") ? (num / 100.0) : num
            case "--max-edge":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let px = Int(val), px >= 16 else {
                    writeStderr(L("错误：--max-edge 需要 >= 16 的整数。\n"))
                    return 2
                }
                maxEdge = px
            case "--fit":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                fitRaw = val
            case "--no-upscale":
                preventUpscaling = true
            case "-f", "--format":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                formatRaw = val
            case "--quality":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let q = parseQuality(val) else {
                    writeStderr(L("错误：--quality 需在 0.05~1.0（或 5~100）之间。\n"))
                    return 2
                }
                quality = q
            case "-o", "--output":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outputPath = val
            case "-d", "--out-dir", "--output-dir":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outputDir = val
            case "--suffix":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                suffix = val
            case "--in-place", "--overwrite":
                inPlace = true
            case "--keep-metadata":
                stripMetadata = false
            case "-r", "--recursive":
                recursive = true
            case "-j", "--jobs":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(val), n >= 1 else {
                    writeStderr(L("错误：--jobs 需要 >= 1 的整数。\n"))
                    return 2
                }
                jobs = n
            case "--json":
                jsonOutput = true
            case "-q", "--quiet":
                quiet = true
            case "--":
                inputs.append(contentsOf: args[(i + 1)...])
                i = args.count
            default:
                if args[i].hasPrefix("-") {
                    writeStderr(L("错误：未知选项 '{0}'。运行 'cobaltype resize --help' 查看帮助。\n", args[i]))
                    return 2
                }
                inputs.append(args[i])
            }
            i += 1
        }

        guard !inputs.isEmpty else {
            writeStderr(L("错误：请指定输入图片或目录。\n"))
            return 2
        }

        let resizeMode: ResizeMode
        if let s = scale {
            resizeMode = .percentage(s)
        } else if let m = maxEdge {
            resizeMode = .maxLongEdge(m)
        } else if width != nil || height != nil {
            guard let fit = ResizeFitMode(rawValue: fitRaw.lowercased()) else {
                writeStderr(L("错误：无效的 --fit 模式 '{0}'，可选：fit、fill、stretch。\n", fitRaw))
                return 2
            }
            resizeMode = .dimensions(width: width, height: height, fit: fit)
        } else {
            writeStderr(L("错误：请指定 --width、--height、--scale 或 --max-edge 中的至少一项。\n"))
            return 2
        }

        let outFmt: ImageFormat?
        do {
            outFmt = try parseOptionalOutputFormat(formatRaw)
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription))
            return 2
        }

        let options = ResizeOptions(
            mode: resizeMode,
            preventUpscaling: preventUpscaling,
            outputFormat: outFmt,
            quality: quality,
            stripMetadata: stripMetadata
        )

        let service = ImageProcessingService()
        if isSingleFileInput(inputs) {
            do {
                let rep = try await CobaltypeBlockingExecutor.run { [inputs, outputPath, outputDir, suffix, inPlace] in
                    try service.resizeFile(
                        inputPath: inputs[0],
                        outputPath: outputPath,
                        outputDir: outputDir,
                        suffix: suffix,
                        inPlace: inPlace,
                        options: options
                    )
                }
                if jsonOutput { printJSON(rep) } else if !quiet { printSingleOperationReport(rep) }
                return 0
            } catch {
                emitError(error.localizedDescription, jsonOutput: jsonOutput)
                return 1
            }
        } else {
            if outputPath != nil {
                writeStderr(L("错误：批量处理时请使用 --out-dir。\n"))
                return 2
            }
            do {
                let batch = try await service.resizeBatch(
                    inputPaths: inputs,
                    outputDir: outputDir,
                    suffix: suffix,
                    recursive: recursive,
                    inPlace: inPlace,
                    maxConcurrency: jobs,
                    options: options
                )
                if jsonOutput { printJSON(batch) } else if !quiet { printBatchOperationReport(batch) }
                return batch.failedCount > 0 ? 1 : 0
            } catch {
                emitError(error.localizedDescription, jsonOutput: jsonOutput)
                return 1
            }
        }
    }

    // MARK: - 3. convert

    private static func runConvert(_ args: [String]) async -> Int32 {
        var inputs: [String] = []
        var targetFormatRaw: String?
        var quality = 0.90
        var bgRaw = "#FFFFFF"
        var outputPath: String?
        var outputDir: String?
        var suffix = ""
        var inPlace = false
        var stripMetadata = true
        var recursive = false
        var jobs = ProcessInfo.processInfo.activeProcessorCount
        var jsonOutput = false
        var quiet = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                printConvertHelp()
                return 0
            case "--to", "-f", "--format":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                targetFormatRaw = val
            case "--quality":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let q = parseQuality(val) else {
                    writeStderr(L("错误：--quality 需在 0.05~1.0（或 5~100）之间。\n"))
                    return 2
                }
                quality = q
            case "--bg", "--background":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                bgRaw = val
            case "-o", "--output":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outputPath = val
            case "-d", "--out-dir", "--output-dir":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outputDir = val
            case "--suffix":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                suffix = val
            case "--in-place", "--overwrite":
                inPlace = true
            case "--keep-metadata":
                stripMetadata = false
            case "-r", "--recursive":
                recursive = true
            case "-j", "--jobs":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(val), n >= 1 else {
                    writeStderr(L("错误：--jobs 需要 >= 1 的整数。\n"))
                    return 2
                }
                jobs = n
            case "--json":
                jsonOutput = true
            case "-q", "--quiet":
                quiet = true
            case "--":
                inputs.append(contentsOf: args[(i + 1)...])
                i = args.count
            default:
                if args[i].hasPrefix("-") {
                    writeStderr(L("错误：未知选项 '{0}'。运行 'cobaltype convert --help' 查看帮助。\n", args[i]))
                    return 2
                }
                inputs.append(args[i])
            }
            i += 1
        }

        guard !inputs.isEmpty else {
            writeStderr(L("错误：请指定输入图片或目录。\n"))
            return 2
        }
        guard let fmtStr = targetFormatRaw else {
            writeStderr(L("错误：请通过 --to 指定目标格式（jpeg / png / heic / avif / tiff / bmp）。\n"))
            return 2
        }

        let targetFormat: ImageFormat
        do {
            targetFormat = try ImageProcessingService.parseOutputFormat(fmtStr)
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription))
            return 2
        }

        guard let bgColor = RGB8Color.parse(bgRaw) else {
            writeStderr(L("错误：无效背景色 '{0}'，请使用 #RRGGBB（如 #FFFFFF）。\n", bgRaw))
            return 2
        }

        let options = ConvertOptions(
            targetFormat: targetFormat,
            quality: quality,
            backgroundColor: bgColor,
            stripMetadata: stripMetadata
        )

        let service = ImageProcessingService()
        if isSingleFileInput(inputs) {
            do {
                let rep = try await CobaltypeBlockingExecutor.run { [inputs, outputPath, outputDir, suffix, inPlace] in
                    try service.convertFile(
                        inputPath: inputs[0],
                        outputPath: outputPath,
                        outputDir: outputDir,
                        suffix: suffix,
                        inPlace: inPlace,
                        options: options
                    )
                }
                if jsonOutput { printJSON(rep) } else if !quiet { printSingleOperationReport(rep) }
                return 0
            } catch {
                emitError(error.localizedDescription, jsonOutput: jsonOutput)
                return 1
            }
        } else {
            if outputPath != nil {
                writeStderr(L("错误：批量转换时请使用 --out-dir。\n"))
                return 2
            }
            do {
                let batch = try await service.convertBatch(
                    inputPaths: inputs,
                    outputDir: outputDir,
                    suffix: suffix,
                    recursive: recursive,
                    inPlace: inPlace,
                    maxConcurrency: jobs,
                    options: options
                )
                if jsonOutput { printJSON(batch) } else if !quiet { printBatchOperationReport(batch) }
                return batch.failedCount > 0 ? 1 : 0
            } catch {
                emitError(error.localizedDescription, jsonOutput: jsonOutput)
                return 1
            }
        }
    }

    // MARK: - 4. transform (crop / rotate / flip)

    private static func runTransform(_ args: [String]) async -> Int32 {
        var inputs: [String] = []
        var rotateDeg = 0
        var flipH = false
        var flipV = false
        var cropRaw: String?
        var aspectRaw: String?
        var formatRaw: String?
        var quality = 0.92
        var outputPath: String?
        var outputDir: String?
        var suffix = "_edited"
        var inPlace = false
        var stripMetadata = true
        var recursive = false
        var jobs = ProcessInfo.processInfo.activeProcessorCount
        var jsonOutput = false
        var quiet = false

        var i = 0
        while i < args.count {
            let (flag, inlineVal) = splitFlag(args[i])
            switch flag {
            case "-h", "--help":
                printTransformHelp()
                return 0
            case "--rotate":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let deg = Int(val) else {
                    writeStderr(L("错误：--rotate 需要整数角度（0、90、180 或 270）。\n"))
                    return 2
                }
                rotateDeg = deg
            case "--flip-h":
                flipH = true
            case "--flip-v":
                flipV = true
            case "--crop":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                cropRaw = val
            case "--aspect":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                aspectRaw = val
            case "-f", "--format":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                formatRaw = val
            case "--quality":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let q = parseQuality(val) else {
                    writeStderr(L("错误：--quality 需在 0.05~1.0（或 5~100）之间。\n"))
                    return 2
                }
                quality = q
            case "-o", "--output":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outputPath = val
            case "-d", "--out-dir", "--output-dir":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                outputDir = val
            case "--suffix":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag) else { return 2 }
                suffix = val
            case "--in-place", "--overwrite":
                inPlace = true
            case "--keep-metadata":
                stripMetadata = false
            case "-r", "--recursive":
                recursive = true
            case "-j", "--jobs":
                guard let val = inlineVal ?? nextValue(args, index: &i, flag: flag), let n = Int(val), n >= 1 else {
                    writeStderr(L("错误：--jobs 需要 >= 1 的整数。\n"))
                    return 2
                }
                jobs = n
            case "--json":
                jsonOutput = true
            case "-q", "--quiet":
                quiet = true
            case "--":
                inputs.append(contentsOf: args[(i + 1)...])
                i = args.count
            default:
                if args[i].hasPrefix("-") {
                    writeStderr(L("错误：未知选项 '{0}'。运行 'cobaltype transform --help' 查看帮助。\n", args[i]))
                    return 2
                }
                inputs.append(args[i])
            }
            i += 1
        }

        guard !inputs.isEmpty else {
            writeStderr(L("错误：请指定输入图片或目录。\n"))
            return 2
        }
        guard let rotation = RotationAngle.fromDegrees(rotateDeg) else {
            writeStderr(L("错误：--rotate 仅支持 0、90、180、270（顺时针角度）。\n"))
            return 2
        }

        var cropRect: PixelCropRect?
        if let raw = cropRaw {
            guard let parsed = PixelCropRect.parse(raw) else {
                writeStderr(L("错误：无效的 --crop 格式 '{0}'，应为 x,y,width,height（如 100,50,800,600）。\n", raw))
                return 2
            }
            cropRect = parsed
        }

        var aspectRatio: Double?
        if let raw = aspectRaw {
            guard let parsed = AspectRatioPreset.parseRatio(raw) else {
                writeStderr(L("错误：无效的 --aspect 比例 '{0}'，示例：1:1、16:9、4:3。\n", raw))
                return 2
            }
            aspectRatio = parsed
        }

        let outFmt: ImageFormat?
        do {
            outFmt = try parseOptionalOutputFormat(formatRaw)
        } catch {
            writeStderr(L("错误：{0}\n", error.localizedDescription))
            return 2
        }

        let options = TransformOptions(
            rotation: rotation,
            flipHorizontal: flipH,
            flipVertical: flipV,
            cropRect: cropRect,
            centeredAspectRatio: aspectRatio,
            outputFormat: outFmt,
            quality: quality,
            stripMetadata: stripMetadata
        )

        let service = ImageProcessingService()
        if isSingleFileInput(inputs) {
            do {
                let rep = try await CobaltypeBlockingExecutor.run { [inputs, outputPath, outputDir, suffix, inPlace] in
                    try service.transformFile(
                        inputPath: inputs[0],
                        outputPath: outputPath,
                        outputDir: outputDir,
                        suffix: suffix,
                        inPlace: inPlace,
                        options: options
                    )
                }
                if jsonOutput { printJSON(rep) } else if !quiet { printSingleOperationReport(rep) }
                return 0
            } catch {
                emitError(error.localizedDescription, jsonOutput: jsonOutput)
                return 1
            }
        } else {
            if outputPath != nil {
                writeStderr(L("错误：批量变换时请使用 --out-dir。\n"))
                return 2
            }
            do {
                let batch = try await service.transformBatch(
                    inputPaths: inputs,
                    outputDir: outputDir,
                    suffix: suffix,
                    recursive: recursive,
                    inPlace: inPlace,
                    maxConcurrency: jobs,
                    options: options
                )
                if jsonOutput { printJSON(batch) } else if !quiet { printBatchOperationReport(batch) }
                return batch.failedCount > 0 ? 1 : 0
            } catch {
                emitError(error.localizedDescription, jsonOutput: jsonOutput)
                return 1
            }
        }
    }

    // MARK: - 5. inspect & formats

    private static func runInspect(_ args: [String]) -> Int32 {
        var inputs: [String] = []
        var jsonOutput = false

        for arg in args {
            switch arg {
            case "-h", "--help":
                printInspectHelp()
                return 0
            case "--json":
                jsonOutput = true
            default:
                if arg.hasPrefix("-") {
                    writeStderr(L("错误：未知选项 '{0}'。\n", arg))
                    return 2
                }
                inputs.append(arg)
            }
        }

        guard !inputs.isEmpty else {
            writeStderr(L("错误：请指定要检查的图片路径。\n"))
            return 2
        }

        let service = ImageProcessingService()
        var reports: [ImageInspectReport] = []
        var hadError = false

        for path in inputs {
            do {
                reports.append(try service.inspectFile(at: path))
            } catch {
                hadError = true
                writeStderr(L("检查失败 ({0})：{1}\n", path, error.localizedDescription))
            }
        }

        if jsonOutput {
            if inputs.count == 1, let single = reports.first { printJSON(single) } else { printJSON(reports) }
        } else {
            for (idx, r) in reports.enumerated() {
                if idx > 0 { print("") }
                printInspectReport(r)
            }
        }
        return hadError ? 1 : 0
    }

    private static func runFormats(_ args: [String]) -> Int32 {
        let jsonOutput = args.contains("--json")
        if args.contains("-h") || args.contains("--help") {
            print(L("用法：cobaltype formats [--json]"))
            return 0
        }

        struct FormatEntry: Encodable {
            let id: String
            let name: String
            let ext: String
            let supportsAlpha: Bool
            let supportsCompression: Bool
        }
        struct FormatsSummary: Encodable {
            let inputFormats: [String]
            let outputFormats: [FormatEntry]
        }

        let summary = FormatsSummary(
            inputFormats: ["jpeg", "png", "heic", "avif", "webp", "tiff", "bmp", "gif", "raw"],
            outputFormats: ImageFormat.convertibleOutputFormats.map {
                FormatEntry(
                    id: $0.rawValue,
                    name: $0.displayName,
                    ext: $0.fileExtension,
                    supportsAlpha: $0.supportsAlpha,
                    supportsCompression: $0.canCompressNatively
                )
            }
        )

        if jsonOutput {
            printJSON(summary)
        } else {
            print("\(bold(L("支持输入格式")))：JPEG, PNG, HEIC, AVIF, WebP, TIFF, BMP, GIF, RAW (DNG/CR2/CR3/NEF/ARW)")
            print("\(bold(L("支持输出格式")))：")
            for f in summary.outputFormats {
                let alphaStr = f.supportsAlpha ? L("支持透明") : L("不透明")
                let compStr = f.supportsCompression ? L("支持压缩 + 转换") : L("支持格式转换")
                print("  • \(cyan(f.name.padding(toLength: 5, withPad: " ", startingAt: 0))) (.\(f.ext))  —  \(alphaStr) · \(compStr)")
            }
        }
        return 0
    }

    // MARK: - Helpers

    internal static func splitFlag(_ arg: String) -> (flag: String, inlineValue: String?) {
        guard arg.hasPrefix("--"), let eq = arg.firstIndex(of: "=") else {
            return (arg, nil)
        }
        return (String(arg[..<eq]), String(arg[arg.index(after: eq)...]))
    }

    private static func parseQuality(_ raw: String) -> Double? {
        guard let v = Double(raw), v > 0 else { return nil }
        if v <= 1.0 { return max(0.05, min(1.0, v)) }
        if v <= 100.0 { return max(0.05, min(1.0, v / 100.0)) }
        return nil
    }

    private static func parseOptionalOutputFormat(_ raw: String?) throws -> ImageFormat? {
        guard let raw, !raw.isEmpty else { return nil }
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower == "original" || lower == "keep" || lower == "same" { return nil }
        return try ImageProcessingService.parseOutputFormat(lower)
    }

    private static func isSingleFileInput(_ inputs: [String]) -> Bool {
        guard inputs.count == 1 else { return false }
        let path = (inputs[0] as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && !isDir.boolValue
    }

    internal static func nextValue(_ args: [String], index: inout Int, flag: String) -> String? {
        guard index + 1 < args.count else {
            writeStderr(L("错误：选项 '{0}' 缺少参数值。\n", flag))
            return nil
        }
        index += 1
        return args[index]
    }

    private static func emitError(_ message: String, jsonOutput: Bool) {
        if jsonOutput {
            printJSON(["error": message])
        } else {
            writeStderr(L("失败：{0}\n", message))
        }
    }

    internal static func writeStderr(_ text: String) {
        FileHandle.standardError.write(Data(text.utf8))
    }

    // MARK: - Terminal Formatting

    private static var useColor: Bool {
        isatty(STDOUT_FILENO) != 0 && ProcessInfo.processInfo.environment["NO_COLOR"] == nil
    }

    private static func bold(_ s: String) -> String { useColor ? "\u{1B}[1m\(s)\u{1B}[0m" : s }
    private static func green(_ s: String) -> String { useColor ? "\u{1B}[32m\(s)\u{1B}[0m" : s }
    private static func yellow(_ s: String) -> String { useColor ? "\u{1B}[33m\(s)\u{1B}[0m" : s }
    private static func red(_ s: String) -> String { useColor ? "\u{1B}[31m\(s)\u{1B}[0m" : s }
    private static func cyan(_ s: String) -> String { useColor ? "\u{1B}[36m\(s)\u{1B}[0m" : s }
    private static func dim(_ s: String) -> String { useColor ? "\u{1B}[2m\(s)\u{1B}[0m" : s }

    private static func printSingleCompressionReport(_ r: FileCompressionReport) {
        let statusIcon = r.reachedTarget ? green("✔") : yellow("⚠")
        let savingsStr = r.savingsPercent > 0 ? green(String(format: "-%.1f%%", r.savingsPercent)) : dim("0%")
        let fidelityStr = r.isPixelLossless
            ? green(r.fidelityLabel)
            : cyan("\(r.fidelityLabel) (SSIM \(String(format: "%.2f%%", r.ssim * 100)))")

        print("\(statusIcon) \(bold(URL(fileURLWithPath: r.outputPath).lastPathComponent))")
        print(L("  体积：{0} → {1} ({2})", r.originalSizeFormatted, bold(r.compressedSizeFormatted), savingsStr))
        print(L("  保真：{0}  ·  {1}", fidelityStr, r.strategy))
        print(L("  规格：{0}×{1} · {2}  ·  耗时 {3} ms", r.outputWidth, r.outputHeight, r.outputFormat.uppercased(), r.elapsedMs))
        print(L("  路径：{0}", dim(r.outputPath)))
        if let note = r.note {
            print(L("  提示：{0}", yellow(note)))
        }
    }

    private static func printBatchCompressionReport(_ b: BatchCompressionReport) {
        for r in b.results {
            let icon = r.reachedTarget ? green("✔") : yellow("⚠")
            let name = URL(fileURLWithPath: r.inputPath).lastPathComponent
            let savings = r.savingsPercent > 0 ? green(String(format: "-%.1f%%", r.savingsPercent)) : dim("0%")
            let tag = r.isPixelLossless ? green(L("无损")) : cyan(String(format: "SSIM %.1f%%", r.ssim * 100))
            print("\(icon) \(name)  \(r.originalSizeFormatted) → \(bold(r.compressedSizeFormatted)) (\(savings))  [\(tag)]")
        }
        for f in b.failures {
            print("\(red("✘")) \(URL(fileURLWithPath: f.inputPath).lastPathComponent)  \(red(f.error))")
        }
        print("")
        let totalSavings = b.totalSavingsPercent > 0 ? green(String(format: "-%.1f%%", b.totalSavingsPercent)) : dim("0%")
        print(L("{0}：成功 {1}/{2}  ·  总计 {3} → {4} ({5})  ·  {6} ms", bold(L("批量完成")), b.succeededCount, b.totalFiles, b.totalOriginalFormatted, bold(b.totalCompressedFormatted), totalSavings, b.elapsedMs))
    }

    private static func printSingleOperationReport(_ r: OperationFileReport) {
        print("\(green("✔")) \(bold(URL(fileURLWithPath: r.outputPath).lastPathComponent))")
        print(L("  操作：{0}", cyan(r.summary)))
        print(L("  尺寸：{0}×{1} → {2} · {3}", r.originalWidth, r.originalHeight, bold("\(r.outputWidth)×\(r.outputHeight)"), r.outputFormat.uppercased()))
        print(L("  体积：{0} → {1}  ·  耗时 {2} ms", r.originalSizeFormatted, bold(r.outputSizeFormatted), r.elapsedMs))
        print(L("  路径：{0}", dim(r.outputPath)))
    }

    private static func printBatchOperationReport(_ b: BatchOperationReport) {
        for r in b.results {
            let name = URL(fileURLWithPath: r.inputPath).lastPathComponent
            print("\(green("✔")) \(name)  \(r.originalWidth)×\(r.originalHeight) → \(bold("\(r.outputWidth)×\(r.outputHeight)"))  \(r.originalSizeFormatted) → \(r.outputSizeFormatted)  [\(cyan(r.outputFormat.uppercased()))]")
        }
        for f in b.failures {
            print("\(red("✘")) \(URL(fileURLWithPath: f.inputPath).lastPathComponent)  \(red(f.error))")
        }
        print("")
        print(L("{0}（{1}）：成功 {2}/{3}  ·  总计 {4} → {5}  ·  {6} ms", bold(L("批量完成")), b.operation, b.succeededCount, b.totalFiles, b.totalOriginalFormatted, bold(b.totalOutputFormatted), b.elapsedMs))
    }

    private static func printInspectReport(_ r: ImageInspectReport) {
        print("\(bold(URL(fileURLWithPath: r.path).lastPathComponent))  \(dim(r.path))")
        print(L("  格式：{0}    体积：{1} ({2} bytes)", r.format.uppercased(), r.formattedSize, r.byteCount))
        print(L("  尺寸：{0} × {1}    方向：EXIF {2}", r.width, r.height, r.orientation))
        let alphaDesc = r.hasEffectiveAlpha
            ? L("含有效透明像素")
            : (r.hasAlphaChannel ? L("含透明通道但全不透明（可无损移除）") : L("无透明通道"))
        print(L("  通道：{0}", alphaDesc) + (r.isGrayscale ? L(" · 灰度图") : ""))
        if let colors = r.exactPaletteColors {
            print(L("  色彩：精确 {0} 色（支持 100% 无损索引 PNG）", colors))
        }
        if let profile = r.colorProfile {
            print(L("  色域：{0}    元信息：{1}", profile, r.hasMetadata ? L("含 EXIF/TIFF 等元信息") : L("无冗余元信息")))
        }
    }

    internal static func printJSON<T: Encodable>(_ value: T) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        if let data = try? encoder.encode(value), let str = String(data: data, encoding: .utf8) {
            print(str)
        }
    }

    // MARK: - Help Screens

    private static func printMainHelp() {
        print("""
        \(bold("Cobaltype")) v\(version) — \(L("macOS 原生视觉资产工作站（GUI / CLI / MCP 三端一体）"))

        \(bold(L("用法")))
          cobaltype [--lang <code>] <command> [options]

          --lang <code>   \(L("指定显示语言 (zh-Hans, zh-Hant, en, ja)"))

        \(bold(L("基础图像处理")))
          compress  (c)   \(L("按目标体积尽力无损压缩，或执行 100% 纯无损优化"))
          resize    (r)   \(L("Lanczos 高质量尺寸调整（指定宽高 / 百分比 / 最长边 / 适应或裁切填满）"))
          convert   (cv)  \(L("格式转换（PNG / JPEG / HEIC / AVIF / TIFF / BMP，支持透明底色填充）"))
          transform (t)   \(L("精确旋转（90/180/270°）、水平/垂直翻转与像素/比例裁剪（别名：crop）"))
          inspect   (i)   \(L("查看图片格式、体积、尺寸、位深、广色域/HDR、C2PA 与隐私元数据"))
          formats         \(L("列出当前 macOS 原生支持的输入与输出图片格式与系统能力"))

        \(bold(L("视觉资产工作站 (v2.0)")))
          redact          \(L("本地 Vision OCR / 人脸 / 条码 / 凭证隐私扫描与不可逆脱敏 + 二次复核"))
          cutout          \(L("Apple 原生 Vision 前景实例智能抠图、蒙版提取与背景替换"))
          studio          \(L("杂志风视觉资产精装（自适应画布 / 窗口框 / 标题排版 / JSON 模板）"))
          smart-crop      \(L("主体感知智能裁剪（人脸/前景/显著性/文字 + 极端比例防截断保护）"))
          pack            \(L("小红书 / 公众号 / X / GitHub / OG 多规格并行导出 & macOS AppIcon.icns"))
          optimize        \(L("多目标硬/软约束优化器（Pareto 前沿 / 冲突诊断 / --content-aware）"))
          quality         \(L("Quality Lab 图像质量对比审核（SSIM/PSNR/MSE/热力图/边缘/OCR 保留率）"))
          forensics       \(L("AI 来源审核与内容凭证验证（EXIF/SD/ComfyUI + 官方 c2pa-rs + 水印 + vDSP）"))
          frames          \(L("动态图（GIF/APNG/WebP）逐帧检查、原分辨率提取、Contact Sheet 与重编码"))
          run             \(L("内存级 Recipe 流水线引擎（单图/批量执行、--dry-run、--validate）"))
          mcp             \(L("以 stdio JSON-RPC 2.0 模式启动 MCP Server（18 个任务型工具）"))
          version         \(L("显示版本号"))
          help [command]  \(L("查看详细帮助"))

        \(bold(L("常用示例")))
          cobaltype compress photo.jpg -t 500KB
          cobaltype resize banner.png --width 1920 --no-upscale
          cobaltype convert icon.png --to heic --quality 0.90
          cobaltype transform photo.jpg --rotate 90 --aspect 1:1
          cobaltype inspect hero.png --json
          cobaltype mcp
        """)
    }

    private static func printCompressHelp() {
        print("""
        \(bold(L("用法"))) cobaltype compress <input...> [options]

          -t, --target <size>     \(L("目标文件大小，如 500KB、1.5MB（省略则执行 100% 纯无损优化）"))
              --lossless          \(L("仅执行严格 100% 像素无损优化"))
          -f, --format <fmt>      \(L("输出格式策略：original（默认）| auto | jpeg | png | heic | avif"))
          -o, --output <path>     \(L("单张图片输出路径"))
          -d, --out-dir <dir>     \(L("输出目录（适合批量处理）"))
              --suffix <text>     \(L("文件名后缀（默认 _compressed）"))
              --in-place          \(L("原子覆盖原文件"))
              --no-resize         \(L("禁止智能缩放分辨率"))
              --keep-metadata     \(L("保留完整 EXIF/XMP 元信息"))
              --max-edge <px>     \(L("可选限制最长边像素"))
          -r, --recursive         \(L("目录递归扫描"))
          -j, --jobs <n>          \(L("并发线程数"))
              --strict-target     \(L("未达目标体积时返回退出码 3"))
              --json              \(L("输出结构化 JSON"))
          -q, --quiet             \(L("静默模式"))
        """)
    }

    private static func printResizeHelp() {
        print("""
        \(bold(L("用法"))) cobaltype resize <input...> [options]

          -w, --width <px>        \(L("目标宽度（单设宽度时自动保持纵横比）"))
          -H, --height <px>       \(L("目标高度（单设高度时自动保持纵横比）"))
          -s, --scale <factor>    \(L("缩放比例，如 0.5 或 50%、2.0 或 200%"))
              --max-edge <px>     \(L("限制最长边像素"))
              --fit <mode>        \(L("同时指定宽高时的适应方式：fit（默认等比适应）| fill（裁切填满）| stretch（拉伸）"))
              --no-upscale        \(L("原图小于目标尺寸时不放大"))
          -f, --format <fmt>      \(L("可选输出格式：original | jpeg | png | heic | avif | tiff | bmp"))
              --quality <0..1>    \(L("有损格式品质（默认 0.92，也支持 1~100）"))
          -o, --output <path>     \(L("单张输出路径"))
          -d, --out-dir <dir>     \(L("批量输出目录"))
              --suffix <text>     \(L("文件名后缀（默认 _resized）"))
              --in-place          \(L("原子覆盖原文件"))
              --keep-metadata     \(L("保留 EXIF/XMP"))
          -r, --recursive         \(L("目录递归扫描"))
          -j, --jobs <n>          \(L("并发数"))
              --json / -q         \(L("JSON 输出 / 静默模式"))
        """)
    }

    private static func printConvertHelp() {
        print("""
        \(bold(L("用法"))) cobaltype convert <input...> --to <format> [options]

              --to <fmt>          \(L("目标格式（必填）：jpeg | png | heic | avif | tiff | bmp"))
              --quality <0..1>    \(L("有损格式品质（默认 0.90，支持 0.05~1.0 或 5~100）"))
              --bg <#RRGGBB>      \(L("透明图转 JPEG/BMP 时的填充背景色（默认 #FFFFFF）"))
          -o, --output <path>     \(L("单张输出路径"))
          -d, --out-dir <dir>     \(L("批量输出目录"))
              --suffix <text>     \(L("文件名后缀（默认空，跨格式时自动改为新扩展名）"))
              --in-place          \(L("原地输出"))
              --keep-metadata     \(L("保留 EXIF/XMP"))
          -r, --recursive         \(L("目录递归扫描"))
          -j, --jobs <n>          \(L("并发数"))
              --json / -q         \(L("JSON 输出 / 静默模式"))
        """)
    }

    private static func printTransformHelp() {
        print("""
        \(bold(L("用法"))) cobaltype transform <input...> [options]   (cobaltype crop)
        \(L("执行顺序固定为：旋转 → 翻转 → 裁剪（裁剪坐标基于旋转翻转后的左上角像素坐标系）"))

              --rotate <deg>      \(L("顺时针旋转角度：0 | 90 | 180 | 270"))
              --flip-h            \(L("水平翻转（左右镜像）"))
              --flip-v            \(L("垂直翻转（上下镜像）"))
              --crop <x,y,w,h>    \(L("精确像素裁剪区域（如 100,50,800,600）"))
              --aspect <w:h>      \(L("居中按比例裁剪（如 1:1、16:9、4:3、3:2、9:16）"))
          -f, --format <fmt>      \(L("可选输出格式：original | jpeg | png | heic | avif | tiff | bmp"))
              --quality <0..1>    \(L("有损格式品质（默认 0.92）"))
          -o, --output <path>     \(L("单张输出路径"))
          -d, --out-dir <dir>     \(L("批量输出目录"))
              --suffix <text>     \(L("文件名后缀（默认 _edited）"))
              --in-place          \(L("原子覆盖原文件"))
              --keep-metadata     \(L("保留 EXIF/XMP"))
          -r, --recursive         \(L("目录递归扫描"))
          -j, --jobs <n>          \(L("并发数"))
              --json / -q         \(L("JSON 输出 / 静默模式"))
        """)
    }

    private static func printInspectHelp() {
        print(L("用法：cobaltype inspect <input...> [--json]\n查看图片格式、体积、尺寸、EXIF 方向、透明通道、灰度状态与 ICC 色域。"))
    }

    private static func printMCPHelp() {
        print("""
        \(bold(L("用法"))) cobaltype mcp

        \(L("启动基于 stdio (JSON-RPC 2.0) 的 Model Context Protocol (MCP) 服务器。"))
        \(L("暴露 18 个面向任务的视觉资产工具（涵盖基础处理、隐私脱敏、智能抠图、杂志风精装、"))
        \(L("智能裁剪、平台资产包、多目标约束优化、质量审核、C2PA 来源审核、动态帧检查与配方流水线）。"))
        """)
    }
}
