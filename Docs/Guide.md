# Cobaltype · 钴印使用指南

[返回首页](../README.md) · [界面图集](Gallery.md) · [下载正式版](https://github.com/iLrs9935/Cobaltype/releases/latest) · [功能审计](../AUDIT.md)

## 从源码构建

使用带有 Swift 6 的 Xcode 或 Command Line Tools，在 Mac 上运行以下命令。官方 `c2pa-rs v0.92.5` 通用库及其许可证随源码提供，无需安装其他图像处理工具。

```bash
git clone https://github.com/iLrs9935/Cobaltype.git
cd Cobaltype
./Scripts/build_app.sh
open dist/Cobaltype.app
```

| 语言 | 使用方法 |
| --- | --- |
| 简体中文 | 点击工具栏的地球图标切换语言。默认跟随系统，选择会自动保存。 |
| 繁體中文 | 在工具列點選地球圖示切換語言。預設跟隨系統，會記住你的選擇。 |
| English | Build on macOS 14+ with Swift 6. Use the globe in the toolbar to switch languages. The app remembers your choice. |
| 日本語 | macOS 14 以降と Swift 6 でビルドできます。ツールバーの地球アイコンから表示言語を変更すると、次回の起動時にも設定が引き継がれます。 |

```bash
dist/bin/cobaltype --lang zh-Hans --help
dist/bin/cobaltype --lang zh-Hant help compress
dist/bin/cobaltype --lang en inspect photo.jpg --json
dist/bin/cobaltype --lang ja help redact
```

CLI 可在子命令前使用 `--lang`。CLI 和 MCP 进程也可设置环境变量 `COBALTYPE_LANG`。命令、工具名、JSON 键和枚举值保持稳定。MCP 工具定义使用英语。更改显示语言不会改变 OCR 的识别语言。

## 功能索引

### CORE · 基础精确处理
1. **图片压缩 + 多目标约束优化（Smart Optimizer）+ 内容感知压缩（Content-Aware）**
   - 按目标体积在画质和文件大小之间取舍（零重编码 JPEG 元信息剥离、PNG 精确调色板 + zlib-9、HEIC/AVIF 品质二分、RGBA 调色板量化 + 限幅抖动、Lanczos 自适应缩放）。
   - **Smart Optimizer**：支持硬约束（最大体积、最小分辨率、最低 SSIM/PSNR、格式集合、保留透明与来源元数据）与 **Pareto 非支配前沿**，不可行时诚实返回冲突诊断与折中建议。
   - **Content-Aware Compression**：识别文字、人脸、前景主体与工程细线条，以加权 SSIM 在固定体积预算下优先保护关键视觉信息清晰度。
2. **尺寸调整（Resize）**：指定宽高（`fit`/`fill`/`stretch`）、百分比、最长边、不放大原图，缩放前后自动预乘/解预乘 Alpha 以减少黑晕。
3. **格式转换（Convert）**：输入支持 JPEG/PNG/HEIC/AVIF/WebP/TIFF/BMP/GIF/RAW，输出支持 PNG/JPEG/HEIC/AVIF/TIFF/BMP，支持 Display P3 等 ICC 配置，实际编解码能力取决于系统和目标格式。
4. **裁剪与旋转 + 主体感知智能构图（Smart Crop）**：零插值 90/180/270° 像素旋转、翻转、交互式裁剪，并融合 Vision 人脸 + 前景主体 + 视觉显著性 + 文字保护自动构图，极端比例提供零截断留白/延展画布回退方案。

### STUDIO · 智能创作与资产生产
5. **隐私脱敏（Privacy Redact）**：全本地中英文 Vision OCR + 人脸 + 条码/二维码 + API Key / Token / 私钥 / 邮箱 / 手机 / 身份证 / 银行卡 / IP / 车牌 / 自定义敏感词扫描；敏感凭证默认**不可逆实心纯色像素覆写**（拒绝仅叠加蒙版或弱模糊），剥离 GPS/设备序列号等隐私元数据，执行**输出后二次 OCR 复核**，检测报告隐藏命中的敏感原文。自动检测可能遗漏，发布前请检查成片。
6. **智能抠图（Subject Cutout）**：基于 macOS 14+ 原生 `VNGenerateForegroundInstanceMaskRequest` 的本地单/多前景实例抠图，支持透明/Alpha 蒙版/原图切换、边缘收缩与羽化、交互式修补笔触、透明/纯色/蓝白渐变/自定义图背景替换与自动裁切透明边距。
7. **杂志精装（Editorial Studio）**：蓝白时尚杂志风视觉精装引擎，内置 6 套精装模板与 3 种画框（macOS 窗口 / 简洁无边框 / 产品展示框），支持刊号、标题、副标题、品牌与 Logo 排版，以及 JSON 模板导入导出。
8. **多规格资产包（Platform Pack）**：单图一次 Vision 感知后并行导出小红书、微信公众号、X、GitHub、OG Image 等多平台规格（通过可覆盖的 `~/.config/cobaltype/platform_presets.json` 独立管理），并支持一键生成全套 macOS `AppIcon.iconset` / `AppIcon.icns` 与 Web Favicon。

### AUDIT · 审核、动态图与自动化流水线
9. **动态图逐帧（Frame Inspector）**：原生解析 GIF89a / APNG / Animated WebP 的局部帧偏移、Alpha 混合、Disposal Method 与可变帧时长，提供 LRU 缓存、完整合帧播放/倍速/单帧原分辨率导出/复制、面向 AI Agent 优化的 **Contact Sheet 逐帧总览图**，以及删帧/重排/变速重编码（GIF / APNG）。
10. **质量实验室（Quality Lab）**：区分数学无损（Bit-Exact）、视觉近无损与有损处理，强制显式分辨率对齐基准，提供 SSIM / PSNR / MSE / 像素差异热力图 / 局部失真热点 / Sobel 边缘保留率 / 色彩与透明偏移 / 位深与广色域检查 / Vision OCR 文字保留率审核。
11. **AI 来源审核（AI Forensics）**　检查可编辑元数据、C2PA 签名和文件绑定、AIGC 生成与传播声明、可见水印及辅助统计，并提供 SynthID 手动验证入口。
12. **配方流水线（Recipe Engine）**：带版本号的 JSON 内存级图像处理流水线，单次执行串联多步骤仅在末端编码，支持条件守卫、分支输出、合法性校验、Dry-Run 计划预演、内置 4 套生产配方与批量执行。

---

## 如何读懂 AI 来源审核

尽量导入平台直接下载的原图。截图、转发或重新压缩后，元数据可能已经丢失。没有发现线索，仍无法确定图片由人创作。

- **文件声明**　按 [GB 45438—2025 附录 E](https://www.xiongan.gov.cn/20250617/99e8309670814bdba91b3bcbfaca4e6c/2025061799e8309670814bdba91b3bcbfaca4e6c_38598ff9004470443c9195f1655adb29a0.pdf#page=17) 读取 AIGC 数据。标签 `1` 表示文件声明属于 AI 生成合成内容，`2` 表示可能，`3` 表示疑似。支持 PNG 文本、[JPEG APP11](https://docs.volcengine.com/docs/jimeng-ai/dream-text-to-image30-interface-documentation?lang=en)、JPEG 注释、XMP、EXIF 用户注释和 TIFF 描述中的相应 JSON。此功能不作合规认证。
- **生成与传播**　生成服务方和制作编号描述生成环节，传播服务方和传播编号描述分发环节。平台可能只写入编码。钴印会保留未知编码，并提示多条声明之间的差异。模型名、可见的即梦、可灵、豆包等文字均为线索，无法独立确认平台身份。
- **凭证与水印**　C2PA 使用 `c2pa-rs` 单独验证签名、文件绑定和签发者信任。可编辑声明和可见文字不享有该信任。查看 [Google SynthID](https://deepmind.google/models/synthid/) 时，点击报告底部的链接会打开[官方页面](https://synthid.com/)，由你决定是否向 Google 提交图片。钴印不会传入文件或路径，也不会取回验证结果。启用 C2PA 联机检查不会启用 SynthID 检测。
- **CLI 和 MCP**　`forensics --json` 与 `audit_provenance` 都返回 `audit.aigc_layer.records`。查看 `label`、`content_producer`、`produce_id`、`content_propagator`、`propagate_id` 与 `source`。报告只记录预留码是否存在。分享报告前请检查编号、提示词和本地路径。`watermark_layer` 中的 `google_synthid_image` 返回 `unavailable`，`manual_verification_url` 仅供手动打开。

## 构建产物

构建脚本为当前 Mac 的架构编译并做本地临时签名（ad hoc），未做 Apple 公证。应用位于 `dist/Cobaltype.app`。独立使用命令行工具时，请保留整个 `dist/bin/` 目录及其动态库和语言资源。应用包内的副本位于 `Contents/Resources/bin/`。构建不会修改全局 `PATH` 或安装后台服务。

## 命令行工具 (`dist/bin/cobaltype`)

图像处理子命令支持 `--json`。退出码 `0` 表示成功，`1` 表示运行或读写失败，`2` 表示参数错误，`3` 表示严格体积目标或优化硬约束未满足。

- `compress --lossless` 要求同分辨率逐像素一致。无法满足时返回错误。目标体积模式最低接受 512 B，使用 `--strict-target` 时请检查退出码和 `reached_target`，未达标也可能输出最小候选文件。
- 批量缩放等操作自动命名时，同名文件会追加数字。显式指定 `-o` 或原位写入时，目标文件可能被替换。

```bash
# 压缩 / 多目标约束优化 / 内容感知压缩
dist/bin/cobaltype compress photo.jpg -t 500KB --json
dist/bin/cobaltype optimize ui.png --max-size 120KB --min-ssim 0.96 --content-aware --formats png,jpeg -o ui_opt --json

# 隐私扫描与不可逆脱敏（含二次 OCR 复核）
dist/bin/cobaltype redact screenshot.png --keywords "内部代号,ProjectX" -o clean.png --json

# 原生智能抠图 / 杂志风精装 / 主体感知裁剪 / 多平台资产包 & AppIcon
dist/bin/cobaltype cutout product.jpg --bg "#FFFFFF" --trim -o product_white.png --json
dist/bin/cobaltype studio clean.png --preset editorial_blue_white --chrome macos_window --title "Cobaltype v2.1" -o card.png --json
dist/bin/cobaltype smart-crop photo.jpg --aspect 3:4 --priority faces -o portrait.jpg --json
dist/bin/cobaltype pack hero.jpg --presets xiaohongshu_3x4,wechat_cover,x_post_16x9,og_image -d ./social --json
dist/bin/cobaltype pack logo.png --app-icons -d ./icons --json

# 质量审核 / AI 来源与 C2PA 审核 / 动态图 Contact Sheet / 内存级配方流水线
dist/bin/cobaltype quality orig.png out.jpg --ocr --heatmap diff.png --json
dist/bin/cobaltype forensics sample.jpg --json
dist/bin/cobaltype frames contact-sheet demo.gif -o sheet.png --json
dist/bin/cobaltype run --template screenshot_delivery screenshot.png -o deliverable.png --json
```

---

## MCP Server（18 个面向任务的业务工具）

将应用放在 `/Applications` 时可使用以下配置。若保留在构建目录，请将 `command` 改为 `dist/bin/cobaltype-mcp` 的绝对路径。

遵循标准 **Model Context Protocol (JSON-RPC 2.0 over stdio)**，兼容 `2025-03-26` 与 `2024-11-05`：

```json
{
  "mcpServers": {
    "cobaltype": {
      "command": "/Applications/Cobaltype.app/Contents/Resources/bin/cobaltype-mcp",
      "args": []
    }
  }
}
```

暴露 18 个精简业务工具：`inspect_image`、`compress_image`、`compress_batch`、`resize_image`、`convert_image`、`transform_image`、`batch_process`、`list_supported_formats`、`redact_image`、`cutout_subject`、`render_studio_asset`、`smart_crop_image`、`export_platform_pack`、`optimize_image`、`audit_quality`、`audit_provenance`、`inspect_or_extract_animation`、`run_pipeline`。详见 [AGENTS.md](../AGENTS.md)。

---

## 运行全量测试套件（48 项测试，适用于 Command Line Tools 环境）

```bash
swift test -c release --disable-xctest --enable-swift-testing \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -F -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/usr/lib
```
