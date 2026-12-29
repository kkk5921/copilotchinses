#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREFIX="$HOME/Library/Application Support/GitHubCopilotZhHans"
mkdir -p "$PREFIX"
cp -R "$ROOT/src/." "$PREFIX/"
cp "$ROOT/scripts/launch-macos.sh" "$PREFIX/launch-macos.sh"
cp "$ROOT/scripts/uninstall-macos.sh" "$PREFIX/uninstall-macos.sh"
chmod +x "$PREFIX/launch-macos.sh" "$PREFIX/uninstall-macos.sh" "$PREFIX/inject.mjs"

APP=""
for candidate in \
  "/Applications/GitHub Copilot.app" \
  "$HOME/Applications/GitHub Copilot.app"
do
  if [[ -d "$candidate" ]]; then
    APP="$candidate"
    break
  fi
done

python3 - <<PY
import json
from pathlib import Path
Path("$PREFIX/install-state.json").write_text(json.dumps({
  "app": """$APP""",
  "prefix": """$PREFIX"""
}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
PY

echo "已安装到 $PREFIX"
echo "启动：$PREFIX/launch-macos.sh"
echo "卸载：$PREFIX/uninstall-macos.sh"
if [[ -z "$APP" ]]; then
  echo "未找到 /Applications/GitHub Copilot.app，启动前请设置 COPILOT_APP。"
fi
echo "说明：macOS 正式版若未开放 WebKit 检查器，汉化注入会失败；此时请改用官方英文界面，不要修改已签名的应用包。"
