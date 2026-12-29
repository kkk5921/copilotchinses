#!/usr/bin/env bash
set -euo pipefail
PREFIX="${XDG_DATA_HOME:-$HOME/.local/share}/github-copilot-zh-hans"
pkill -f "$PREFIX/inject.mjs" 2>/dev/null || true
rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/applications/github-copilot-zh-hans.desktop"
rm -rf "$PREFIX"
echo "已卸载汉化插件。官方 GitHub Copilot 未被修改。"
