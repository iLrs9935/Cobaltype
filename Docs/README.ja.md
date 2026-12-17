<p align="center"><a href="../README.md">简体中文</a> &nbsp; · &nbsp; <a href="README.zh-Hant.md">繁體中文</a> &nbsp; · &nbsp; <a href="README.en.md">English</a> &nbsp; · &nbsp; <strong>日本語</strong></p>

<img src="Cover.jpg" alt="Cobaltype · 钴印" width="100%">

<p align="center">Mac のための画像ツール。写真の圧縮、スクリーンショットの個人情報のマスキング、複数サイズへの一括書き出しを Mac 上で行えます。</p>

<p align="center">
  <strong><a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/Cobaltype-2.1.0-macOS-universal.dmg">Mac 版をダウンロード ↓</a></strong> &nbsp; · &nbsp;
  <a href="Gallery.md">画面一覧</a> &nbsp; · &nbsp;
  <a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/Cobaltype-2.1.0-CLI-MCP-macOS-universal.zip">CLI + MCP</a> &nbsp; · &nbsp;
  <a href="https://github.com/iLrs9935/Cobaltype/releases/tag/v2.1.0">v2.1.0</a>
  <br><sub>macOS 14+ &nbsp; · &nbsp; Apple Silicon &amp; Intel &nbsp; · &nbsp; <a href="https://github.com/iLrs9935/Cobaltype/releases/download/v2.1.0/SHA256SUMS.txt">SHA-256</a></sub>
</p>

DMG を開き、Cobaltype を「アプリケーション」にドラッグします。ツールバーの地球アイコンで言語を切り替えられます。このバージョンはアドホック署名で、Apple の公証を受けていません。初回起動時に macOS が起動をブロックする場合があります。

[![Cobaltype · 日本語 · 2.13 MB → 200 KB](Screenshots/compress-ja.jpg)](Screenshots/compress-ja.jpg)

**2.13 MB → 200 KB** &nbsp; カワセミの PNG 画像を JPEG に変換した例です。1536 × 1024 のままファイルサイズが 90.8% 小さくなりました。アプリで境界線をドラッグすると、羽毛の細部を見比べられます。 [サンプル画像をダウンロード](https://raw.githubusercontent.com/iLrs9935/Cobaltype/main/Docs/Samples/Kingfisher.png)

## 主な機能

<table>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/cutout.jpg"><img src="Screenshots/cutout.jpg" alt="被写体の切り抜き" width="100%"></a>
    <br><strong>被写体の切り抜き</strong><br>透明な背景で輪郭を確認。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/provenance.jpg"><img src="Screenshots/provenance.jpg" alt="AI・来歴の検証" width="100%"></a>
    <br><strong>AI・来歴の検証</strong><br>申告上の生成元と配信元を区別し、可視透かしと C2PA 署名を確認。<a href="#ai-生成の判定と来歴検証の限界">検証の限界を見る</a>
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/lossless.jpg"><img src="Screenshots/lossless.jpg" alt="画像の可逆圧縮" width="100%"></a>
    <br><strong>画像の可逆圧縮</strong><br>解像度を保ち、圧縮前後の画素が一致するかを確認。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/alpine-studio.jpg"><img src="Screenshots/alpine-studio.jpg" alt="スタジオ" width="100%"></a>
    <br><strong>スタジオ</strong><br>タイトル、フレーム、署名を追加。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/quality.jpg"><img src="Screenshots/quality.jpg" alt="画質検証" width="100%"></a>
    <br><strong>画質検証</strong><br>差分ヒートマップで劣化箇所を確認。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/frames.jpg"><img src="Screenshots/frames.jpg" alt="フレーム編集" width="100%"></a>
    <br><strong>フレーム編集</strong><br>GIF をコマ送りして画像を書き出し。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/resize.jpg"><img src="Screenshots/resize.jpg" alt="サイズ変更" width="100%"></a>
    <br><strong>サイズ変更</strong><br>幅と高さ、倍率、長辺を指定して一括処理。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/convert.jpg"><img src="Screenshots/convert.jpg" alt="形式変換" width="100%"></a>
    <br><strong>形式変換</strong><br>PNG、JPEG、HEIC などの変換結果をプレビュー。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/crop.jpg"><img src="Screenshots/crop.jpg" alt="切り抜きと回転" width="100%"></a>
    <br><strong>切り抜きと回転</strong><br>縦横比を選び、画像を回転・反転。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/redacted.jpg"><img src="Screenshots/redacted.jpg" alt="個人情報のマスキング" width="100%"></a>
    <br><strong>個人情報のマスキング</strong><br>端末上で検出し、見落とした箇所を手動で追加。
  </td>
</tr>
<tr>
  <td width="50%" valign="top">
    <a href="Screenshots/platform.jpg"><img src="Screenshots/platform.jpg" alt="一括書き出し" width="100%"></a>
    <br><strong>一括書き出し</strong><br>カバー画像、SNS 用画像、アプリアイコンを作成。
  </td>
  <td width="50%" valign="top">
    <a href="Screenshots/delivery.jpg"><img src="Screenshots/delivery.jpg" alt="レシピ" width="100%"></a>
    <br><strong>レシピ</strong><br>マスキング、装飾、圧縮、画質検証を連続実行。
  </td>
</tr>
</table>

**[全 12 機能と 17 枚のスクリーンショット →](Gallery.md)**

## AI 生成の判定と来歴検証の限界

> [!IMPORTANT]
> **AI を使った痕跡が見つからなくても、人が制作した証明にはなりません。** 元画像に AI 生成の表示があっても、次のような処理を経た画像では、Cobaltype が生成元を特定できない場合があります。

- **ウェブサイトでの圧縮や形式変換**により、AIGC の申告やコンテンツ認証情報が削除されることがあります。
- **トリミングやスクリーンショット**では、画像の隅にある可視透かしが範囲外になることがあります。スクリーンショットには元ファイルの来歴情報が引き継がれない場合もあります。
- **専門の画像編集ソフトで加工して再度書き出す**と、メタデータが書き換わったり、元の C2PA 署名を検証できなくなったりすることがあります。

できるだけ配信元から直接ダウンロードした元画像をお使いください。Cobaltype は GB 45438—2025 の AIGC 申告を読み取り、即夢、Kling、Doubao などを示す文字を検出します。申告も画像内の文字も書き換えられるため、それだけで生成元を断定することはできません。Google の不可視透かしは [SynthID](https://synthid.com/) で手動でご確認ください。

**来歴の表示は、作り手が誠実に情報を開示してこそ役立ちます。** 意図的に隠された出所を常に見抜けるとは限りません。AI 生成コンテンツをめぐる情報の信頼性と安全性を守る戦いに、終わりはありません。

## CLI と MCP

アプリには CLI と 18 個の MCP ツールが付属します。サンプル画像を作業ディレクトリに保存してから、次のコマンドで圧縮と画質検証を試せます。

```bash
cli=/Applications/Cobaltype.app/Contents/Resources/bin/cobaltype
"$cli" --lang ja compress Kingfisher.png -t 200KB -f jpeg -o bird.jpg
"$cli" --lang ja quality Kingfisher.png bird.jpg --heatmap diff.png
"$cli" --lang ja forensics Kingfisher.png --json
```

[MCP JSON](../mcp-config.example.json) · [CLI & MCP Reference](../AGENTS.md) · [ビルド手順（中国語）](Guide.md) · [検証結果と制限事項（中国語）](../AUDIT.md)

通常はオフラインで動作します。C2PA 証明書のオンライン確認は任意です。共有前にマスキング漏れがないか確認してください。
