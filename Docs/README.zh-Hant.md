<p align="center"><a href="../README.md">简体中文</a> &nbsp; · &nbsp; <strong>繁體中文</strong> &nbsp; · &nbsp; <a href="README.en.md">English</a> &nbsp; · &nbsp; <a href="README.ja.md">日本語</a></p>

<img src="Cover.jpg" alt="Cobaltype · 钴印" width="100%">

<p align="center">鈷印是原生 Mac 影像工具。壓縮相片、遮蓋截圖中的個人資料、批次輸出不同尺寸，都能在本機完成。</p>

<p align="center">
  <strong><a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/Cobaltype-2.1.0-macOS-universal.dmg">下載 Mac 版 ↓</a></strong> &nbsp; · &nbsp;
  <a href="Gallery.md">介面圖集</a> &nbsp; · &nbsp;
  <a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/Cobaltype-2.1.0-CLI-MCP-macOS-universal.zip">CLI + MCP</a> &nbsp; · &nbsp;
  <a href="https://github.com/iLrs9935/Cobaltype/releases/tag/v2.1.0">v2.1.0</a>
  <br><sub>macOS 14+ &nbsp; · &nbsp; Apple Silicon &amp; Intel &nbsp; · &nbsp; <a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/SHA256SUMS.txt">SHA-256</a></sub>
</p>

打開 DMG，將 Cobaltype 拖進「應用程式」。點選工具列的地球圖示即可切換語言。此版本採用臨時簽署，未經 Apple 公證。macOS 可能會阻擋首次啟動。

[![Cobaltype · 繁體中文 · 2.13 MB → 200 KB](Screenshots/compress-zh-Hant.jpg)](Screenshots/compress-zh-Hant.jpg)

**2.13 MB → 200 KB** &nbsp; 這張翠鳥圖從 PNG 轉成 JPEG，保留原始尺寸 1536 × 1024，檔案縮小了 90.8%。拖曳畫布分隔線即可比較羽毛細節。 [下載範例圖片](https://raw.githubusercontent.com/iLrs9935/Cobaltype/main/Docs/Samples/Kingfisher.png)

## 工作區一覽

<table>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/cutout.jpg"><img src="Screenshots/cutout.jpg" alt="智慧去背" width="100%"></a>
    <br><strong>智慧去背</strong><br>分離主體，檢查透明邊緣。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/provenance.jpg"><img src="Screenshots/provenance.jpg" alt="AI 來源審核" width="100%"></a>
    <br><strong>AI 來源審核</strong><br>區分聲明中的生成方與傳播方，檢查可見浮水印和 C2PA 簽章。<a href="#ai-來源審核的限制">查看審核限制</a>
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/lossless.jpg"><img src="Screenshots/lossless.jpg" alt="圖片無損壓縮" width="100%"></a>
    <br><strong>圖片無損壓縮</strong><br>保留原始尺寸，逐像素比對壓縮結果。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/alpine-studio.jpg"><img src="Screenshots/alpine-studio.jpg" alt="圖文排版" width="100%"></a>
    <br><strong>圖文排版</strong><br>為圖片加上標題、邊框和署名。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/quality.jpg"><img src="Screenshots/quality.jpg" alt="畫質檢驗" width="100%"></a>
    <br><strong>畫質檢驗</strong><br>用差異熱圖找出壓縮造成的失真。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/frames.jpg"><img src="Screenshots/frames.jpg" alt="動畫逐格檢視" width="100%"></a>
    <br><strong>動畫逐格檢視</strong><br>逐格檢視 GIF，擷取需要的畫面。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/resize.jpg"><img src="Screenshots/resize.jpg" alt="尺寸調整" width="100%"></a>
    <br><strong>尺寸調整</strong><br>依寬高、百分比或最長邊批次縮放。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/convert.jpg"><img src="Screenshots/convert.jpg" alt="格式轉換" width="100%"></a>
    <br><strong>格式轉換</strong><br>轉換 PNG、JPEG、HEIC 等格式並預覽結果。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/crop.jpg"><img src="Screenshots/crop.jpg" alt="裁切與旋轉" width="100%"></a>
    <br><strong>裁切與旋轉</strong><br>依比例構圖、旋轉或翻轉影像。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/redacted.jpg"><img src="Screenshots/redacted.jpg" alt="隱私遮蔽" width="100%"></a>
    <br><strong>隱私遮蔽</strong><br>在本機掃描敏感資訊，手動補選遺漏區域。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/platform.jpg"><img src="Screenshots/platform.jpg" alt="多規格素材包" width="100%"></a>
    <br><strong>多規格素材包</strong><br>一次匯出多種封面、分享圖和應用程式圖示。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/delivery.jpg"><img src="Screenshots/delivery.jpg" alt="配方流程" width="100%"></a>
    <br><strong>配方流程</strong><br>串接隱私遮蔽、排版、壓縮與畫質檢查。
  </td>
</tr>
</table>

**[全部 12 個模組 · 17 張截圖 →](Gallery.md)**

## AI 來源審核的限制

> [!IMPORTANT]
> **未偵測到 AI 痕跡，無法證明圖片由人創作。** 即使原圖帶有明確的 AI 標示，經過以下處理後，鈷印仍可能無法辨識其來源。

- **網站壓縮或轉碼**可能移除中繼資料中的 AIGC 聲明與內容憑證。
- **裁切或擷取螢幕畫面**可能截掉角落的可見浮水印，截圖也可能遺失原始檔案的來源資訊。
- **用專業修圖軟體編輯後重新匯出**可能改寫中繼資料，或使原有的 C2PA 簽章無法通過驗證。

請盡量使用直接從平台下載的原圖。鈷印能讀取 GB 45438—2025 的 AIGC 聲明，也能辨識即夢、可靈、豆包等平台的文字線索。聲明與文字都可能被改寫，不能單憑這些線索認定生成平台。Google 隱形浮水印需自行前往 [SynthID](https://synthid.com/) 驗證。

**防君子不防小人。** 來源標示有助於追溯主動揭露的資訊，卻難以識破所有刻意隱瞞。AIGC 的資訊與安全戰，是一場永無止境的戰爭。

## 命令列與 AI 用戶端

應用程式內含 CLI 和 18 個 MCP 工具。將範例圖片存到目前的目錄，就能執行以下指令來壓縮並檢查畫質。

```bash
cli=/Applications/Cobaltype.app/Contents/Resources/bin/cobaltype
"$cli" --lang zh-Hant compress Kingfisher.png -t 200KB -f jpeg -o bird.jpg
"$cli" --lang zh-Hant quality Kingfisher.png bird.jpg --heatmap diff.png
"$cli" --lang zh-Hant forensics Kingfisher.png --json
```

[MCP JSON](../mcp-config.example.json) · [CLI & MCP Reference](../AGENTS.md) · [建置與使用指南（簡中）](Guide.md) · [功能稽核與限制](../AUDIT.md)

預設離線處理。C2PA 線上憑證檢查需手動啟用。自動遮蔽可能漏掉部分資料，分享前請再次檢查。
