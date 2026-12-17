# Cobaltype · 钴印 — AI Agent Guide (`AGENTS.md`)

> Machine-first reference for **coding agents** modifying this repository and **tool-calling AI agents** operating Cobaltype via MCP or CLI.
> Human overview: [README.md](README.md) · UI spec: [DESIGN_SPEC.md](DESIGN_SPEC.md).

---

## 1. Quick Facts & Invariants

- **Product Identity**: Native macOS **Local-first Visual Asset Workstation** (`v2.1.0`) for humans and AI Agents.
- **Platform**: Native macOS 14+ (Apple Silicon / Intel), Swift 6 (`swift-tools-version: 6.0`).
- **Native Frameworks + Official C2PA**: `ImageIO`, `CoreGraphics`, `CoreImage`, `Accelerate` (`vImage`, `vDSP`), `Vision`, `UniformTypeIdentifiers`, `SwiftUI`, `AppKit`, system `zlib` (`-lz`), plus vendored official universal macOS `c2pa-rs v0.92.5` (`Vendor/C2PA/C2PAC.xcframework`) for real cryptographic C2PA verification. Never introduce Python/Node/ImageMagick/pngquant runtime dependencies or unauthorized cloud uploads.
- **Four Delivery Surfaces Sharing One Engine**:
  1. `CobaltypeCore` (library) — all 12 visual asset engines, metadata/provenance policy, Quality Lab, Smart Optimizer, Content-Aware Compressor, and Recipe Engine.
  2. `CobaltypeApp` (`dist/Cobaltype.app`) — SwiftUI + AppKit 3-column Editorial Blue & White workstation GUI (12 modules in 3 groups: `CORE`, `STUDIO`, `AUDIT`).
  3. `CobaltypeCLI` (`dist/bin/cobaltype`) — scriptable CLI with `--json` mode, exit codes, and `cobaltype mcp` subcommand.
  4. `CobaltypeMCP` + `CobaltypeMCPExecutable` (`dist/bin/cobaltype-mcp`) — standard MCP JSON-RPC 2.0 stdio server exposing **18 task-oriented tools**.
- **Localization**: Use `L("…")` with numbered placeholders and update all four catalogs in `Sources/CobaltypeCore/Resources/`. GUI preferences are stored under `CobaltypeLanguage`. For CLI, use `cobaltype --lang en <command>`. CLI/MCP also accept `COBALTYPE_LANG` (`zh-Hans`, `zh-Hant`, `en`, `ja`). Keep protocol identifiers stable.
- **Current Version**: `2.1.0` (keep `CobaltypeCLI.version`, `CobaltypeMCPServer.serverVersion`, and `Scripts/build_app.sh` `CFBundleShortVersionString` synchronized).
- **Distribution Discipline**: Keep CLI/MCP binaries bundled inside `dist/bin/` and `Cobaltype.app/Contents/Resources/bin/` alongside `libc2pa_c.dylib`; never pollute global `PATH` or install background system services.

---

## 2. Build, Test & Packaging Commands

### Build Debug (Fast Verification)
```bash
swift build
```

### Build All Signed Release Artifacts (GUI + CLI + MCP + `libc2pa_c.dylib`)
```bash
./Scripts/build_app.sh
```
Produces:
- `dist/Cobaltype.app` (`Contents/MacOS/Cobaltype`, `Contents/Frameworks/libc2pa_c.dylib`, `Contents/Resources/bin/{cobaltype,cobaltype-mcp}`, `AppIcon.icns`, `Info.plist`)
- `dist/bin/cobaltype`, `dist/bin/cobaltype-mcp`, `dist/bin/libc2pa_c.dylib`

### Run Full Unit, C2PA, Vision, 4K/P3 & MCP Protocol Tests (macOS CLT-only)
> **CRITICAL**: On CLT-only machines (`/Library/Developer/CommandLineTools`), always pass the CLT framework & rpath flags below:

```bash
swift test -c release --disable-xctest --enable-swift-testing \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -F -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/usr/lib
```

---

## 3. Repository Map

