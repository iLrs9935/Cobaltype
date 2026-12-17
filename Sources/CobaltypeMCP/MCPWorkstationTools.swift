import Foundation
import CobaltypeCore

/// v2.1.0 Visual Asset Workstation MCP tools shared seamlessly via `WorkstationService`.
/// All 10 task-oriented tools avoid internal-function bloat, emit zero large Base64 payloads,
/// and share identical semantics with CLI and GUI.
extension CobaltypeMCPServer {

    internal func workstationToolDefinitions() -> [JSONValue] {
        [
            // 9. redact_image
            .object([
                "name": .string("redact_image"),
                "description": .string(
                    "Local privacy scanner & irreversible pixel redaction using Vision OCR (zh-Hans/en-US), face/barcode detection, " +
                    "and credential/PII pattern rules. Use mode='scan' to detect sensitive regions & privacy metadata without modifying files, " +
                    "or mode='redact' to irreversibly overwrite pixels (solid color enforced by default for credentials), strip privacy metadata, " +
                    "and run post-export second-pass verification. Raw secrets are NEVER returned in outputs."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string"), "description": .string("Input image path.")]),
                        "mode": .object(["type": .string("string"), "enum": .array([.string("scan"), .string("redact")]), "description": .string("'scan' or 'redact' (default 'redact').")]),
                        "output_path": .object(["type": .string("string"), "description": .string("Optional output path.")]),
                        "in_place": .object(["type": .string("boolean")]),
                        "auto_detect": .object(["type": .string("boolean"), "description": .string("Run automatic local detection (default true).")]),
                        "style": .object(["type": .string("string"), "enum": .array([.string("solid"), .string("mosaic"), .string("blur")]), "description": .string("Visual redaction style (default 'solid'). Credentials always default to irreversible solid fill.")]),
                        "fill_color": .object(["type": .string("string"), "description": .string("Hex fill color for solid style (default '#11223E').")]),
                        "force_solid_credentials": .object(["type": .string("boolean"), "description": .string("Force irreversible solid fill on credentials/IDs/bank cards (default true).")]),
                        "custom_keywords": .object(["type": .string("array"), "items": .object(["type": .string("string")]), "description": .string("Extra sensitive keywords to detect and redact.")]),
                        "manual_regions": .object(["type": .string("array"), "items": .object(["type": .string("string")]), "description": .string("Explicit manual pixel regions as 'x,y,width,height'.")]),
                        "detect_faces": .object(["type": .string("boolean")]),
                        "detect_barcodes": .object(["type": .string("boolean")]),
                        "metadata_policy": .object(["type": .string("string"), "enum": .array([.string("strip_privacy"), .string("preserve_provenance"), .string("strip_all")])]),
                        "verify": .object(["type": .string("boolean"), "description": .string("Run post-export second-pass OCR verification (default true).")])
                    ]),
                    "required": .array([.string("input_path")])
                ])
            ]),

            // 10. cutout_subject
            .object([
                "name": .string("cutout_subject"),
                "description": .string(
                    "Native macOS 14+ Vision foreground subject segmentation & cutout (VNGenerateForegroundInstanceMaskRequest, zero external models). " +
                    "Use mode='detect' to list foreground instance indices & bounding boxes, or mode='cutout' to extract transparent PNG/HEIC, " +
                    "grayscale mask, or composite onto solid/gradient/custom-image background with optional edge refinement and transparent-bounds auto-trim."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string")]),
                        "mode": .object(["type": .string("string"), "enum": .array([.string("detect"), .string("cutout")])]),
                        "output_path": .object(["type": .string("string")]),
                        "instances": .object(["type": .string("array"), "items": .object(["type": .string("integer")]), "description": .string("Selected foreground instance indices; omit for all foreground subjects.")]),
                        "background": .object(["type": .string("string"), "description": .string("'transparent' (default), hex '#FFFFFF', 'gradient:#EBF2FE,#1E56C5,135', or custom image path.")]),
                        "edge_shift": .object(["type": .string("number"), "description": .string("Erode (<0) or dilate (>0) mask edge in pixels (-12...12).")]),
                        "edge_feather": .object(["type": .string("number"), "description": .string("Gaussian edge feather radius in pixels (0...24).")]),
                        "trim_transparent": .object(["type": .string("boolean"), "description": .string("Auto-trim transparent outer padding (default false).")]),
                        "mask_only": .object(["type": .string("boolean"), "description": .string("Export grayscale alpha mask only.")]),
                        "format": .object(["type": .string("string"), "enum": .array([.string("png"), .string("heic"), .string("avif"), .string("jpeg"), .string("tiff")])])
                    ]),
                    "required": .array([.string("input_path")])
                ])
            ]),

            // 11. render_studio_asset
            .object([
                "name": .string("render_studio_asset"),
                "description": .string(
                    "Editorial Studio magazine-grade asset framing for screenshots, product images, and docs. " +
                    "Applies adaptive canvas, padding, rounded corners, restrained shadow/hairline border, macOS window or showcase chrome, " +
                    "curated backdrops (editorial_blue_white, pure_white, porcelain_gray, midnight_dark, editorial_grid, cobalt_gradient), " +
                    "and optional title/subtitle/badge/brand/caption typography or reusable JSON template."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string")]),
                        "output_path": .object(["type": .string("string")]),
                        "template_path": .object(["type": .string("string"), "description": .string("Optional JSON StudioTemplate file path.")]),
                        "preset": .object(["type": .string("string"), "enum": .array([.string("editorial_blue_white"), .string("pure_white"), .string("porcelain_gray"), .string("midnight_dark"), .string("editorial_grid"), .string("cobalt_gradient"), .string("custom_solid"), .string("custom_gradient")])]),
                        "chrome": .object(["type": .string("string"), "enum": .array([.string("macos_window"), .string("borderless"), .string("product_showcase")])]),
                        "window_title": .object(["type": .string("string")]),
                        "background_color": .object(["type": .string("string")]),
                        "gradient_end_color": .object(["type": .string("string")]),
                        "aspect_ratio": .object(["type": .string("string"), "description": .string("Optional target aspect like '16:9', '4:3', '1:1'.")]),
                        "canvas_width": .object(["type": .string("integer")]),
                        "canvas_height": .object(["type": .string("integer")]),
                        "padding": .object(["type": .string("integer")]),
                        "corner_radius": .object(["type": .string("number")]),
                        "shadow_intensity": .object(["type": .string("number")]),
                        "badge": .object(["type": .string("string")]),
                        "title": .object(["type": .string("string")]),
                        "subtitle": .object(["type": .string("string")]),
                        "brand": .object(["type": .string("string")]),
                        "caption": .object(["type": .string("string")]),
                        "logo_path": .object(["type": .string("string")]),
                        "format": .object(["type": .string("string"), "enum": .array([.string("png"), .string("jpeg"), .string("heic"), .string("avif")])])
                    ]),
                    "required": .array([.string("input_path")])
                ])
            ]),

            // 12. smart_crop_image
            .object([
                "name": .string("smart_crop_image"),
                "description": .string(
                    "Subject-aware Smart Crop powered by Vision face detection, foreground instance masks, attention saliency, and OCR text regions. " +
                    "Supports mode='detect' (return detected regions) or mode='crop' with safe extreme-aspect fallbacks (auto_safe, pad_canvas, extend_backdrop, force_crop) so faces/subjects are not blindly chopped."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string")]),
                        "mode": .object(["type": .string("string"), "enum": .array([.string("detect"), .string("crop")])]),
                        "output_path": .object(["type": .string("string")]),
                        "aspect_ratio": .object(["type": .string("string"), "description": .string("Target ratio like '1:1', '16:9', '3:4', '9:16'.")]),
                        "width": .object(["type": .string("integer")]),
                        "height": .object(["type": .string("integer")]),
                        "priority": .object(["type": .string("string"), "enum": .array([.string("balanced"), .string("faces_first"), .string("foreground_subject"), .string("text_first"), .string("saliency")])]),
                        "anchor_x": .object(["type": .string("number"), "description": .string("Optional manual focal X in [0, 1].")]),
                        "anchor_y": .object(["type": .string("number"), "description": .string("Optional manual focal Y in [0, 1].")]),
                        "fallback": .object(["type": .string("string"), "enum": .array([.string("auto_safe"), .string("force_crop"), .string("pad_canvas"), .string("extend_backdrop")])]),
                        "protect_text": .object(["type": .string("boolean")]),
                        "format": .object(["type": .string("string")])
                    ]),
                    "required": .array([.string("input_path")])
                ])
            ]),

            // 13. export_platform_pack
            .object([
                "name": .string("export_platform_pack"),
                "description": .string(
                    "Parallel multi-spec asset export for Xiaohongshu, WeChat Official Account, X, GitHub, OG Image, avatars, banners, wallpapers, " +
                    "or macOS AppIcon (.iconset + AppIcon.icns) + web favicons. Uses config-driven presets overridable via custom JSON."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string")]),
                        "output_dir": .object(["type": .string("string")]),
                        "presets": .object(["type": .string("array"), "items": .object(["type": .string("string")]), "description": .string("Preset IDs (e.g. ['xiaohongshu_3x4','wechat_cover','x_post_16x9','og_image','github_social']).")]),
                        "generate_app_icons": .object(["type": .string("boolean"), "description": .string("When true, generates macOS AppIcon.iconset + AppIcon.icns + web favicons instead of social pack.")]),
                        "include_web_icons": .object(["type": .string("boolean")]),
                        "custom_config_path": .object(["type": .string("string"), "description": .string("Optional path to custom PlatformPresetCatalog JSON.")]),
                        "list_presets": .object(["type": .string("boolean"), "description": .string("Return available platform preset specifications without exporting.")])
                    ])
                ])
            ]),

            // 14. optimize_image
            .object([
                "name": .string("optimize_image"),
                "description": .string(
                    "Multi-objective constraint solver (Smart Optimizer) with optional Content-aware Compression (text/face/subject/edge weighting). " +
                    "Strictly enforces hard constraints (max_bytes, min_width, min_height, min_ssim, min_psnr, allowed_formats, preserve_alpha) " +
                    "and returns Pareto non-dominated candidates. When infeasible, reports exact conflict violations & compromise suggestions without silently breaking hard constraints."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string")]),
                        "output_path": .object(["type": .string("string")]),
                        "max_size": .object(["type": .string("string"), "description": .string("Max file size string e.g. '300KB', '1.5MB'.")]),
                        "max_bytes": .object(["type": .string("integer")]),
                        "min_width": .object(["type": .string("integer")]),
                        "min_height": .object(["type": .string("integer")]),
                        "exact_width": .object(["type": .string("integer")]),
                        "exact_height": .object(["type": .string("integer")]),
                        "min_ssim": .object(["type": .string("number")]),
                        "min_psnr": .object(["type": .string("number")]),
                        "allowed_formats": .object(["type": .string("array"), "items": .object(["type": .string("string")])]),
                        "preserve_alpha": .object(["type": .string("boolean")]),
                        "allow_resizing": .object(["type": .string("boolean")]),
                        "priority": .object(["type": .string("string"), "enum": .array([.string("balanced"), .string("max_quality"), .string("min_size"), .string("preserve_resolution"), .string("text_and_edges")])]),
                        "content_aware": .object(["type": .string("boolean"), "description": .string("Enable Vision + Sobel spatial importance weighting for text/faces/subjects/fine edges.")]),
                        "metadata_policy": .object(["type": .string("string"), "enum": .array([.string("keep_all"), .string("strip_privacy"), .string("preserve_provenance"), .string("strip_all")])]),
                        "time_budget_seconds": .object(["type": .string("number")])
                    ]),
                    "required": .array([.string("input_path")])
                ])
            ]),

            // 15. audit_quality
            .object([
                "name": .string("audit_quality"),
                "description": .string(
                    "Explainable Quality Lab comparison & automated threshold audit between reference and candidate images. " +
                    "Computes SSIM, PSNR, MSE, edge sharpness retention, color/alpha/ICC/bit-depth/wide-gamut/HDR deltas, worst local distortion hotspot, " +
                    "optional Vision OCR text retention, and optional pixel difference heatmap PNG. Enforces explicit resolution alignment."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "reference_path": .object(["type": .string("string")]),
                        "candidate_path": .object(["type": .string("string")]),
                        "alignment": .object(["type": .string("string"), "enum": .array([.string("strict_exact"), .string("upscale_candidate"), .string("downscale_reference")])]),
                        "evaluate_ocr": .object(["type": .string("boolean")]),
                        "heatmap_output_path": .object(["type": .string("string"), "description": .string("Optional path to write visual pixel difference heatmap PNG.")]),
                        "heatmap_gain": .object(["type": .string("number")]),
                        "min_ssim": .object(["type": .string("number")]),
                        "min_psnr": .object(["type": .string("number")]),
                        "max_mse": .object(["type": .string("number")]),
                        "max_bytes": .object(["type": .string("integer")]),
                        "min_edge_retention": .object(["type": .string("number")]),
                        "min_ocr_retention": .object(["type": .string("number")]),
                        "require_same_resolution": .object(["type": .string("boolean")]),
                        "require_preserve_alpha": .object(["type": .string("boolean")]),
                        "require_preserve_color_space": .object(["type": .string("boolean")])
                    ]),
                    "required": .array([.string("reference_path"), .string("candidate_path")])
                ]),
                "annotations": .object(["readOnlyHint": .bool(true)])
            ]),

            // 16. audit_provenance
            .object([
                "name": .string("audit_provenance"),
                "description": .string(
                    "Explainable AI Forensics & Content Credentials provenance audit. Combines: " +
                    "(A) EXIF/IPTC/XMP/PNG/Stable Diffusion/ComfyUI metadata parsing, " +
                    "(B) Official c2pa-rs C2PA cryptographic signature, asset hash & issuer trust verification (offline by default), " +
                    "(C) GB 45438-2025 AIGC declarations in aigc_layer (unverified, labels 1 generated, 2 possible, 3 suspected). " +
                    "Keep producer and propagator separate. (D) Visible OCR hints, including Jimeng, Kling and Doubao. " +
                    "(E) Optional vDSP statistics. (F) SynthID is unavailable locally. The manual_verification_url is for the user only. " +
                    "Never upload images automatically or infer human origin from missing evidence."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "path": .object(["type": .string("string")]),
                        "allow_online_cert_checks": .object(["type": .string("boolean"), "description": .string("Allow online C2PA OCSP/remote manifest fetch (default false — strictly offline).")]),
                        "run_watermark_ocr": .object(["type": .string("boolean")]),
                        "run_statistical_clues": .object(["type": .string("boolean")])
                    ]),
                    "required": .array([.string("path")])
                ]),
                "annotations": .object(["readOnlyHint": .bool(true)])
            ]),

            // 17. inspect_or_extract_animation
            .object([
                "name": .string("inspect_or_extract_animation"),
                "description": .string(
                    "Native Frame Inspector & Editor for GIF, APNG, and Animated WebP. " +
                    "Actions: 'inspect' (timeline, delays, disposal methods, partial frames, metadata), " +
                    "'contact_sheet' (AI-Agent-optimized numbered grid with timestamps for cheap visual triage), " +
                    "'extract_frames' (full-resolution composited frames by indices, time range, interval, or all), " +
                    "'edit' (delete/reorder frames, adjust speed/durations, re-encode to GIF or APNG)."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "input_path": .object(["type": .string("string")]),
                        "action": .object(["type": .string("string"), "enum": .array([.string("inspect"), .string("contact_sheet"), .string("extract_frames"), .string("edit")])]),
                        "output_path": .object(["type": .string("string")]),
                        "output_dir": .object(["type": .string("string")]),
                        "indices": .object(["type": .string("array"), "items": .object(["type": .string("integer")])]),
                        "start_seconds": .object(["type": .string("number")]),
                        "end_seconds": .object(["type": .string("number")]),
                        "interval_seconds": .object(["type": .string("number")]),
                        "columns": .object(["type": .string("integer")]),
                        "max_frames": .object(["type": .string("integer")]),
                        "max_width": .object(["type": .string("integer")]),
                        "format": .object(["type": .string("string"), "enum": .array([.string("png"), .string("jpeg"), .string("gif")])]),
                        "delete_indices": .object(["type": .string("array"), "items": .object(["type": .string("integer")])]),
                        "frame_order": .object(["type": .string("array"), "items": .object(["type": .string("integer")])]),
                        "speed_multiplier": .object(["type": .string("number")]),
                        "loop_count": .object(["type": .string("integer")])
                    ]),
                    "required": .array([.string("input_path"), .string("action")])
                ])
            ]),

            // 18. run_pipeline
            .object([
                "name": .string("run_pipeline"),
                "description": .string(
                    "Unified in-memory Recipe Engine chaining multiple steps (redact, cutout, studio_frame, smart_crop, resize, transform, " +
                    "convert, compress, optimize, content_aware_compress, platform_pack, audit_quality, audit_provenance, extract_frames) " +
                    "with a single call and zero intermediate lossy re-encodes. Supports actions: 'run', 'dry_run', 'validate', 'list_templates'."
                ),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "action": .object(["type": .string("string"), "enum": .array([.string("run"), .string("dry_run"), .string("validate"), .string("list_templates")])]),
                        "template_id": .object(["type": .string("string"), "description": .string("Built-in recipe ID: 'screenshot_delivery', 'ecommerce_product', 'multi_platform_publish', 'tech_doc_figure'.")]),
                        "recipe_path": .object(["type": .string("string"), "description": .string("Path to versioned Recipe JSON file.")]),
                        "recipe_json": .object(["type": .string("string"), "description": .string("Inline JSON string of a Recipe object.")]),
                        "input_path": .object(["type": .string("string")]),
                        "input_paths": .object(["type": .string("array"), "items": .object(["type": .string("string")])]),
                        "output_path": .object(["type": .string("string")]),
                        "output_dir": .object(["type": .string("string")]),
                        "recursive": .object(["type": .string("boolean")])
                    ]),
                    "required": .array([.string("action")])
                ])
            ])
        ]
    }

    // MARK: - Execution Dispatch

    internal func executeWorkstationTool(
        id: JSONValue,
        name: String,
        arguments: [String: JSONValue]
    ) async -> JSONValue? {
        let ws = WorkstationService()

        // Older clients use "action". Never treat a misspelled read-only request as a write.
        func mode(readOnly: String, write: String) -> String? {
            let supplied = [arguments["mode"], arguments["action"]].compactMap { $0 }
            if supplied.isEmpty { return write }
            guard let value = supplied.first?.stringValue?.lowercased(),
                  value == readOnly || value == write,
                  supplied.allSatisfy({ $0.stringValue?.lowercased() == value }) else { return nil }
            return value
        }

        switch name {
        case "redact_image":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'input_path'.")
            }
            guard let mode = mode(readOnly: "scan", write: "redact") else {
                return makeToolError(id: id, message: "Specify mode 'scan' or 'redact'.")
            }
            let outputPath = arguments["output_path"]?.stringValue
            let inPlace = arguments["in_place"]?.boolValue ?? false
            let autoDetect = arguments["auto_detect"]?.boolValue ?? true
            let style = arguments["style"]?.stringValue.flatMap(RedactionStyle.parse) ?? .solidColor
            let fill = arguments["fill_color"]?.stringValue.flatMap(RGB8Color.parse) ?? RGB8Color(r: 17, g: 34, b: 62)
            let forceSolid = arguments["force_solid_credentials"]?.boolValue ?? true
            let customKw = arguments["custom_keywords"]?.arrayValue?.compactMap(\.stringValue) ?? []
            let regionValue = arguments["manual_regions"] ?? arguments["regions"] ?? .array([])
            guard let regions = regionValue.arrayValue else {
                return makeToolError(id: id, message: "Expected an array of manual regions.")
            }
            let manualRects = regions.compactMap { $0.stringValue.flatMap(PixelCropRect.parse) }
            guard manualRects.count == regions.count else {
                return makeToolError(id: id, message: "Invalid manual region. Expected 'x,y,width,height'.")
            }
            let scanOpts = PrivacyScanOptions(
                detectFaces: arguments["detect_faces"]?.boolValue ?? true,
                detectBarcodes: arguments["detect_barcodes"]?.boolValue ?? true,
                customKeywords: customKw
            )
            let metaPolicy = arguments["metadata_policy"]?.stringValue.flatMap(MetadataPolicy.parse) ?? .stripAllExceptColorAndProvenance
            let redactOpts = PrivacyRedactOptions(
                defaultStyle: style,
                fillColor: fill,
                forceSolidForCredentials: forceSolid,
                metadataPolicy: metaPolicy,
                runPostExportVerification: arguments["verify"]?.boolValue ?? true
            )
            do {
                let rep = try await CobaltypeBlockingExecutor.run {
                    try ws.redactFile(
                        inputPath: inputPath, outputPath: outputPath, inPlace: inPlace,
                        scanOnly: mode == "scan", autoDetect: autoDetect, manualRegions: manualRects,
                        scanOptions: scanOpts, redactOptions: redactOpts
                    )
                }
                return makeToolSuccess(id: id, encodable: rep)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "cutout_subject":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'input_path'.")
            }
            guard let mode = mode(readOnly: "detect", write: "cutout") else {
                return makeToolError(id: id, message: "Specify mode 'detect' or 'cutout'.")
            }
            let outputPath = arguments["output_path"]?.stringValue
            let instances = arguments["instances"]?.arrayValue?.compactMap(\.intValue)
            let bg = parseCutoutBackground(arguments["background"]?.stringValue)
            let fmt = arguments["format"]?.stringValue.flatMap { try? ImageProcessingService.parseOutputFormat($0) }
            let opts = SubjectCutoutOptions(
                instanceIndices: instances,
                background: bg,
                edgeShift: arguments["edge_shift"]?.doubleValue ?? 0,
                edgeFeather: arguments["edge_feather"]?.doubleValue ?? 0,
                trimTransparentBounds: arguments["trim_transparent"]?.boolValue ?? false,
                exportMaskOnly: arguments["mask_only"]?.boolValue ?? false,
                outputFormat: fmt
            )
            do {
                let rep = try await CobaltypeBlockingExecutor.run {
                    try ws.cutoutFile(inputPath: inputPath, outputPath: outputPath, detectOnly: mode == "detect", options: opts)
                }
                return makeToolSuccess(id: id, encodable: rep)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "render_studio_asset":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'input_path'.")
            }
            do {
                var tpl: StudioTemplate
                if let tplPath = arguments["template_path"]?.stringValue, !tplPath.isEmpty {
                    let url = URL(fileURLWithPath: (tplPath as NSString).expandingTildeInPath)
                    tpl = try StudioTemplate.fromJSON(try Data(contentsOf: url))
                } else {
                    tpl = StudioTemplate()
                }
                if let p = arguments["preset"]?.stringValue.flatMap(StudioBackdropPreset.parse) { tpl.backdrop = p }
                if let c = arguments["chrome"]?.stringValue.flatMap(StudioChromeStyle.parse) { tpl.chromeStyle = c }
                if let wt = arguments["window_title"]?.stringValue { tpl.windowTitle = wt }
                if let bg = arguments["background_color"]?.stringValue.flatMap(RGB8Color.parse) { tpl.customBackgroundColor = bg }
                if let gEnd = arguments["gradient_end_color"]?.stringValue.flatMap(RGB8Color.parse) { tpl.customGradientEndColor = gEnd }
                if let ar = arguments["aspect_ratio"]?.stringValue.flatMap(AspectRatioPreset.parseRatio) { tpl.aspectRatio = ar }
                if let cw = arguments["canvas_width"]?.intValue { tpl.canvasWidth = cw }
                if let ch = arguments["canvas_height"]?.intValue { tpl.canvasHeight = ch }
                if let pad = arguments["padding"]?.intValue { tpl.padding = pad }
                if let cr = arguments["corner_radius"]?.doubleValue { tpl.cornerRadius = cr }
                if let sh = arguments["shadow_intensity"]?.doubleValue { tpl.shadowIntensity = sh }
                if let b = arguments["badge"]?.stringValue { tpl.issueBadge = b }
                if let t = arguments["title"]?.stringValue { tpl.title = t }
                if let sub = arguments["subtitle"]?.stringValue { tpl.subtitle = sub }
                if let br = arguments["brand"]?.stringValue { tpl.brandName = br }
                if let cap = arguments["caption"]?.stringValue { tpl.caption = cap }
                if let logo = arguments["logo_path"]?.stringValue { tpl.logoImagePath = logo }
                if let fmtStr = arguments["format"]?.stringValue { tpl.outputFormat = try ImageProcessingService.parseOutputFormat(fmtStr) }

                let outputPath = arguments["output_path"]?.stringValue
                let finalTemplate = tpl
                let rep = try await CobaltypeBlockingExecutor.run {
                    try ws.renderStudioFile(inputPath: inputPath, outputPath: outputPath, template: finalTemplate)
                }
                return makeToolSuccess(id: id, encodable: rep)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "smart_crop_image":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'input_path'.")
            }
            guard let mode = mode(readOnly: "detect", write: "crop") else {
                return makeToolError(id: id, message: "Specify mode 'detect' or 'crop'.")
            }
            let outputPath = arguments["output_path"]?.stringValue
            let ar = arguments["aspect_ratio"]?.stringValue.flatMap(AspectRatioPreset.parseRatio) ?? 1.0
            let opts = SmartCropOptions(
                targetAspectRatio: ar,
                targetWidth: arguments["width"]?.intValue,
                targetHeight: arguments["height"]?.intValue,
                priority: arguments["priority"]?.stringValue.flatMap(SmartCropPriority.parse) ?? .balanced,
                manualAnchorX: arguments["anchor_x"]?.doubleValue,
                manualAnchorY: arguments["anchor_y"]?.doubleValue,
                protectText: arguments["protect_text"]?.boolValue ?? true,
                fallbackStrategy: arguments["fallback"]?.stringValue.flatMap(ExtremeAspectFallbackStrategy.parse) ?? .autoSafe,
                outputFormat: arguments["format"]?.stringValue.flatMap { try? ImageProcessingService.parseOutputFormat($0) }
            )
            do {
                let rep = try await CobaltypeBlockingExecutor.run {
                    try ws.smartCropFile(inputPath: inputPath, outputPath: outputPath, detectOnly: mode == "detect", options: opts)
                }
                return makeToolSuccess(id: id, encodable: rep)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "export_platform_pack":
            if arguments["list_presets"]?.boolValue == true {
                do {
                    let catalog = try PlatformPresetCatalog.loadEffective(customConfigPath: arguments["custom_config_path"]?.stringValue)
                    return makeToolSuccess(id: id, encodable: catalog)
                } catch {
                    return makeToolError(id: id, message: error.localizedDescription)
                }
            }
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty,
                  let outputDir = arguments["output_dir"]?.stringValue, !outputDir.isEmpty else {
                return makeToolError(id: id, message: "Missing required arguments 'input_path' and 'output_dir' (or pass list_presets=true).")
            }
            do {
                if arguments["generate_app_icons"]?.boolValue == true {
                    let includeWeb = arguments["include_web_icons"]?.boolValue ?? true
                    let rep = try await CobaltypeBlockingExecutor.run {
                        try ws.generateAppIcons(inputPath: inputPath, outputDir: outputDir, includeWebIcons: includeWeb, buildICNS: true)
                    }
                    return makeToolSuccess(id: id, encodable: rep)
                } else {
                    let presetIds = arguments["presets"]?.arrayValue?.compactMap(\.stringValue) ?? []
                    let customCfg = arguments["custom_config_path"]?.stringValue
                    let rep = try await ws.exportPlatformPack(inputPath: inputPath, presetIds: presetIds, outputDir: outputDir, customConfigPath: customCfg)
                    return makeToolSuccess(id: id, encodable: rep)
                }
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "optimize_image":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'input_path'.")
            }
            do {
                var maxBytes = arguments["max_bytes"]?.intValue
                if maxBytes == nil, let ms = arguments["max_size"]?.stringValue {
                    maxBytes = try ByteSizeParser.parse(ms)
                }
                let allowedFmts: [ImageFormat]?
                if let rawArr = arguments["allowed_formats"]?.arrayValue?.compactMap(\.stringValue), !rawArr.isEmpty {
                    allowedFmts = try rawArr.map { try ImageProcessingService.parseOutputFormat($0) }
                } else if let singleFmt = arguments["format"]?.stringValue, !singleFmt.isEmpty, singleFmt.lowercased() != "auto" {
                    allowedFmts = [try ImageProcessingService.parseOutputFormat(singleFmt)]
                } else {
                    allowedFmts = nil
                }
                let constraints = OptimizationConstraints(
                    maxBytes: maxBytes,
                    minWidth: arguments["min_width"]?.intValue,
                    minHeight: arguments["min_height"]?.intValue,
                    exactWidth: arguments["exact_width"]?.intValue,
                    exactHeight: arguments["exact_height"]?.intValue,
                    minSSIM: arguments["min_ssim"]?.doubleValue,
                    minPSNR: arguments["min_psnr"]?.doubleValue,
                    allowedFormats: allowedFmts,
                    preserveAlpha: arguments["preserve_alpha"]?.boolValue ?? true,
                    allowResizing: arguments["allow_resizing"]?.boolValue ?? true,
                    metadataPolicy: arguments["metadata_policy"]?.stringValue.flatMap(MetadataPolicy.parse) ?? .stripAllExceptColorAndProvenance,
                    timeBudgetSeconds: arguments["time_budget_seconds"]?.doubleValue ?? 8.0,
                    priority: arguments["priority"]?.stringValue.flatMap(OptimizationPriority.parse) ?? .balanced
                )
                let outputPath = arguments["output_path"]?.stringValue
                let contentAware = arguments["content_aware"]?.boolValue ?? false
                let rep = try await CobaltypeBlockingExecutor.run {
                    try ws.optimizeFile(inputPath: inputPath, outputPath: outputPath, contentAware: contentAware, constraints: constraints)
                }
                return makeToolSuccess(id: id, encodable: rep)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "audit_quality":
            guard let refPath = arguments["reference_path"]?.stringValue, !refPath.isEmpty,
                  let candPath = arguments["candidate_path"]?.stringValue, !candPath.isEmpty else {
                return makeToolError(id: id, message: "Missing required arguments 'reference_path' and 'candidate_path'.")
            }
            let align = arguments["alignment"]?.stringValue.flatMap(ResolutionAlignmentMode.parse) ?? .strictExactOnly
            let evalOCR = arguments["evaluate_ocr"]?.boolValue ?? false
            let heatmapPath = arguments["heatmap_output_path"]?.stringValue
            let gain = arguments["heatmap_gain"]?.doubleValue ?? 6.0
            let hasAnyThreshold = arguments["min_ssim"] != nil || arguments["min_psnr"] != nil || arguments["max_mse"] != nil
                || arguments["max_bytes"] != nil || arguments["min_edge_retention"] != nil || arguments["min_ocr_retention"] != nil
                || arguments["require_same_resolution"] != nil || arguments["require_preserve_alpha"] != nil || arguments["require_preserve_color_space"] != nil
            let thresholds: QualityAuditThresholds? = hasAnyThreshold ? QualityAuditThresholds(
                minSSIM: arguments["min_ssim"]?.doubleValue,
                minPSNR: arguments["min_psnr"]?.doubleValue,
                maxMSE: arguments["max_mse"]?.doubleValue,
                maxBytes: arguments["max_bytes"]?.intValue,
                minEdgeRetention: arguments["min_edge_retention"]?.doubleValue,
                minOCRRetention: arguments["min_ocr_retention"]?.doubleValue,
                requireSameResolution: arguments["require_same_resolution"]?.boolValue ?? false,
                requirePreserveAlpha: arguments["require_preserve_alpha"]?.boolValue ?? false,
                requirePreserveColorSpace: arguments["require_preserve_color_space"]?.boolValue ?? false
            ) : nil
            do {
                let rep = try await CobaltypeBlockingExecutor.run {
                    try ws.auditQualityFiles(
                        referencePath: refPath, candidatePath: candPath,
                        alignment: align, thresholds: thresholds, evaluateOCR: evalOCR,
                        heatmapOutputPath: heatmapPath, heatmapGain: gain
                    )
                }
                return makeToolSuccess(id: id, encodable: rep)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "audit_provenance":
            guard let path = arguments["path"]?.stringValue ?? arguments["input_path"]?.stringValue, !path.isEmpty else {
                return makeToolError(id: id, message: "Missing required argument 'path'.")
            }
            let opts = ForensicsAuditOptions(
                allowOnlineC2PACertChecks: arguments["allow_online_cert_checks"]?.boolValue ?? false,
                runVisibleWatermarkOCR: arguments["run_watermark_ocr"]?.boolValue ?? true,
                runStatisticalClues: arguments["run_statistical_clues"]?.boolValue ?? true
            )
            do {
                let rep = try await CobaltypeBlockingExecutor.run {
                    try ws.auditProvenanceFile(path: path, options: opts)
                }
                return makeToolSuccess(id: id, encodable: rep)
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "inspect_or_extract_animation":
            guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty,
                  let action = arguments["action"]?.stringValue?.lowercased() else {
                return makeToolError(id: id, message: "Missing required arguments 'input_path' and 'action'.")
            }
            do {
                switch action {
                case "inspect":
                    let rep = try await CobaltypeBlockingExecutor.run { try ws.inspectAnimationFile(path: inputPath) }
                    return makeToolSuccess(id: id, encodable: rep)

                case "contact_sheet":
                    let outPath = arguments["output_path"]?.stringValue
                    let opts = ContactSheetOptions(
                        columns: arguments["columns"]?.intValue ?? 4,
                        maxFrames: arguments["max_frames"]?.intValue ?? 24,
                        maxSheetWidth: arguments["max_width"]?.intValue ?? 1600,
                        outputFormat: (arguments["format"]?.stringValue.flatMap { try? ImageProcessingService.parseOutputFormat($0) }) ?? .png
                    )
                    let indices = arguments["indices"]?.arrayValue?.compactMap(\.intValue)
                    let rep = try await CobaltypeBlockingExecutor.run {
                        try ws.generateContactSheetFile(inputPath: inputPath, outputPath: outPath, options: opts, explicitIndices: indices)
                    }
                    return makeToolSuccess(id: id, encodable: rep)

                case "extract_frames":
                    guard let outDir = arguments["output_dir"]?.stringValue, !outDir.isEmpty else {
                        return makeToolError(id: id, message: "Missing required argument 'output_dir' for action='extract_frames'.")
                    }
                    let selection: FrameSelectionMode
                    if let indices = arguments["indices"]?.arrayValue?.compactMap(\.intValue), !indices.isEmpty {
                        selection = .indices(indices)
                    } else if let s = arguments["start_seconds"]?.doubleValue, let e = arguments["end_seconds"]?.doubleValue {
                        selection = .timeRange(startSeconds: s, endSeconds: e)
                    } else if let iv = arguments["interval_seconds"]?.doubleValue {
                        selection = .interval(everySeconds: iv)
                    } else {
                        selection = .all
                    }
                    let fmt = arguments["format"]?.stringValue.flatMap { try? ImageProcessingService.parseOutputFormat($0) } ?? .png
                    let rep = try await CobaltypeBlockingExecutor.run {
                        try ws.extractAnimationFrames(inputPath: inputPath, outputDir: outDir, selection: selection, format: fmt)
                    }
                    return makeToolSuccess(id: id, encodable: rep)

                case "edit":
                    let outPath = arguments["output_path"]?.stringValue
                    let outFmt: ImageFormat = (arguments["format"]?.stringValue?.lowercased() == "apng" || arguments["format"]?.stringValue?.lowercased() == "png") ? .png : .gif
                    let opts = AnimationEditOptions(
                        frameOrder: arguments["frame_order"]?.arrayValue?.compactMap(\.intValue),
                        deleteIndices: arguments["delete_indices"]?.arrayValue?.compactMap(\.intValue) ?? [],
                        speedMultiplier: arguments["speed_multiplier"]?.doubleValue ?? 1.0,
                        loopCount: arguments["loop_count"]?.intValue,
                        outputFormat: outFmt
                    )
                    let rep = try await CobaltypeBlockingExecutor.run {
                        try ws.editAnimationFile(inputPath: inputPath, outputPath: outPath, options: opts)
                    }
                    return makeToolSuccess(id: id, encodable: rep)

                default:
                    return makeToolError(id: id, message: "Unsupported animation action '\(action)'.")
                }
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        case "run_pipeline":
            guard let action = arguments["action"]?.stringValue?.lowercased() else {
                return makeToolError(id: id, message: "Missing required argument 'action'.")
            }
            if action == "list_templates" {
                return makeToolSuccess(id: id, encodable: Recipe.builtInTemplates)
            }
            do {
                let recipe = try resolveRecipe(from: arguments)
                switch action {
                case "validate":
                    let rep = try await CobaltypeBlockingExecutor.run { try ws.validateRecipe(recipe, inputPath: arguments["input_path"]?.stringValue) }
                    return makeToolSuccess(id: id, encodable: rep)

                case "dry_run":
                    let rep = try await CobaltypeBlockingExecutor.run { try ws.dryRunRecipe(recipe, inputPath: arguments["input_path"]?.stringValue) }
                    return makeToolSuccess(id: id, encodable: rep)

                case "run":
                    if let batchPaths = arguments["input_paths"]?.arrayValue?.compactMap(\.stringValue), !batchPaths.isEmpty {
                        let rep = try await ws.runRecipeBatch(
                            recipe: recipe,
                            inputPaths: batchPaths,
                            outputDir: arguments["output_dir"]?.stringValue,
                            recursive: arguments["recursive"]?.boolValue ?? false
                        )
                        return makeToolSuccess(id: id, encodable: rep)
                    }
                    guard let inputPath = arguments["input_path"]?.stringValue, !inputPath.isEmpty else {
                        return makeToolError(id: id, message: "Missing 'input_path' or 'input_paths' for action='run'.")
                    }
                    let outPath = arguments["output_path"]?.stringValue
                    let outDir = arguments["output_dir"]?.stringValue
                    let rep = try await CobaltypeBlockingExecutor.run {
                        try ws.runRecipeFile(recipe: recipe, inputPath: inputPath, outputPath: outPath, outputDir: outDir)
                    }
                    return makeToolSuccess(id: id, encodable: rep)

                default:
                    return makeToolError(id: id, message: "Unsupported pipeline action '\(action)'.")
                }
            } catch {
                return makeToolError(id: id, message: error.localizedDescription)
            }

        default:
            return nil
        }
    }

    private func parseCutoutBackground(_ raw: String?) -> CutoutBackground {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return .transparent
        }
        let low = raw.lowercased()
        if low == "transparent" || low == "none" { return .transparent }
        if low.hasPrefix("gradient:") {
            let parts = raw.dropFirst("gradient:".count).split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
            if parts.count >= 2, let c1 = RGB8Color.parse(parts[0]), let c2 = RGB8Color.parse(parts[1]) {
                let angle = parts.count >= 3 ? (Double(parts[2]) ?? 135.0) : 135.0
                return .linearGradient(start: c1, end: c2, angleDegrees: angle)
            }
        }
        if let color = RGB8Color.parse(raw) {
            return .solidColor(color)
        }
        return .customImagePath(raw)
    }

    private func resolveRecipe(from args: [String: JSONValue]) throws -> Recipe {
        if let jsonStr = args["recipe_json"]?.stringValue, !jsonStr.isEmpty {
            return try Recipe.fromJSON(Data(jsonStr.utf8))
        }
        if let path = args["recipe_path"]?.stringValue, !path.isEmpty {
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            return try Recipe.fromJSON(try Data(contentsOf: url))
        }
        if let tid = args["template_id"]?.stringValue ?? args["template"]?.stringValue,
           let found = Recipe.builtInTemplates.first(where: { $0.id == tid }) {
            return found
        }
        throw RecipeEngineError.invalidRecipe([L("请提供 template_id、recipe_path 或 recipe_json 之一。")])
    }
}
