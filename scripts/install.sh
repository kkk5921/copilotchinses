#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREFIX="${XDG_DATA_HOME:-$HOME/.local/share}/github-copilot-zh-hans"
mkdir -p "$PREFIX"
cp -R "$ROOT/src/." "$PREFIX/"
cp "$ROOT/scripts/launch.sh" "$PREFIX/launch.sh"
cp "$ROOT/scripts/uninstall.sh" "$PREFIX/uninstall.sh"
chmod +x "$PREFIX/launch.sh" "$PREFIX/uninstall.sh" "$PREFIX/inject.mjs"

APP_BIN=""
for candidate in \
  "$(command -v github || true)" \
  "/usr/bin/github" \
  "$HOME/.local/bin/github" \
  "/tmp/copilot-app/extracted/usr/bin/github"
do
  if [[ -n "$candidate" && -x "$candidate" ]]; then
    APP_BIN="$candidate"
    break
  fi
done

cat > "$PREFIX/install-state.json" <<EOF
{"exe":"${APP_BIN}","prefix":"${PREFIX}"}
EOF

DESKTOP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$DESKTOP_DIR"
cat > "$DESKTOP_DIR/github-copilot-zh-hans.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=GitHub Copilot 中文
Comment=以简体中文界面启动 GitHub Copilot
Exec=$PREFIX/launch.sh
Icon=github
Terminal=false
Categories=Development;
EOF

echo "已安装到 $PREFIX"
echo "启动：$PREFIX/launch.sh"
echo "卸载：$PREFIX/uninstall.sh"
if [[ -z "$APP_BIN" ]]; then
  echo "未自动找到 github 可执行文件，启动前请设置 COPILOT_BIN。"
fi