```text
Vendor/C2PA/C2PAC.xcframework/          # Official universal macOS c2pa-rs v0.92.5 C-FFI binary framework
Sources/
├── CobaltypeCore/
│   ├── Models/
│   │   ├── ImageFormat.swift            # Formats, UTIs, alpha/lossy/compress/convert capabilities
│   │   ├── MetadataPolicy.swift         # Privacy vs Provenance separation, PNG iTXt/tEXt/zTXt & XMP/C2PA scanner
│   │   ├── CompressionOptions.swift     # CompressionMode, SizeUnit, CompressionOptions (+ MetadataPolicy)
│   │   ├── CompressionResult.swift      # FidelityTier, QualityReport, CompressionResult, SourceImageInfo (bitDepth/P3/HDR/C2PA)
│   │   └── TransformOptions.swift       # RGB8Color, ResizeOptions, ConvertOptions, TransformOptions, CropRects
│   ├── Encoders/
│   │   ├── ImageLoader.swift            # ImageIO load, ImageWorkSurface, EXIF upright bake, straight RGBA8, wide-gamut/HDR inspect
│   │   ├── JPEGLosslessStripper.swift   # Zero-DCT-reencode JPEG marker stripper (keeps ICC_PROFILE, Adobe APP14, orientation)
│   │   ├── PNGEncoder.swift             # Pure-Swift + zlib-9 PNG encoder (+ preserved provenance text chunks)
│   │   ├── ColorQuantizer.swift         # RGBA Median-Cut + weighted K-Means + clamped serpentine Floyd-Steinberg dithering
│   │   ├── ImageIOEncoder.swift         # Native JPEG/PNG/HEIC/AVIF/TIFF/BMP encoder with ICC & MetadataPolicy filtering
│   │   └── ImageResizer.swift           # Accelerate vImage Lanczos with premultiply -> scale -> unpremultiply alpha safety
│   ├── Metrics/
│   │   ├── QualityMetrics.swift         # Bit-exact check + 8x8 windowed YCbCr(+A) SSIM & PSNR
│   │   └── QualityLab.swift             # Explicit alignment modes, MSE/RMSE/Sobel edge/color/alpha/ICC/HDR/OCR retention, difference heatmap
│   ├── Engine/
│   │   ├── CompressionEngine.swift      # 3-stage best-effort lossless target-size orchestrator
│   │   ├── ImageOperationsEngine.swift  # Resize, Convert, and exact pixel Rotate/Flip/Crop orchestrator
│   │   ├── SmartOptimizer.swift         # Multi-objective hard/soft constraint solver + Pareto front + infeasibility diagnostics
│   │   └── ContentAwareCompressor.swift # Spatial importance weight map (OCR/faces/foreground/Sobel edges) + weighted SSIM search
│   ├── Privacy/
│   │   └── PrivacyRedactEngine.swift    # Local Vision OCR/face/barcode + credential/PII/custom rules, irreversible overwrite, 2nd-pass verify
│   ├── Vision/
│   │   ├── VisionExecutionQueue.swift   # CobaltypeBlockingExecutor (non-cooperative GCD offload) + serialized single-request Vision queue
│   │   ├── SubjectCutoutEngine.swift    # macOS 14+ VNGenerateForegroundInstanceMaskRequest multi-instance cutout, edge/brush refine, bg replace
│   │   └── SmartCropEngine.swift        # Vision face + foreground + saliency + OCR smart framing + safe pad/extend fallbacks
│   ├── Studio/
│   │   ├── EditorialStudioEngine.swift  # Magazine-grade screenshot/product framing (6 presets, 3 chromes, CoreText header/footer, JSON templates)
│   │   └── PlatformPackEngine.swift     # Overridable JSON platform presets + parallel multi-spec export + macOS AppIcon.icns & Web favicons
│   ├── Animation/
│   │   └── FrameInspectorEngine.swift   # GIF89a/APNG/WebP full compositing (disposal/offsets/alpha), bounded LRU cache, Contact Sheet, edit/re-encode
│   ├── Forensics/
│   │   ├── AIAttribution.swift          # Distinct tools, model names and visible OCR hints
│   │   ├── AIGCMetadata.swift           # GB 45438-2025 producer/distributor claims and parsing limits
│   │   └── AIForensicsEngine.swift      # EXIF/SD/ComfyUI, c2pa-rs, AIGC, OCR, vDSP and manual SynthID check
│   ├── Recipe/
│   │   ├── RecipeModels.swift           # Versioned JSON Recipe schema, conditions, branches, 4 built-in templates, dry-run & telemetry models
│   │   ├── RecipeEngine.swift           # In-memory pipeline runner, validation, dry-run, cancellation & branch orchestration
│   │   └── RecipeFullDelegate.swift     # Connects all 14 step kinds into RecipeEngine
│   └── Service/
│       ├── ByteSizeParser.swift         # Parses "500KB", "1.5MB", "200K", "512000B" -> Int bytes
│       ├── ImageProcessingService.swift # Core single/batch disk I/O & reports
│       └── WorkstationService.swift     # Unified v2.0 workstation disk I/O & Codable reports shared by CLI & MCP
├── CobaltypeMCP/
│   ├── JSONValue.swift                  # Sendable Codable dynamic JSON value
│   ├── MCPServer.swift                  # JSON-RPC 2.0 MCP server (v2.1.0, 18 tools) + stdio framing
│   └── MCPWorkstationTools.swift        # 10 task-oriented v2.0 workstation MCP tool schemas & handlers
├── CobaltypeMCPExecutable/
│   └── CobaltypeMCPMain.swift            # Dedicated `cobaltype-mcp` binary entrypoint
├── CobaltypeCLI/
│   ├── CobaltypeCLI.swift                # Core CLI entrypoint & commands (compress, resize, convert, transform, inspect, formats, mcp)
│   └── CobaltypeCLIWorkstation.swift     # 10 workstation CLI subcommands (redact, cutout, studio, smart-crop, pack, optimize, quality, forensics, frames, run)
└── CobaltypeApp/
    ├── CobaltypeApp.swift                # @main SwiftUI App, menu commands, Finder/Dock URL open delegate
    ├── DesignSystem/LiquidGlassKit.swift # Editorial Blue & White tokens & crisp geometry controls (DESIGN_SPEC.md)
    ├── State/
    │   ├── WorkspaceViewModel.swift     # @Observable @MainActor state driving all 12 GUI modules
    │   └── WorkstationViewModelActions.swift # Async/cancellable workstation actions offloaded via CobaltypeBlockingExecutor
    └── Views/                           # MainWindowView, SidebarView, DropZoneView, ImageCompareCanvas, CropTransformCanvas, InspectorPanelView, WorkstationCanvases, WorkstationInspectorViews, Components/
Tests/CobaltypeAppTests/WorkspaceTests.swift  # Workspace output, scan and selection tests (4 tests)
Tests/CobaltypeCoreTests/
├── AIGCMetadataTests.swift              # Local declarations, role separation, limits and OCR markers (6 tests)
├── LocalizationTests.swift              # Language resolution, catalog parity and interpolation (3 tests)
├── CompressionEngineTests.swift         # Compression engine unit tests (13 tests)
├── MCPAndServiceTests.swift             # Core + all 18 MCP tools + 4K P3 wide-gamut & Core/MCP parity tests (8 tests)
├── Phase1CoreTests.swift                # MetadataPolicy, QualityLab, SmartOptimizer, RecipeEngine (5 tests)
├── Phase2EnginesTests.swift             # PrivacyRedact, SubjectCutout, EditorialStudio, FrameInspector, live C2PA Forensics (5 tests)
└── Phase3And4Tests.swift                # SmartCrop, PlatformPack + AppIcons, ContentAwareCompressor, Full RecipeEngine (4 tests)
```

