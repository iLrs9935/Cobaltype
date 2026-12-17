<p align="center"><strong>简体中文</strong> &nbsp; · &nbsp; <a href="Docs/README.zh-Hant.md">繁體中文</a> &nbsp; · &nbsp; <a href="Docs/README.en.md">English</a> &nbsp; · &nbsp; <a href="Docs/README.ja.md">日本語</a></p>

<img src="Docs/Cover.jpg" alt="Cobaltype · 钴印" width="100%">

<p align="center">钴印是一款原生 Mac 图像工具。压缩照片、遮盖截图中的隐私信息、批量导出不同尺寸，全程可在本机完成。</p>

<p align="center">
  <strong><a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/Cobaltype-2.1.0-macOS-universal.dmg">下载 Mac 版 ↓</a></strong> &nbsp; · &nbsp;
  <a href="Docs/Gallery.md">界面图集</a> &nbsp; · &nbsp;
  <a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/Cobaltype-2.1.0-CLI-MCP-macOS-universal.zip">CLI + MCP</a> &nbsp; · &nbsp;
  <a href="https://github.com/iLrs9935/Cobaltype/releases/tag/v2.1.0">v2.1.0</a>
  <br><sub>macOS 14+ &nbsp; · &nbsp; Apple Silicon &amp; Intel &nbsp; · &nbsp; <a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/SHA256SUMS.txt">SHA-256</a></sub>
</p>

打开 DMG，将 Cobaltype 拖入「应用程序」。点击工具栏的地球图标可切换语言。此版本使用临时签名，未经 Apple 公证。macOS 可能会拦截首次启动。

[![Cobaltype · 简体中文 · 2.13 MB → 200 KB](Docs/Screenshots/compress-zh-Hans.jpg)](Docs/Screenshots/compress-zh-Hans.jpg)

**2.13 MB → 200 KB** &nbsp; 这张翠鸟图片从 PNG 转为 JPEG，保留了原始尺寸 1536 × 1024，文件缩小了 90.8%。拖动画布分隔线，可以对比羽毛细节。 [试用这张示例图](https://raw.githubusercontent.com/iLrs9935/Cobaltype/main/Docs/Samples/Kingfisher.png)

## 工作台一览

<table>
<tr>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/cutout.jpg"><img src="Docs/Screenshots/cutout.jpg" alt="智能抠图" width="100%"></a>
    <br><strong>智能抠图</strong><br>分离主体，检查透明边缘。
  </td>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/provenance.jpg"><img src="Docs/Screenshots/provenance.jpg" alt="AI 来源审核" width="100%"></a>
    <br><strong>AI 来源审核</strong><br>区分声明中的生成方与传播方，检查可见水印和 C2PA 签名。<a href="#ai-来源审核的限制">查看审核限制</a>
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/lossless.jpg"><img src="Docs/Screenshots/lossless.jpg" alt="图片无损压缩" width="100%"></a>
    <br><strong>图片无损压缩</strong><br>保持原始尺寸，逐像素核对压缩结果。
  </td>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/alpine-studio.jpg"><img src="Docs/Screenshots/alpine-studio.jpg" alt="图文排版" width="100%"></a>
    <br><strong>图文排版</strong><br>为图片加上标题、边框和署名。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/quality.jpg"><img src="Docs/Screenshots/quality.jpg" alt="质量实验室" width="100%"></a>
    <br><strong>质量实验室</strong><br>用差异热力图定位压缩损失。
  </td>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/frames.jpg"><img src="Docs/Screenshots/frames.jpg" alt="动态图逐帧" width="100%"></a>
    <br><strong>动态图逐帧</strong><br>逐帧查看 GIF，提取需要的画面。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/resize.jpg"><img src="Docs/Screenshots/resize.jpg" alt="尺寸调整" width="100%"></a>
    <br><strong>尺寸调整</strong><br>按宽高、百分比或最长边批量缩放。
  </td>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/convert.jpg"><img src="Docs/Screenshots/convert.jpg" alt="格式转换" width="100%"></a>
    <br><strong>格式转换</strong><br>转换 PNG、JPEG、HEIC 等格式，预览输出效果。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/crop.jpg"><img src="Docs/Screenshots/crop.jpg" alt="裁剪与旋转" width="100%"></a>
    <br><strong>裁剪与旋转</strong><br>按比例构图，旋转或翻转画面。
  </td>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/redacted.jpg"><img src="Docs/Screenshots/redacted.jpg" alt="隐私脱敏" width="100%"></a>
    <br><strong>隐私脱敏</strong><br>本地扫描敏感信息，手动补选漏检区域。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/platform.jpg"><img src="Docs/Screenshots/platform.jpg" alt="多规格资产包" width="100%"></a>
    <br><strong>多规格资产包</strong><br>一次导出多种封面、分享图和应用图标。
  </td>
  <td width="50%" valign="top">
    <a href="Docs/Screenshots/delivery.jpg"><img src="Docs/Screenshots/delivery.jpg" alt="配方流水线" width="100%"></a>
    <br><strong>配方流水线</strong><br>将脱敏、排版、压缩和画质审核串成一套流程。
  </td>
</tr>
</table>

**[全部 12 个模块 · 17 张截图 →](Docs/Gallery.md)**

## AI 来源审核的限制

> [!IMPORTANT]
> **未检出 AI 痕迹，不能证明图片由人创作。** 即使原图带有明确的 AI 标识，经过以下处理后，钴印仍可能无法识别其来源。

- **网站压缩或转码**可能移除元数据中的 AIGC 声明和内容凭证。
- **裁剪或截图**可能截掉角落里的可见水印，截图也可能丢失原文件的来源信息。
- **用专业修图软件编辑并重新导出**可能改写元数据，或使原有的 C2PA 签名无法通过验证。

请尽量使用平台直接下载的原图。钴印能读取 GB 45438—2025 的 AIGC 声明，也能识别即梦、可灵、豆包等平台的文字线索。声明和文字都可能被改写，不能单凭它们认定生成平台。Google 隐形水印需自行前往 [SynthID](https://synthid.com/) 验证。

**防君子不防小人。** 来源标识有助于追溯主动披露的信息，却难以识破所有刻意隐瞒。AIGC 的信息与安全战，是一场永无止境的战争。

## 命令行与 AI 客户端

应用内置 CLI 和 18 个 MCP 工具。将示例图存到当前目录，就能用下面的命令复现压缩和画质检查。

```bash
cli=/Applications/Cobaltype.app/Contents/Resources/bin/cobaltype
"$cli" --lang zh-Hans compress Kingfisher.png -t 200KB -f jpeg -o bird.jpg
"$cli" --lang zh-Hans quality Kingfisher.png bird.jpg --heatmap diff.png
"$cli" --lang zh-Hans forensics Kingfisher.png --json
```

[MCP JSON](mcp-config.example.json) · [CLI & MCP Reference](AGENTS.md) · [构建与使用指南](Docs/Guide.md) · [功能审计与限制](AUDIT.md)

默认离线处理。C2PA 在线证书检查需手动启用。自动脱敏可能漏检，请在分享前复查。
