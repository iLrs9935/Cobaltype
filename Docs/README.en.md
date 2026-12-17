<p align="center"><a href="../README.md">简体中文</a> &nbsp; · &nbsp; <a href="README.zh-Hant.md">繁體中文</a> &nbsp; · &nbsp; <strong>English</strong> &nbsp; · &nbsp; <a href="README.ja.md">日本語</a></p>

<img src="Cover.jpg" alt="Cobaltype · 钴印" width="100%">

<p align="center">A native Mac app for compressing photos, redacting screenshots and exporting multiple sizes. All three workflows run locally.</p>

<p align="center">
  <strong><a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/Cobaltype-2.1.0-macOS-universal.dmg">Download for Mac ↓</a></strong> &nbsp; · &nbsp;
  <a href="Gallery.md">Screenshots</a> &nbsp; · &nbsp;
  <a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/Cobaltype-2.1.0-CLI-MCP-macOS-universal.zip">CLI + MCP</a> &nbsp; · &nbsp;
  <a href="https://github.com/iLrs9935/Cobaltype/releases/tag/v2.1.0">v2.1.0</a>
  <br><sub>macOS 14+ &nbsp; · &nbsp; Apple Silicon &amp; Intel &nbsp; · &nbsp; <a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/SHA256SUMS.txt">SHA-256</a></sub>
</p>

Open the DMG and drag Cobaltype to Applications. Use the globe in the toolbar to change languages. This build is ad hoc signed and has not been notarized by Apple. macOS may block the first launch.

[![Cobaltype · English · 2.13 MB → 200 KB](Screenshots/compress-en.jpg)](Screenshots/compress-en.jpg)

**2.13 MB → 200 KB** &nbsp; This PNG became a JPEG at the original 1536 × 1024 resolution, reducing file size by 90.8%. Drag the divider in the app to compare feather detail. [Try the sample image](https://raw.githubusercontent.com/iLrs9935/Cobaltype/main/Docs/Samples/Kingfisher.png)

## Inside the app

<table>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/cutout.jpg"><img src="Screenshots/cutout.jpg" alt="Subject cutout" width="100%"></a>
    <br><strong>Subject cutout</strong><br>Check a subject against transparency.
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/provenance.jpg"><img src="Screenshots/provenance.jpg" alt="AI & provenance" width="100%"></a>
    <br><strong>AI & provenance</strong><br>Check producer and distributor claims, visible watermarks and C2PA signatures. <a href="#limits-of-ai-provenance-checks">See limitations</a>
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/lossless.jpg"><img src="Screenshots/lossless.jpg" alt="Lossless image compression" width="100%"></a>
    <br><strong>Lossless image compression</strong><br>Preserve dimensions and verify every decoded pixel.
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/alpine-studio.jpg"><img src="Screenshots/alpine-studio.jpg" alt="Editorial Studio" width="100%"></a>
    <br><strong>Editorial Studio</strong><br>Add a title, frame and byline.
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/quality.jpg"><img src="Screenshots/quality.jpg" alt="Quality Lab" width="100%"></a>
    <br><strong>Quality Lab</strong><br>Locate changes with a difference heatmap.
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/frames.jpg"><img src="Screenshots/frames.jpg" alt="Frame Inspector" width="100%"></a>
    <br><strong>Frame Inspector</strong><br>Step through a GIF and export a frame.
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/resize.jpg"><img src="Screenshots/resize.jpg" alt="Resize" width="100%"></a>
    <br><strong>Resize</strong><br>Scale images by dimensions, percentage or longest edge.
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/convert.jpg"><img src="Screenshots/convert.jpg" alt="Convert" width="100%"></a>
    <br><strong>Convert</strong><br>Preview conversions between PNG, JPEG, HEIC and more.
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/crop.jpg"><img src="Screenshots/crop.jpg" alt="Crop & rotate" width="100%"></a>
    <br><strong>Crop & rotate</strong><br>Frame a subject, rotate the image or flip it.
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/redacted.jpg"><img src="Screenshots/redacted.jpg" alt="Privacy redaction" width="100%"></a>
    <br><strong>Privacy redaction</strong><br>Scan locally and mark missed details by hand.
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/platform.jpg"><img src="Screenshots/platform.jpg" alt="Platform packs" width="100%"></a>
    <br><strong>Platform packs</strong><br>Export cover images, social cards and app icons.
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/delivery.jpg"><img src="Screenshots/delivery.jpg" alt="Recipes" width="100%"></a>
    <br><strong>Recipes</strong><br>Chain redaction, framing, compression and quality checks.
  </td>
</tr>
</table>

**[All 12 modules · 17 screenshots →](Gallery.md)**

## Limits of AI provenance checks

> [!IMPORTANT]
> **Finding no signs of AI use does not prove human authorship.** Even if the original was clearly marked as AI-generated, Cobaltype may be unable to identify the source of a processed copy.

- **Website compression or format conversion** can strip AIGC declarations and Content Credentials from the file.
- **Cropping or taking a screenshot** can leave a visible watermark outside the frame. Screenshots can also lose the original file’s provenance metadata.
- **Editing and re-exporting in professional imaging software** can rewrite metadata or prevent the original C2PA signature from validating.

Use the original file downloaded directly from the platform whenever possible. Cobaltype reads GB 45438—2025 AIGC declarations and looks for visible references to Jimeng, Kling, Doubao and other tools. Both can be edited, so neither alone proves which tool generated the image. Check Google’s invisible watermark manually at [SynthID](https://synthid.com/).

**Provenance works best when people disclose the source in good faith.** It cannot reliably expose every attempt to hide it. The fight to keep information about AI-generated content trustworthy and secure never ends.

## CLI and MCP

The app bundles a CLI and 18 MCP tools. Save the sample in your working directory to reproduce the compression and quality check.

```bash
cli=/Applications/Cobaltype.app/Contents/Resources/bin/cobaltype
"$cli" --lang en compress Kingfisher.png -t 200KB -f jpeg -o bird.jpg
"$cli" --lang en quality Kingfisher.png bird.jpg --heatmap diff.png
"$cli" --lang en forensics Kingfisher.png --json
```

[MCP JSON](../mcp-config.example.json) · [CLI & MCP Reference](../AGENTS.md) · [Build guide (中文)](Guide.md) · [Audit and limitations (中文)](../AUDIT.md)

Processing is offline by default. Online C2PA certificate checks are opt-in. Review redactions before sharing.
