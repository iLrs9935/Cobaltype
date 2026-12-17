import Foundation
import CobaltypeCore

/// Standard Model Context Protocol (MCP) JSON-RPC 2.0 server exposing Cobaltype's native macOS image processing tools:
/// inspect, compress (single/batch), resize, convert, transform (crop/rotate/flip), batch_process, and format discovery.
public final class CobaltypeMCPServer: Sendable {
    public static let serverName = "cobaltype-mcp"
    public static let serverVersion = "2.1.0"
    public static let supportedProtocolVersions = ["2025-03-26", "2024-11-05"]

    private let service = ImageProcessingService()

    public init() {}

    // MARK: - Stdio Runner

    public func runStdio() async {
        setbuf(stdout, nil)

        var buffer = Data()
        let stdinHandle = FileHandle.standardInput

        while true {
            let chunk: Data
            do {
                guard let read = try stdinHandle.read(upToCount: 65_536), !read.isEmpty else {
                    break
                }
                chunk = read
            } catch {
                break
            }

            buffer.append(chunk)

            while let messageData = extractNextMessage(from: &buffer) {
                if let responseData = await handleRawMessage(messageData) {
                    writeStdioResponse(responseData)
                }
            }
        }
    }

    public func handleRawMessage(_ data: Data) async -> Data? {
        let parsed: JSONValue
        do {
            parsed = try JSONDecoder().decode(JSONValue.self, from: data)
        } catch {
            return makeErrorResponse(id: .null, code: -32700, message: "Parse error: \(error.localizedDescription)")
        }

        if case .array(let batch) = parsed {
            guard !batch.isEmpty else {
                return makeErrorResponse(id: .null, code: -32600, message: "Invalid Request: empty batch")
            }
            var responses: [JSONValue] = []
            for item in batch {
                if let resp = await handleRequestObject(item) {
                    responses.append(resp)
                }
            }
            guard !responses.isEmpty else { return nil }
            return try? JSONValue.array(responses).toCompactData()
        }

        guard let responseValue = await handleRequestObject(parsed) else {
            return nil
        }
        return try? responseValue.toCompactData()
    }

    // MARK: - JSON-RPC Dispatch

    private func handleRequestObject(_ message: JSONValue) async -> JSONValue? {
        guard case .object(let dict) = message else {
            return makeErrorValue(id: .null, code: -32600, message: "Invalid Request: expected JSON object")
        }

        let id = dict["id"]
        guard let method = dict["method"]?.stringValue else {
            if dict["result"] != nil || dict["error"] != nil {
                return nil
            }
            return makeErrorValue(id: id ?? .null, code: -32600, message: "Invalid Request: missing 'method'")
        }

        let params = dict["params"]?.objectValue ?? [:]
        guard let requestID = id else {
            return nil // JSON-RPC notifications must not emit a response
        }

        switch method {
        case "initialize":
            let requestedVersion = params["protocolVersion"]?.stringValue
            let negotiatedVersion: String
            if let req = requestedVersion, Self.supportedProtocolVersions.contains(req) {
                negotiatedVersion = req
            } else {
                negotiatedVersion = Self.supportedProtocolVersions[0]
            }

            let result: JSONValue = .object([
                "protocolVersion": .string(negotiatedVersion),
                "capabilities": .object([
                    "tools": .object([
                        "listChanged": .bool(false)
                    ])
                ]),
                "serverInfo": .object([
                    "name": .string(Self.serverName),
                    "version": .string(Self.serverVersion)
                ]),
                "instructions": .string(
                    "Cobaltype 2.0 is a native macOS local-first visual asset workstation MCP server. " +
                    "Core tools: `inspect_image`, `compress_image`, `compress_batch`, `resize_image`, `convert_image`, `transform_image`, `batch_process`, `list_supported_formats`. " +
                    "Workstation tools: `redact_image` (local Vision OCR/face/barcode/credential privacy redaction + verification), " +
                    "`cutout_subject` (macOS 14+ Vision foreground instance cutout & background compositing), " +
                    "`render_studio_asset` (Editorial Blue & White magazine framing & templates), " +
                    "`smart_crop_image` (subject-aware crop with safe extreme-aspect fallbacks), " +
                    "`export_platform_pack` (multi-spec social/OG/macOS AppIcon.icns packs), " +
                    "`optimize_image` (multi-objective constraint solver + Pareto + content-aware compression), " +
                    "`audit_quality` (Quality Lab SSIM/PSNR/MSE/heatmap/edge/OCR audits), " +
                    "`audit_provenance` (AIGC declarations + metadata + official c2pa-rs verification + OCR + vDSP + manual SynthID link), " +
                    "`inspect_or_extract_animation` (GIF/APNG/WebP frames, Contact Sheet & animation editing), " +
                    "and `run_pipeline` (in-memory multi-step Recipe Engine)."
                )
            ])
            return makeSuccessValue(id: requestID, result: result)

        case "ping":
            return makeSuccessValue(id: requestID, result: .object([:]))

        case "tools/list":
            return makeSuccessValue(id: requestID, result: .object([
                "tools": .array(toolDefinitions())
            ]))

        case "tools/call":
            guard let toolName = params["name"]?.stringValue else {
                return makeErrorValue(id: requestID, code: -32602, message: "Invalid params: missing tool 'name'")
            }
            let arguments = params["arguments"]?.objectValue ?? [:]
            return await executeToolCall(id: requestID, name: toolName, arguments: arguments)

        default:
            return makeErrorValue(id: requestID, code: -32601, message: "Method not found: \(method)")
        }
    }