---

## 4. Technical Invariants & Pitfalls (Read Before Editing Code)

1. **Never name a type `RGBColor`**: macOS `AppKit` transitively imports Carbon `Quickdraw.h` (`struct RGBColor`). Always use `RGB8Color`.
2. **Straight vs. Premultiplied Alpha**: `LoadedImage.rgbaPixels` is ALWAYS **straight RGBA8**. Before Lanczos resampling (`ImageResizer`), pixels MUST be premultiplied and un-premultiplied afterward.
3. **Swift 6 Cooperative Pool & Apple Vision / AV1EncoderSW**:
   - NEVER block Swift Concurrency's fixed-width cooperative thread pool with synchronous `VNImageRequestHandler.perform`, `NSLock`, or `AV1EncoderSW`.
   - Always offload blocking C/ObjC Vision/ImageIO/C2PA work via `CobaltypeBlockingExecutor.run { ... }` (dedicated concurrent GCD queue) and serialize Vision calls via `VisionExecutionQueue` (dedicated serial GCD queue performing one `VNRequest` per `perform([req])` call).
4. **EXIF Orientation & JPEG Segments**: `ImageLoader.load` bakes EXIF orientation into upright pixels; `JPEGLosslessStripper` preserves `APP2/ICC_PROFILE`, `APP14/Adobe`, and injects a 44-byte EXIF orientation segment when `orientation != 1`.
5. **Privacy vs. Provenance Metadata**: Never blindly wipe all metadata when provenance preservation is requested. Credentials in `PrivacyRedactEngine` MUST default to irreversible solid fill (`forceSolidForCredentials = true`) and MUST NEVER leak raw secrets into logs, CLI stdout/stderr, or MCP JSON responses.
6. **Honesty Boundaries**:
   - Never classify high SSIM as `mathematical_lossless` (only bit-exact same-resolution equality qualifies).
   - Never silently compare mismatched resolutions without explicit `ResolutionAlignmentMode`.
   - Treat `audit.aigc_layer.records` as editable claims. Labels 1, 2 and 3 mean declared, possible and suspected. Keep producer and distributor separate. The SynthID link is for manual use only.
   - Never fabricate SynthID watermark results or upload local files without explicit opt-in; report `.unavailable` honestly.
   - Never claim "no AI evidence = human-made" or copy invalidated C2PA signatures onto edited outputs.
