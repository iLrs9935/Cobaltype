# Cobaltype · 界面图集

[简体中文](../README.md) · [繁體中文](README.zh-Hant.md) · [English](README.en.md) · [日本語](README.ja.md)　 /　 [下载 Mac 版](https://github.com/iLrs9935/Cobaltype/releases/latest)

**12 个模块，17 张实机截图。** 以下画面来自 macOS 上运行的 Cobaltype 2.0.0。点击任意截图可查看大图。横幅、翠鸟和雪山素材由 ImageGen 生成，报名单使用虚构信息。

[压缩与画质](#compare) · [裁剪与排版](#create) · [隐私与来源](#review) · [批量交付](#publish) · [逐帧与自动化](#automate) · [四种语言](#languages)

<a name="compare"></a>

## 压缩与画质 · Compression & quality

**01　目标体积压缩**　将[翠鸟原图](Samples/Kingfisher.png)拖进窗口，选择 JPEG 和 200 KB。拖动分隔线，对比鸟喙和羽毛边缘。同一张图在这次测试中从 2.13 MB 缩小到约 200 KB，保留了 1536 × 1024 的分辨率。

[![原图与 200 KB JPEG 的滑动对比](Screenshots/compress-zh-Hans.jpg)](Screenshots/compress-zh-Hans.jpg)

**无损压缩 · Lossless compression**　同一张翠鸟原图，切换到纯无损优化后，PNG 文件缩小了约 10%。解码后的尺寸和像素值均与原图一致。

[![PNG 纯无损优化与像素一致性检查](Screenshots/lossless.jpg)](Screenshots/lossless.jpg)

**02　质量实验室**　对照压缩前后的图片，查看差异集中的区域。上面 200 KB JPEG 与原图的同尺寸对比的 SSIM 为 0.9884，PSNR 为 35.62 dB。热力图放大了像素差异，方便定位细节损失。

[![质量实验室显示翠鸟羽毛和树枝上的像素差异](Screenshots/quality.jpg)](Screenshots/quality.jpg)

<a name="create"></a>

## 裁剪与排版 · Framing & design

**03　主体抠图**　选择检测到的主体，检查透明棋盘格上的轮廓。边缘工具可以调整羽化范围，画笔用于补回或擦除细节。

[![主体抠图后透明背景上的翠鸟](Screenshots/cutout.jpg)](Screenshots/cutout.jpg)

**04　裁剪与旋转**　将画幅设为 1∶1，移动裁剪框，给鸟喙前方留出空间。

[![方形裁剪框与实际像素尺寸](Screenshots/crop.jpg)](Screenshots/crop.jpg)

**05　杂志精装**　用一张雪山照片制作图文封面，调整标题、留白和画框。可以将这一组设置导出为 JSON 模板。

[![Alpine Light 图文封面和排版参数](Screenshots/alpine-studio.jpg)](Screenshots/alpine-studio.jpg)

<a name="review"></a>

## 隐私与来源 · Privacy & provenance

**06　隐私脱敏**　[示例报名单](Samples/Booking.png)中的邮箱被自动检出，带括号的电话号码被漏掉了。这里手动补选了电话号码，再用实心色块覆盖两处。发布前仍需人工检查导出图。

| 选区 · Selection | 结果 · Redacted |
| --- | --- |
| [![自动识别邮箱并手动框选电话号码](Screenshots/regions.jpg)](Screenshots/regions.jpg) | [![邮箱和电话均已用实心色块覆盖](Screenshots/redacted.jpg)](Screenshots/redacted.jpg) |

**07　AI 来源审核**　检查元数据、C2PA 清单和签发者状态。示例是一张已知由 AI 生成的图片。判断来源时需要区分内容声明、签名完整性和签发者是否受信任。没有发现线索也不能证明图片由人创作。

[![翠鸟原图的 C2PA 与元数据检查详情](Screenshots/provenance.jpg)](Screenshots/provenance.jpg)

<a name="publish"></a>

## 批量交付 · Resize, convert & export

**08　尺寸调整**　将宽高各缩至 50%，输出 768 × 512 的 JPEG。

[![按百分比缩放并选择 JPEG 输出](Screenshots/resize.jpg)](Screenshots/resize.jpg)

**09　格式转换**　保留原图尺寸，将 PNG 转为 HEIC。这里可以预览结果并调整编码质量。

[![雪山照片的 HEIC 编码预览](Screenshots/convert.jpg)](Screenshots/convert.jpg)

**10　多规格资产包**　一次选好竖版封面、公众号头图、X 配图和网站分享图，也可以单独生成应用图标。

[![多规格导出预设面板](Screenshots/platform.jpg)](Screenshots/platform.jpg)

<a name="automate"></a>

## 逐帧与自动化 · Frames & recipes

**11　动态图逐帧**　打开这段 [24 帧 GIF](Samples/Orbit.gif)，拖动时间轴预览指定帧，导出单帧或整张逐帧总览图。

[![轨道动画的时间轴、帧时长和导出选项](Screenshots/frames.jpg)](Screenshots/frames.jpg)

**12　配方流水线**　用[另一张示例报名单](Samples/Workshop.png)运行「软件截图交付流水线」，依次执行脱敏、排版、压缩和画质审核。每一步都能查看执行状态和耗时。

[![四个步骤均已执行完成，底部显示排版后的结果](Screenshots/delivery.jpg)](Screenshots/delivery.jpg)

<a name="languages"></a>

## 四种语言 · Interface languages

通过工具栏的地球图标切换语言。The app remembers your selection.

| 简体中文 | 繁體中文 |
| --- | --- |
| [![简体中文](Screenshots/compress-zh-Hans.jpg)](Screenshots/compress-zh-Hans.jpg) | [![繁體中文](Screenshots/compress-zh-Hant.jpg)](Screenshots/compress-zh-Hant.jpg) |
| **English** | **日本語** |
| [![English](Screenshots/compress-en.jpg)](Screenshots/compress-en.jpg) | [![日本語](Screenshots/compress-ja.jpg)](Screenshots/compress-ja.jpg) |

[返回首页](../README.md) · [构建与使用指南](Guide.md) · [审计范围与已知限制](../AUDIT.md)
