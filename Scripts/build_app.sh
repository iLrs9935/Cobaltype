#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Cobaltype"
GUI_PRODUCT="CobaltypeApp"
CLI_NAME="cobaltype"
MCP_NAME="cobaltype-mcp"

BUNDLE_DIR="$ROOT_DIR/dist/${APP_NAME}.app"
BIN_OUT_DIR="$ROOT_DIR/dist/bin"
CONTENTS_DIR="$BUNDLE_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
FRAMEWORKS_DIR="$CONTENTS_DIR/Frameworks"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
BUNDLE_BIN_DIR="$RESOURCES_DIR/bin"
ICONSET_DIR="$ROOT_DIR/.build/AppIcon.iconset"
C2PA_DYLIB="$ROOT_DIR/Vendor/C2PA/C2PAC.xcframework/macos-arm64_x86_64/libc2pa_c.dylib"

echo "▶ Building $GUI_PRODUCT, $CLI_NAME, and $MCP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release --product "$GUI_PRODUCT"
swift build -c release --product "$CLI_NAME"
swift build -c release --product "$MCP_NAME"

RELEASE_DIR="$(swift build -c release --show-bin-path)"
for bin in "$GUI_PRODUCT" "$CLI_NAME" "$MCP_NAME"; do
  if [[ ! -f "$RELEASE_DIR/$bin" ]]; then
    echo "✗ Binary not found at $RELEASE_DIR/$bin"
    exit 1
  fi
done

echo "▶ Creating .app bundle and dist/bin..."
rm -rf "$BUNDLE_DIR" "$BIN_OUT_DIR"
mkdir -p "$MACOS_DIR" "$FRAMEWORKS_DIR" "$RESOURCES_DIR" "$BUNDLE_BIN_DIR" "$BIN_OUT_DIR"

# SwiftPM locates Bundle.module under Resources for the app, or beside a CLI.
LANGUAGE_BUNDLE="Cobaltype_CobaltypeCore.bundle"
for destination in "$RESOURCES_DIR" "$BIN_OUT_DIR" "$BUNDLE_BIN_DIR"; do
  cp -R "$RELEASE_DIR/$LANGUAGE_BUNDLE" "$destination/"
done
mkdir -p "$RESOURCES_DIR/C2PA"
cp "$ROOT_DIR"/Vendor/C2PA/LICENSE-* "$RESOURCES_DIR/C2PA/"

cp "$RELEASE_DIR/$GUI_PRODUCT" "$MACOS_DIR/$APP_NAME"
cp "$RELEASE_DIR/$CLI_NAME" "$BUNDLE_BIN_DIR/$CLI_NAME"
cp "$RELEASE_DIR/$MCP_NAME" "$BUNDLE_BIN_DIR/$MCP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME" "$BUNDLE_BIN_DIR/$CLI_NAME" "$BUNDLE_BIN_DIR/$MCP_NAME"

cp "$RELEASE_DIR/$CLI_NAME" "$BIN_OUT_DIR/$CLI_NAME"
cp "$RELEASE_DIR/$MCP_NAME" "$BIN_OUT_DIR/$MCP_NAME"
chmod +x "$BIN_OUT_DIR/$CLI_NAME" "$BIN_OUT_DIR/$MCP_NAME"

if [[ -f "$C2PA_DYLIB" ]]; then
  echo "▶ Bundling official C2PA native library (libc2pa_c.dylib)..."
  cp "$C2PA_DYLIB" "$FRAMEWORKS_DIR/libc2pa_c.dylib"
  cp "$C2PA_DYLIB" "$BIN_OUT_DIR/libc2pa_c.dylib"
  install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/$APP_NAME" 2>/dev/null || true
  install_name_tool -add_rpath "@executable_path/../../Frameworks" "$BUNDLE_BIN_DIR/$CLI_NAME" 2>/dev/null || true
  install_name_tool -add_rpath "@executable_path/../../Frameworks" "$BUNDLE_BIN_DIR/$MCP_NAME" 2>/dev/null || true
  install_name_tool -add_rpath "@executable_path" "$BIN_OUT_DIR/$CLI_NAME" 2>/dev/null || true
  install_name_tool -add_rpath "@executable_path" "$BIN_OUT_DIR/$MCP_NAME" 2>/dev/null || true
fi

echo "▶ Generating macOS AppIcon.icns..."
rm -rf "$ICONSET_DIR"
swift "$ROOT_DIR/Scripts/generate_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

echo "▶ Writing Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>zh-Hans</string>
        <string>zh-Hant</string>
        <string>en</string>
        <string>ja</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>Cobaltype</string>
    <key>CFBundleExecutable</key>
    <string>Cobaltype</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.cobaltype.mac</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Cobaltype</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.0.0</string>
    <key>CFBundleVersion</key>
    <string>3</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.graphics-design</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Image</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.image</string>
                <string>public.png</string>
                <string>public.jpeg</string>
                <string>public.heic</string>
                <string>public.avif</string>
                <string>org.webmproject.webp</string>
                <string>public.tiff</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
EOF

for lang in zh-Hans zh-Hant; do
  mkdir -p "$RESOURCES_DIR/$lang.lproj"
  name="Cobaltype · 钴印"
  if [[ "$lang" == "zh-Hant" ]]; then name="Cobaltype · 鈷印"; fi
  printf '"CFBundleDisplayName" = "%s";\n' "$name" > "$RESOURCES_DIR/$lang.lproj/InfoPlist.strings"
done

echo "▶ Ad-hoc signing binaries, frameworks, and app bundle..."
if [[ -f "$BIN_OUT_DIR/libc2pa_c.dylib" ]]; then
  codesign --force --sign - "$BIN_OUT_DIR/libc2pa_c.dylib"
fi
if [[ -f "$FRAMEWORKS_DIR/libc2pa_c.dylib" ]]; then
  codesign --force --sign - "$FRAMEWORKS_DIR/libc2pa_c.dylib"
fi
codesign --force --sign - "$BIN_OUT_DIR/$CLI_NAME"
codesign --force --sign - "$BIN_OUT_DIR/$MCP_NAME"
codesign --force --deep --sign - "$BUNDLE_DIR"

echo "✔ Built GUI app:  $BUNDLE_DIR"
echo "✔ Built CLI:      $BIN_OUT_DIR/$CLI_NAME"
echo "✔ Built MCP:      $BIN_OUT_DIR/$MCP_NAME"