7. **MCP Stdio Discipline**: `stdout` is strictly single-line JSON-RPC 2.0 responses terminated by `\n` (flushed via `fflush(stdout)`). Diagnostics go to `stderr` only; notifications emit zero output; never return large Base64 images in default MCP responses.
8. **Swift 6 / macOS APFS**: Keep SwiftPM executable names case-insensitively distinct (`CobaltypeApp`, `cobaltype`, `cobaltype-mcp`); never name a `@main` file `main.swift`.

---

## 5. MCP Server Reference (18 Tools, v2.1.0)

- **Binaries**: `dist/bin/cobaltype-mcp` (args `[]`) or `dist/bin/cobaltype` (args `["mcp"]`).
- **Transport**: stdio newline-delimited JSON-RPC 2.0 (`2025-03-26`, `2024-11-05`).

| Tool | Intent | Key Arguments |
| --- | --- | --- |
| `inspect_image` | Dimensions, bytes, format, alpha, bit-depth, P3/HDR, frame count, C2PA/privacy/provenance flags | `path` |
| `compress_image` | Target size (minimum 512 B, check `reached_target`) or strict pixel losslessness | `input_path`, `target_size`/`target_bytes`, `mode`, `format`, `allow_resizing` |
| `compress_batch` | Parallel batch compression | `input_paths`, `output_dir`, `target_size`, `recursive` |
| `resize_image` | Lanczos scaling / max edge / fit-fill-stretch | `input_path`, `width`/`height`/`scale`/`max_long_edge`, `fit` |
| `convert_image` | Convert format (PNG/JPEG/HEIC/AVIF/TIFF/BMP) | `input_path`, `target_format`, `quality`, `background_color` |
| `transform_image` | Exact pixel rotate (0/90/180/270), flip, crop | `input_path`, `rotate`, `flip_horizontal`, `flip_vertical`, `crop`/`aspect_ratio` |
| `batch_process` | Parallel batch resize/convert/transform | `operation`, `input_paths`, `output_dir` |
| `list_supported_formats` | Discover formats, C2PA SDK, Vision & host capabilities | `{}` |
| `redact_image` | Local OCR/face/barcode privacy scan, irreversible pixel redaction & 2nd-pass audit | `input_path`, `mode` (`scan`/`redact`), `style`, `custom_keywords`, `manual_regions`, `verify` |
| `cutout_subject` | macOS 14+ foreground subject detect / mask / cutout / background replace / trim | `input_path`, `mode` (`detect`/`cutout`), `instances`, `background`, `edge_shift`, `edge_feather`, `trim_transparent` |
| `render_studio_asset` | Editorial Blue & White magazine framing & JSON template rendering | `input_path`, `preset`, `chrome`, `title`, `subtitle`, `badge`, `brand`, `padding`, `template_path` |
| `smart_crop_image` | Vision subject-aware framing with non-truncating extreme-aspect fallbacks | `input_path`, `mode` (`detect`/`crop`), `aspect_ratio`, `width`, `height`, `priority`, `anchor_x`/`anchor_y`, `fallback` |
| `export_platform_pack` | List overridable platform presets, parallel multi-spec export, or macOS `AppIcon.icns` + Web icons | `input_path`, `output_dir`, `presets`, `generate_app_icons`, `list_presets`, `custom_config_path` |
| `optimize_image` | Multi-objective hard/soft constraint solver, Pareto front, infeasibility diagnostics & Content-Aware mode | `input_path`, `max_size`/`max_bytes`, `min_ssim`, `min_psnr`, `allowed_formats`/`format`, `content_aware`, `allow_resizing` |
| `audit_quality` | Explainable SSIM/PSNR/MSE/edge/color/alpha/ICC/HDR/OCR audit + difference heatmap PNG | `reference_path`, `candidate_path`, `alignment`, `evaluate_ocr`, `heatmap_output_path`, `min_ssim` |
| `audit_provenance` | AI provenance (metadata, C2PA verification, GB 45438-2025, visible OCR, vDSP, manual SynthID link) | `path`, `allow_online_cert_checks`, `run_watermark_ocr`, `run_statistical_clues` |
| `inspect_or_extract_animation` | GIF/APNG/WebP timeline inspection, full-composited frame extract, AI Contact Sheet, or edit/re-encode | `input_path`, `action` (`inspect`/`extract_frames`/`contact_sheet`/`edit`), `output_path`/`output_dir`, `indices` |
| `run_pipeline` | List templates, validate, dry-run, or run single/batch in-memory JSON Recipe pipelines | `action` (`list_templates`/`validate`/`dry_run`/`run`), `template_id`/`recipe_path`/`recipe_json`, `input_path`/`input_paths` |

