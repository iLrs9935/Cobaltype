#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET_DIR="${1:-$HOME/.local/bin}"

if [[ ! -x "$ROOT_DIR/dist/bin/cobaltype" || ! -x "$ROOT_DIR/dist/bin/cobaltype-mcp" ]]; then
  echo "▶ Release binaries not found, building first..."
  "$ROOT_DIR/Scripts/build_app.sh"
fi

mkdir -p "$TARGET_DIR"
ln -sf "$ROOT_DIR/dist/bin/cobaltype" "$TARGET_DIR/cobaltype"
ln -sf "$ROOT_DIR/dist/bin/cobaltype-mcp" "$TARGET_DIR/cobaltype-mcp"

echo "✔ Installed symlinks into $TARGET_DIR:"
echo "  • $TARGET_DIR/cobaltype"
echo "  • $TARGET_DIR/cobaltype-mcp"

case ":$PATH:" in
  *":$TARGET_DIR:"*) ;;
  *)
    echo ""
    echo "提示：$TARGET_DIR 当前不在 PATH 中，可在 ~/.zshrc 中添加："
    echo "  export PATH=\"$TARGET_DIR:\$PATH\""
    ;;
esac