    // MARK: - Tool Schemas

    private func toolDefinitions() -> [JSONValue] {
        [
            .object([
                "name": .string("inspect_image"),
                "description": .string(
                    "Inspect an image file on disk and return its format, file size, pixel dimensions, " +
                    "EXIF orientation, effective transparency, grayscale status, exact palette eligibility (<=256 colors), " +
                    "color profile, and metadata presence."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "path": .object([
                            "type": .string("string"),
                            "description": .string("Absolute or relative path to the image file to inspect.")
                        ])
                    ]),
                    "required": .array([.string("path")])
                ]),
                "annotations": .object([
                    "readOnlyHint": .bool(true),
                    "destructiveHint": .bool(false),
                    "idempotentHint": .bool(true),
                    "openWorldHint": .bool(false)
                ])
            ]),

            .object([
                "name": .string("compress_image"),
                "description": .string(
                    "Compress a single image using Cobaltype's multi-stage best-effort lossless engine. " +
                    "Stage 1 tries 100% pixel-lossless optimization; Stage 2 binary-searches maximum visual quality " +
                    "(JPEG/HEIC/AVIF) or RGBA palette quantization (PNG); Stage 3 optionally applies Lanczos smart downscaling " +
                    "only when full resolution would visibly degrade. Returns exact bytes, savings %, SSIM, PSNR, and strategy."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string"), "description": .string("Path to the source image file.")]),
                        "output_path": .object(["type": .string("string"), "description": .string("Optional output path. Defaults to '<stem>_compressed.<ext>'.")]),
                        "target_size": .object(["type": .string("string"), "description": .string("Human-readable target size, e.g. '500KB', '1.5MB'. If omitted with target_bytes, runs 100% lossless optimization.")]),
                        "target_bytes": .object(["type": .string("integer"), "description": .string("Exact target size in bytes (alternative to target_size).")]),
                        "mode": .object(["type": .string("string"), "enum": .array([.string("target_size"), .string("lossless")]), "description": .string("Compression mode.")]),
                        "format": .object(["type": .string("string"), "enum": .array([.string("original"), .string("auto"), .string("jpeg"), .string("png"), .string("heic"), .string("avif")]), "description": .string("Output format policy. Default: 'original'.")]),
                        "allow_resizing": .object(["type": .string("boolean"), "description": .string("Allow smart Lanczos downscaling when full resolution cannot keep crisp quality. Default: true.")]),
                        "strip_metadata": .object(["type": .string("boolean"), "description": .string("Strip non-essential EXIF/XMP metadata while keeping ICC color profile and orientation. Default: true.")]),
                        "max_long_edge": .object(["type": .string("integer"), "description": .string("Optional upper bound on longest edge in pixels.")]),
                        "in_place": .object(["type": .string("boolean"), "description": .string("Atomically overwrite source file when output_path is omitted. Default: false.")])
                    ]),
                    "required": .array([.string("input_path")])
                ]),
                "annotations": .object([
                    "readOnlyHint": .bool(false),
                    "destructiveHint": .bool(false),
                    "idempotentHint": .bool(true),
                    "openWorldHint": .bool(false)
                ])
            ]),

            .object([
                "name": .string("compress_batch"),
                "description": .string(
                    "Batch-compress multiple image files or directories in parallel using the best-effort lossless compression engine."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_paths": .object(["type": .string("array"), "items": .object(["type": .string("string")]), "description": .string("List of image files or directories.")]),
                        "output_dir": .object(["type": .string("string"), "description": .string("Optional destination directory.")]),
                        "suffix": .object(["type": .string("string"), "description": .string("Filename suffix when not overwriting in place. Default: '_compressed'.")]),
                        "recursive": .object(["type": .string("boolean"), "description": .string("Recursively scan directories. Default: false.")]),
                        "target_size": .object(["type": .string("string"), "description": .string("Target size per image, e.g. '500KB', '1MB'.")]),
                        "target_bytes": .object(["type": .string("integer"), "description": .string("Exact target size in bytes per image.")]),
                        "mode": .object(["type": .string("string"), "enum": .array([.string("target_size"), .string("lossless")])]),
                        "format": .object(["type": .string("string"), "enum": .array([.string("original"), .string("auto"), .string("jpeg"), .string("png"), .string("heic"), .string("avif")])]),
                        "allow_resizing": .object(["type": .string("boolean")]),
                        "strip_metadata": .object(["type": .string("boolean")]),
                        "max_long_edge": .object(["type": .string("integer")]),
                        "in_place": .object(["type": .string("boolean")]),
                        "max_concurrency": .object(["type": .string("integer")])
                    ]),
                    "required": .array([.string("input_paths")])
                ]),
                "annotations": .object([
                    "readOnlyHint": .bool(false),
                    "destructiveHint": .bool(false),
                    "idempotentHint": .bool(true),
                    "openWorldHint": .bool(false)
                ])
            ]),

            .object([
                "name": .string("resize_image"),
                "description": .string(
                    "Resize an image using Apple Accelerate (vImage) Lanczos high-quality resampling with alpha-safe premultiplication. " +
                    "Specify either `scale` (e.g. 0.5 for 50%), `max_long_edge` (e.g. 1920), or `width`/`height` with `fit` ('fit', 'fill', or 'stretch')."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string"), "description": .string("Path to the source image.")]),
                        "output_path": .object(["type": .string("string"), "description": .string("Optional output file path. Defaults to '<stem>_resized.<ext>'.")]),
                        "width": .object(["type": .string("integer"), "description": .string("Target width in pixels (can be combined with height or used alone to preserve aspect ratio).")]),
                        "height": .object(["type": .string("integer"), "description": .string("Target height in pixels.")]),
                        "scale": .object(["type": .string("number"), "description": .string("Scale multiplier, e.g. 0.5 for 50% or 2.0 for 200%.")]),
                        "max_long_edge": .object(["type": .string("integer"), "description": .string("Clamp the longest edge to this pixel length, preserving aspect ratio.")]),
                        "fit": .object(["type": .string("string"), "enum": .array([.string("fit"), .string("fill"), .string("stretch")]), "description": .string("How width & height interact when both are provided: 'fit' (proportional inside), 'fill' (proportional cover + center crop), 'stretch' (exact). Default: 'fit'.")]),
                        "prevent_upscaling": .object(["type": .string("boolean"), "description": .string("Do not enlarge images already smaller than target dimensions. Default: false.")]),
                        "format": .object(["type": .string("string"), "enum": .array([.string("original"), .string("jpeg"), .string("png"), .string("heic"), .string("avif"), .string("tiff"), .string("bmp")]), "description": .string("Optional output format override. Default: 'original'.")]),
                        "quality": .object(["type": .string("number"), "description": .string("Lossy encoding quality (0.05 to 1.0) for JPEG/HEIC/AVIF. Default: 0.92.")]),
                        "strip_metadata": .object(["type": .string("boolean"), "description": .string("Strip non-essential EXIF/XMP metadata while keeping ICC color profile. Default: true.")]),
                        "in_place": .object(["type": .string("boolean"), "description": .string("Overwrite input file atomically when output_path is omitted. Default: false.")])
                    ]),
                    "required": .array([.string("input_path")])
                ]),
                "annotations": .object([
                    "readOnlyHint": .bool(false),
                    "destructiveHint": .bool(false),
                    "idempotentHint": .bool(true),
                    "openWorldHint": .bool(false)
                ])
            ]),

            .object([
                "name": .string("convert_image"),
                "description": .string(
                    "Convert an image to another native format (PNG, JPEG, HEIC, AVIF, TIFF, or BMP) while preserving ICC color profile. " +
                    "Supports configurable background fill color when flattening transparency into opaque formats (JPEG/BMP), " +
                    "zlib-9 lossless optimization for PNG, and quality control for lossy formats."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string"), "description": .string("Path to the source image (supports PNG, JPEG, HEIC, AVIF, WebP, TIFF, BMP, GIF, RAW).")]),
                        "target_format": .object(["type": .string("string"), "enum": .array([.string("jpeg"), .string("png"), .string("heic"), .string("avif"), .string("tiff"), .string("bmp")]), "description": .string("Target output format.")]),
                        "output_path": .object(["type": .string("string"), "description": .string("Optional output path. Defaults to '<stem>.<newExt>' next to source file.")]),
                        "quality": .object(["type": .string("number"), "description": .string("Encoding quality (0.05 to 1.0) for JPEG/HEIC/AVIF. Default: 0.90.")]),
                        "background_color": .object(["type": .string("string"), "description": .string("Hex RGB background color used when flattening alpha for JPEG/BMP (e.g. '#FFFFFF', '#000000'). Default: '#FFFFFF'.")]),
                        "strip_metadata": .object(["type": .string("boolean"), "description": .string("Strip non-essential metadata while keeping ICC color profile. Default: true.")]),
                        "in_place": .object(["type": .string("boolean"), "description": .string("Write to same path (or sibling with new extension). Default: false.")])
                    ]),
                    "required": .array([.string("input_path"), .string("target_format")])
                ]),
                "annotations": .object([
                    "readOnlyHint": .bool(false),
                    "destructiveHint": .bool(false),
                    "idempotentHint": .bool(true),
                    "openWorldHint": .bool(false)
                ])
            ]),

            .object([
                "name": .string("transform_image"),
                "description": .string(
                    "Rotate (exact lossless-pixel 90/180/270 deg), flip horizontally/vertically, and/or crop an image. " +
                    "Operations always execute in order: Rotate -> Flip -> Crop (in post-rotate/post-flip top-left pixel coordinates)."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string"), "description": .string("Path to the source image.")]),
                        "output_path": .object(["type": .string("string"), "description": .string("Optional output file path. Defaults to '<stem>_edited.<ext>'.")]),
                        "rotate": .object(["type": .string("integer"), "enum": .array([.int(0), .int(90), .int(180), .int(270)]), "description": .string("Clockwise rotation angle in degrees: 0, 90, 180, or 270. Default: 0.")]),
                        "flip_horizontal": .object(["type": .string("boolean"), "description": .string("Flip horizontally (mirror left-right). Default: false.")]),
                        "flip_vertical": .object(["type": .string("boolean"), "description": .string("Flip vertically (mirror top-bottom). Default: false.")]),
                        "crop": .object([
                            "type": .string("object"),
                            "description": .string("Explicit top-left pixel crop rectangle in post-rotate/post-flip coordinates."),
                            "properties": .object([
                                "x": .object(["type": .string("integer")]),
                                "y": .object(["type": .string("integer")]),
                                "width": .object(["type": .string("integer")]),
                                "height": .object(["type": .string("integer")])
                            ]),
                            "required": .array([.string("x"), .string("y"), .string("width"), .string("height")])
                        ]),
                        "aspect_ratio": .object(["type": .string("string"), "description": .string("Centered aspect-ratio crop (used when `crop` is omitted), e.g. '1:1', '16:9', '4:3', '3:2', '9:16'.")]),
                        "format": .object(["type": .string("string"), "enum": .array([.string("original"), .string("jpeg"), .string("png"), .string("heic"), .string("avif"), .string("tiff"), .string("bmp")]), "description": .string("Optional output format override. Default: 'original'.")]),
                        "quality": .object(["type": .string("number"), "description": .string("Lossy encoding quality (0.05 to 1.0) for JPEG/HEIC/AVIF. Default: 0.92.")]),
                        "strip_metadata": .object(["type": .string("boolean"), "description": .string("Strip non-essential metadata while keeping ICC profile. Default: true.")]),
                        "in_place": .object(["type": .string("boolean"), "description": .string("Overwrite input file atomically when output_path is omitted. Default: false.")])
                    ]),
                    "required": .array([.string("input_path")])
                ]),
                "annotations": .object([
                    "readOnlyHint": .bool(false),
                    "destructiveHint": .bool(false),
                    "idempotentHint": .bool(true),
                    "openWorldHint": .bool(false)
                ])
            ]),

            .object([
                "name": .string("batch_process"),
                "description": .string(
                    "Run `resize`, `convert`, or `transform` (rotate/flip/crop) in parallel across multiple image files or directories."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "operation": .object(["type": .string("string"), "enum": .array([.string("resize"), .string("convert"), .string("transform")]), "description": .string("Batch operation to execute.")]),
                        "input_paths": .object(["type": .string("array"), "items": .object(["type": .string("string")]), "description": .string("Image file paths or directory paths.")]),
                        "output_dir": .object(["type": .string("string"), "description": .string("Optional output directory.")]),
                        "suffix": .object(["type": .string("string"), "description": .string("Optional filename suffix (defaults: '_resized', '', '_edited').")]),
                        "recursive": .object(["type": .string("boolean"), "description": .string("Recursively scan directories. Default: false.")]),
                        "in_place": .object(["type": .string("boolean"), "description": .string("Overwrite source files atomically. Default: false.")]),
                        "max_concurrency": .object(["type": .string("integer"), "description": .string("Maximum parallel workers.")]),
                        "width": .object(["type": .string("integer")]),
                        "height": .object(["type": .string("integer")]),
                        "scale": .object(["type": .string("number")]),
                        "max_long_edge": .object(["type": .string("integer")]),
                        "fit": .object(["type": .string("string"), "enum": .array([.string("fit"), .string("fill"), .string("stretch")])]),
                        "prevent_upscaling": .object(["type": .string("boolean")]),
                        "target_format": .object(["type": .string("string"), "enum": .array([.string("jpeg"), .string("png"), .string("heic"), .string("avif"), .string("tiff"), .string("bmp")])]),
                        "format": .object(["type": .string("string"), "enum": .array([.string("original"), .string("jpeg"), .string("png"), .string("heic"), .string("avif"), .string("tiff"), .string("bmp")])]),
                        "background_color": .object(["type": .string("string")]),
                        "rotate": .object(["type": .string("integer"), "enum": .array([.int(0), .int(90), .int(180), .int(270)])]),
                        "flip_horizontal": .object(["type": .string("boolean")]),
                        "flip_vertical": .object(["type": .string("boolean")]),
                        "crop": .object([
                            "type": .string("object"),
                            "properties": .object([
                                "x": .object(["type": .string("integer")]),
                                "y": .object(["type": .string("integer")]),
                                "width": .object(["type": .string("integer")]),
                                "height": .object(["type": .string("integer")])
                            ])
                        ]),
                        "aspect_ratio": .object(["type": .string("string")]),
                        "quality": .object(["type": .string("number")]),
                        "strip_metadata": .object(["type": .string("boolean")])
                    ]),
                    "required": .array([.string("operation"), .string("input_paths")])
                ]),
                "annotations": .object([
                    "readOnlyHint": .bool(false),
                    "destructiveHint": .bool(false),
                    "idempotentHint": .bool(true),
                    "openWorldHint": .bool(false)
                ])
            ]),

            .object([
                "name": .string("list_supported_formats"),
                "description": .string(
                    "List all image input/output formats, supported operations, and native macOS engine capabilities."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([:])
                ]),
                "annotations": .object([
                    "readOnlyHint": .bool(true),
                    "destructiveHint": .bool(false),
                    "idempotentHint": .bool(true),
                    "openWorldHint": .bool(false)
                ])
            ])
        ] + workstationToolDefinitions()
    }

    // MARK: - Tool Execution

    private func executeToolCall(
        id: JSONValue,
        name: String,
        arguments: [String: JSONValue]
    ) async -> JSONValue {
        let svc = self.service

        switch name {
        case "inspect_image":
            guard let path = arguments["path"]?.stringValue, !path.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'path'.")
            }
            do {
                let report = try await CobaltypeBlockingExecutor.run {
                    try svc.inspectFile(at: path)
                }
                return makeToolSuccess(id: id, encodable: report)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "compress_image":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'input_path'.")
            }
            let outputPath = arguments["output_path"]?.stringValue
            let inPlace = arguments["in_place"]?.boolValue ?? false
            do {
                let options = try parseCompressionOptions(from: arguments)
                let report = try await CobaltypeBlockingExecutor.run {
                    try svc.compressFile(
                        inputPath: inputPath,
                        outputPath: outputPath,
                        outputDir: nil,
                        suffix: "_compressed",
                        inPlace: inPlace,
                        options: options
                    )
                }
                return makeToolSuccess(id: id, encodable: report)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "compress_batch":
            guard let inputPaths = parseNonEmptyPaths(arguments["input_paths"]) else {
                return makeToolError(id: id, message: "Missing required non-empty array argument 'input_paths'.")
            }
            let outputDir = arguments["output_dir"]?.stringValue
            let suffix = arguments["suffix"]?.stringValue ?? "_compressed"
            let recursive = arguments["recursive"]?.boolValue ?? false
            let inPlace = arguments["in_place"]?.boolValue ?? false
            let maxConcurrency = arguments["max_concurrency"]?.intValue ?? ProcessInfo.processInfo.activeProcessorCount
            do {
                let options = try parseCompressionOptions(from: arguments)
                let report = try await svc.compressBatch(
                    inputPaths: inputPaths,
                    outputDir: outputDir,
                    suffix: suffix,
                    recursive: recursive,
                    inPlace: inPlace,
                    maxConcurrency: maxConcurrency,
                    options: options
                )
                return makeToolSuccess(id: id, encodable: report)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "resize_image":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'input_path'.")
            }
            let outputPath = arguments["output_path"]?.stringValue
            let inPlace = arguments["in_place"]?.boolValue ?? false
            do {
                let options = try parseResizeOptions(from: arguments)
                let report = try await CobaltypeBlockingExecutor.run {
                    try svc.resizeFile(
                        inputPath: inputPath,
                        outputPath: outputPath,
                        outputDir: nil,
                        suffix: "_resized",
                        inPlace: inPlace,
                        options: options
                    )
                }
                return makeToolSuccess(id: id, encodable: report)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "convert_image":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'input_path'.")
            }
            let outputPath = arguments["output_path"]?.stringValue
            let inPlace = arguments["in_place"]?.boolValue ?? false
            do {
                let options = try parseConvertOptions(from: arguments)
                let report = try await CobaltypeBlockingExecutor.run {
                    try svc.convertFile(
                        inputPath: inputPath,
                        outputPath: outputPath,
                        outputDir: nil,
                        suffix: "",
                        inPlace: inPlace,
                        options: options
                    )
                }
                return makeToolSuccess(id: id, encodable: report)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "transform_image":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'input_path'.")
            }
            let outputPath = arguments["output_path"]?.stringValue
            let inPlace = arguments["in_place"]?.boolValue ?? false
            do {
                let options = try parseTransformOptions(from: arguments)
                let report = try await CobaltypeBlockingExecutor.run {
                    try svc.transformFile(
                        inputPath: inputPath,
                        outputPath: outputPath,
                        outputDir: nil,
                        suffix: "_edited",
                        inPlace: inPlace,
                        options: options
                    )
                }
                return makeToolSuccess(id: id, encodable: report)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "batch_process":
            guard let op = arguments["operation"]?.stringValue?.lowercased() else {
                return makeToolError(id: id, message: "Missing required argument 'operation' ('resize', 'convert', or 'transform').")
            }
            guard let inputPaths = parseNonEmptyPaths(arguments["input_paths"]) else {
                return makeToolError(id: id, message: "Missing required non-empty array argument 'input_paths'.")
            }
            let outputDir = arguments["output_dir"]?.stringValue
            let recursive = arguments["recursive"]?.boolValue ?? false
            let inPlace = arguments["in_place"]?.boolValue ?? false
            let maxConcurrency = arguments["max_concurrency"]?.intValue ?? ProcessInfo.processInfo.activeProcessorCount

            do {
                let report: BatchOperationReport
                switch op {
                case "resize":
                    let opts = try parseResizeOptions(from: arguments)
                    let suffix = arguments["suffix"]?.stringValue ?? "_resized"
                    report = try await svc.resizeBatch(
                        inputPaths: inputPaths,
                        outputDir: outputDir,
                        suffix: suffix,
                        recursive: recursive,
                        inPlace: inPlace,
                        maxConcurrency: maxConcurrency,
                        options: opts
                    )
                case "convert":
                    let opts = try parseConvertOptions(from: arguments)
                    let suffix = arguments["suffix"]?.stringValue ?? ""
                    report = try await svc.convertBatch(
                        inputPaths: inputPaths,
                        outputDir: outputDir,
                        suffix: suffix,
                        recursive: recursive,
                        inPlace: inPlace,
                        maxConcurrency: maxConcurrency,
                        options: opts
                    )
                case "transform":
                    let opts = try parseTransformOptions(from: arguments)
                    let suffix = arguments["suffix"]?.stringValue ?? "_edited"
                    report = try await svc.transformBatch(
                        inputPaths: inputPaths,
                        outputDir: outputDir,
                        suffix: suffix,
                        recursive: recursive,
                        inPlace: inPlace,
                        maxConcurrency: maxConcurrency,
                        options: opts
                    )
                default:
                    return makeToolError(id: id, message: "Unsupported batch operation '\(op)'. Use 'resize', 'convert', or 'transform'.")
                }
                return makeToolSuccess(id: id, encodable: report)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "list_supported_formats":
            let payload: JSONValue = .object([
                "supported_operations": .array([
                    "inspect", "compress", "resize", "convert", "transform (rotate/flip/crop)",
                    "redact", "cutout", "editorial_studio", "smart_crop", "platform_pack",
                    "app_icons", "optimize (pareto/content_aware)", "audit_quality",
                    "audit_provenance (c2pa/metadata/watermarks/vdsp)", "animation_frames", "recipe_pipeline"
                ].map(JSONValue.string)),
                "input_formats": .array(
                    ["jpeg", "png", "heic", "avif", "webp", "tiff", "bmp", "gif", "raw (dng/cr2/cr3/nef/arw)"].map(JSONValue.string)
                ),
                "compression_output_formats": .array(
                    ImageFormat.outputFormats.map { fmt in
                        .object([
                            "id": .string(fmt.rawValue),
                            "name": .string(fmt.displayName),
                            "extension": .string(fmt.fileExtension),
                            "supports_alpha": .bool(fmt.supportsAlpha),
                            "supports_lossy_quality_search": .bool(fmt.supportsLossyQuality)
                        ])
                    }
                ),
                "conversion_output_formats": .array(
                    ImageFormat.convertibleOutputFormats.map { fmt in
                        .object([
                            "id": .string(fmt.rawValue),
                            "name": .string(fmt.displayName),
                            "extension": .string(fmt.fileExtension),
                            "supports_alpha": .bool(fmt.supportsAlpha)
                        ])
                    }
                ),
                "engine_capabilities": .object([
                    "jpeg_zero_reencode_metadata_strip": .bool(true),
                    "png_lossless_zlib9_adaptive_filter": .bool(true),
                    "png_rgba_palette_quantization": .bool(true),
                    "hardware_accelerated_heic": .bool(true),
                    "native_avif_encoding": .bool(true),
                    "lanczos_vimage_resampling": .bool(true),
                    "exact_lossless_pixel_rotate_flip_crop": .bool(true),
                    "perceptual_ssim_psnr_metrics": .bool(true),
                    "vision_foreground_cutout_supported": .bool(SubjectCutoutEngine.isSupportedOnCurrentHost),
                    "vision_ocr_privacy_redact": .bool(true),
                    "c2pa_native_verification": .bool(true),
                    "c2pa_sdk_version": .string(C2PANativeVerifier.sdkVersion),
                    "synthid_local_detection": .bool(false),
                    "platform_preset_ids": .array(PlatformPresetCatalog.builtIn.presets.map { .string($0.id) }),
                    "builtin_recipe_ids": .array(Recipe.builtInTemplates.map { .string($0.id) })
                ])
            ])
            let text = (try? payload.toPrettyString()) ?? "{}"
            return makeSuccessValue(id: id, result: .object([
                "content": .array([
                    .object([
                        "type": .string("text"),
                        "text": .string(text)
                    ])
                ]),
                "isError": .bool(false)
            ]))

        default:
            if let handled = await executeWorkstationTool(id: id, name: name, arguments: arguments) {
                return handled
            }
            return makeErrorValue(id: id, code: -32602, message: "Unknown tool: \(name)")
        }
    }

    // MARK: - Argument Parsers

    private func parseNonEmptyPaths(_ value: JSONValue?) -> [String]? {
        guard let arr = value?.arrayValue else { return nil }
        let paths = arr.compactMap(\.stringValue).filter { !$0.isEmpty }
        return paths.isEmpty ? nil : paths
    }

    private func parseCompressionOptions(from args: [String: JSONValue]) throws -> CompressionOptions {
        var resolvedTargetBytes: Int?
        if let raw = args["target_bytes"] {
            guard let targetBytes = raw.intValue, targetBytes >= 512 else { throw CompressionError.invalidTargetSize }
            resolvedTargetBytes = targetBytes
        } else if let targetSizeStr = args["target_size"]?.stringValue, !targetSizeStr.isEmpty {
            resolvedTargetBytes = try ByteSizeParser.parse(targetSizeStr)
        }

        let mode: CompressionMode
        if let modeStr = args["mode"]?.stringValue?.lowercased() {
            switch modeStr {
            case "lossless", "lossless_only": mode = .losslessOnly
            case "target_size", "target": mode = .targetSize
            default: throw CompressionError.invalidTargetSize
            }
        } else {
            mode = (resolvedTargetBytes != nil) ? .targetSize : .losslessOnly
        }

        if mode == .losslessOnly && resolvedTargetBytes != nil { throw CompressionError.invalidTargetSize }
        if mode == .targetSize && resolvedTargetBytes == nil {
            throw ByteSizeParseError.invalidFormat("mode='target_size' requires 'target_size' or 'target_bytes'")
        }

        let formatPolicy: OutputFormatPolicy
        if let fmtStr = args["format"]?.stringValue, !fmtStr.isEmpty {
            formatPolicy = try ImageProcessingService.parseFormatPolicy(fmtStr)
        } else {
            formatPolicy = .keepOriginal
        }

        return CompressionOptions(
            mode: mode,
            targetBytes: resolvedTargetBytes ?? 500 * 1024,
            formatPolicy: formatPolicy,
            stripMetadata: args["strip_metadata"]?.boolValue ?? true,
            allowResizing: args["allow_resizing"]?.boolValue ?? true,
            maxLongEdge: args["max_long_edge"]?.intValue
        )
    }

    private func parseResizeOptions(from args: [String: JSONValue]) throws -> ResizeOptions {
        let mode: ResizeMode
        if let scale = args["scale"]?.doubleValue {
            mode = .percentage(scale)
        } else if let maxEdge = args["max_long_edge"]?.intValue {
            mode = .maxLongEdge(maxEdge)
        } else {
            let w = args["width"]?.intValue
            let h = args["height"]?.intValue
            guard w != nil || h != nil else {
                throw ImageOperationError.invalidDimensions("Provide at least one of 'width', 'height', 'scale', or 'max_long_edge'.")
            }
            let fitRaw = args["fit"]?.stringValue?.lowercased() ?? "fit"
            guard let fitMode = ResizeFitMode(rawValue: fitRaw) else {
                throw ImageOperationError.invalidDimensions("Invalid fit mode '\(fitRaw)'. Expected 'fit', 'fill', or 'stretch'.")
            }
            mode = .dimensions(width: w, height: h, fit: fitMode)
        }

        let outFormat = try parseOptionalOutputFormat(args["format"]?.stringValue)
        let quality = args["quality"]?.doubleValue ?? 0.92
        let preventUpscaling = args["prevent_upscaling"]?.boolValue ?? false
        let stripMetadata = args["strip_metadata"]?.boolValue ?? true

        return ResizeOptions(
            mode: mode,
            preventUpscaling: preventUpscaling,
            outputFormat: outFormat,
            quality: quality,
            stripMetadata: stripMetadata
        )
    }

    private func parseConvertOptions(from args: [String: JSONValue]) throws -> ConvertOptions {
        guard let fmtRaw = (args["target_format"] ?? args["format"])?.stringValue, !fmtRaw.isEmpty else {
            throw ImageServiceError.invalidFormatOption("missing target_format")
        }
        let targetFormat = try ImageProcessingService.parseOutputFormat(fmtRaw)
        let quality = args["quality"]?.doubleValue ?? 0.90
        let stripMetadata = args["strip_metadata"]?.boolValue ?? true

        let bg: RGB8Color
        if let bgStr = args["background_color"]?.stringValue, !bgStr.isEmpty {
            guard let parsed = RGB8Color.parse(bgStr) else {
                throw ImageOperationError.processingFailed("Invalid hex background_color '\(bgStr)'. Use '#RRGGBB'.")
            }
            bg = parsed
        } else {
            bg = .white
        }

        return ConvertOptions(
            targetFormat: targetFormat,
            quality: quality,
            backgroundColor: bg,
            stripMetadata: stripMetadata
        )
    }

    private func parseTransformOptions(from args: [String: JSONValue]) throws -> TransformOptions {
        let rotateDeg = args["rotate"]?.intValue ?? 0
        guard let rotation = RotationAngle.fromDegrees(rotateDeg) else {
            throw ImageOperationError.processingFailed("Invalid rotate '\(rotateDeg)'. Must be 0, 90, 180, or 270.")
        }
        let flipH = args["flip_horizontal"]?.boolValue ?? false
        let flipV = args["flip_vertical"]?.boolValue ?? false

        var cropRect: PixelCropRect?
        if let cropVal = args["crop"] {
            if let obj = cropVal.objectValue,
               let x = obj["x"]?.intValue,
               let y = obj["y"]?.intValue,
               let w = obj["width"]?.intValue,
               let h = obj["height"]?.intValue {
                cropRect = PixelCropRect(x: x, y: y, width: w, height: h)
            } else if let str = cropVal.stringValue, let parsed = PixelCropRect.parse(str) {
                cropRect = parsed
            } else {
                throw ImageOperationError.invalidCropRect("Invalid 'crop'. Provide {x, y, width, height} or 'x,y,width,height'.")
            }
        }

        var centeredAspect: Double?
        if let arStr = args["aspect_ratio"]?.stringValue, !arStr.isEmpty {
            guard let ratio = AspectRatioPreset.parseRatio(arStr) else {
                throw ImageOperationError.invalidCropRect("Invalid 'aspect_ratio' '\(arStr)'. Example: '1:1', '16:9', '4:3'.")
            }
            centeredAspect = ratio
        }

        let outFormat = try parseOptionalOutputFormat(args["format"]?.stringValue)
        let quality = args["quality"]?.doubleValue ?? 0.92
        let stripMetadata = args["strip_metadata"]?.boolValue ?? true

        return TransformOptions(
            rotation: rotation,
            flipHorizontal: flipH,
            flipVertical: flipV,
            cropRect: cropRect,
            centeredAspectRatio: centeredAspect,
            outputFormat: outFormat,
            quality: quality,
            stripMetadata: stripMetadata
        )
    }

    private func parseOptionalOutputFormat(_ raw: String?) throws -> ImageFormat? {
        guard let raw, !raw.isEmpty else { return nil }
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower == "original" || lower == "keep" || lower == "same" {
            return nil
        }
        return try ImageProcessingService.parseOutputFormat(lower)
    }

    // MARK: - Response Builders

    private func makeSuccessValue(id: JSONValue, result: JSONValue) -> JSONValue {
        .object([
            "jsonrpc": .string("2.0"),
            "id": id,
            "result": result
        ])
    }

    internal func makeToolSuccess<T: Encodable>(id: JSONValue, encodable: T) -> JSONValue {
        let pretty: String
        if let jsonVal = try? JSONValue.fromEncodable(encodable),
           let str = try? jsonVal.toPrettyString() {
            pretty = str
        } else {
            pretty = "{}"
        }
        return makeSuccessValue(id: id, result: .object([
            "content": .array([
                .object([
                    "type": .string("text"),
                    "text": .string(pretty)
                ])
            ]),
            "isError": .bool(false)
        ]))
    }

    internal func makeToolError(id: JSONValue, message: String) -> JSONValue {
        makeSuccessValue(id: id, result: .object([
            "content": .array([
                .object([
                    "type": .string("text"),
                    "text": .string("Error: \(message)")
                ])
            ]),
            "isError": .bool(true)
        ]))
    }

    private func makeErrorValue(id: JSONValue, code: Int, message: String) -> JSONValue {
        .object([
            "jsonrpc": .string("2.0"),
            "id": id,
            "error": .object([
                "code": .int(code),
                "message": .string(message)
            ])
        ])
    }

    private func makeErrorResponse(id: JSONValue, code: Int, message: String) -> Data? {
        try? makeErrorValue(id: id, code: code, message: message).toCompactData()
    }

    // MARK: - Framing Helpers

    private func extractNextMessage(from buffer: inout Data) -> Data? {
        while let first = buffer.first, first == 0x20 || first == 0x09 || first == 0x0A || first == 0x0D {
            buffer.removeFirst()
        }
        guard !buffer.isEmpty else { return nil }

        let clPrefix = Data("Content-Length:".utf8)
        if buffer.count >= clPrefix.count,
           String(decoding: buffer.prefix(clPrefix.count), as: UTF8.self).lowercased() == "content-length:" {
            let sep = Data([0x0D, 0x0A, 0x0D, 0x0A])
            guard let headerEnd = buffer.range(of: sep) else { return nil }
            let headerStr = String(decoding: buffer[..<headerEnd.lowerBound], as: UTF8.self)
            var contentLength: Int?
            for line in headerStr.split(separator: "\n") {
                let parts = line.split(separator: ":", maxSplits: 1)
                if parts.count == 2 && parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length" {
                    contentLength = Int(parts[1].trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            guard let len = contentLength, len >= 0 else {
                buffer.removeSubrange(..<headerEnd.upperBound)
                return nil
            }
            let bodyStart = headerEnd.upperBound
            guard len <= buffer.endIndex - bodyStart else { return nil }
            let bodyEnd = bodyStart + len
            let payload = Data(buffer[bodyStart..<bodyEnd])
            buffer.removeSubrange(..<bodyEnd)
            return payload
        }

        guard let nlIndex = buffer.firstIndex(of: 0x0A) else {
            return nil
        }
        var line = Data(buffer[..<nlIndex])
        buffer.removeSubrange(...nlIndex)
        if line.last == 0x0D { line.removeLast() }
        return line.isEmpty ? nil : line
    }

    private func writeStdioResponse(_ data: Data) {
        var line = data
        line.append(0x0A)
        FileHandle.standardOutput.write(line)
        fflush(stdout)
    }
}