---

## 6. CLI Reference (`dist/bin/cobaltype`, v2.1.0)

### Exit Codes
- `0` — Success
- `1` — Runtime / I/O / decode / encode error (or any batch item failed)
- `2` — Invalid CLI flags or missing required arguments
- `3` — `compress --strict-target` or `optimize` could not satisfy hard constraints (infeasible)

### Commands Summary
```bash
cobaltype compress   <input...> [-t 500KB | --lossless] [-f original|auto|jpeg|png|heic|avif] [--strict-target] [--json]
cobaltype resize     <input...> [-w W] [-H H] [-s 50%] [--max-edge N] [--fit fit|fill|stretch] [--no-upscale] [--json]
cobaltype convert    <input...> --to <jpeg|png|heic|avif|tiff|bmp> [--quality 0.90] [--bg #FFFFFF] [--json]
cobaltype transform  <input...> [--rotate 0|90|180|270] [--flip-h] [--flip-v] [--crop x,y,w,h] [--aspect 1:1] [--json]
cobaltype redact     <input> [--scan-only] [--style solid|mosaic|blur] [--keywords k1,k2] [--region x,y,w,h] [-o out] [--json]
cobaltype cutout     <input> [--detect-only] [--instances 1,2] [--bg transparent|#FFFFFF|gradient:c1,c2,135] [--trim] [-o out] [--json]
cobaltype studio     <input> [--preset editorial_blue_white|pure_white|porcelain_gray|midnight_dark|editorial_grid|cobalt_gradient] [--chrome macos_window|borderless|product_showcase] [--title T] [-o out] [--json]
cobaltype smart-crop <input> [--detect-only] [--aspect 1:1] [-w W -H H] [--priority balanced|faces|subject|text] [--fallback auto_safe|pad_canvas|extend_backdrop|crop_only] [-o out] [--json]
cobaltype pack       <input> [--list-presets] [--presets id1,id2] [--app-icons] [-d out_dir] [--config path.json] [--json]
cobaltype optimize   <input> [--max-size 500KB] [--min-ssim 0.97] [--formats png,jpeg,heic] [--content-aware] [--no-resize] [-o out] [--json]
cobaltype quality    <ref> <cand> [--alignment strict_exact|upscale_candidate|downscale_reference] [--ocr] [--heatmap out.png] [--min-ssim 0.96] [--json]
cobaltype forensics  <input> [--allow-online] [--no-watermark-ocr] [--no-stats] [--json]
cobaltype frames     <inspect|extract|contact-sheet|edit> <input> [-o out | -d dir] [--indices 0,5] [--speed 2.0] [--json]
cobaltype run        [--list-templates] [--template id | --recipe file.json] [--validate | --dry-run] <input...> [-o out | -d dir] [--json]
cobaltype inspect    <input...> [--json]
cobaltype formats    [--json]
cobaltype mcp
```
