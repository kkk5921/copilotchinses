#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
PORT="${COPILOT_ZH_PORT:-19222}"
HOST="127.0.0.1"

APP_BIN="${COPILOT_BIN:-}"
if [[ -z "$APP_BIN" && -f "$HERE/install-state.json" ]]; then
  APP_BIN="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("exe") or "")' "$HERE/install-state.json")"
fi
if [[ -z "$APP_BIN" ]]; then
  APP_BIN="$(command -v github || true)"
fi
if [[ -z "$APP_BIN" || ! -x "$APP_BIN" ]]; then
  echo "未找到 GitHub Copilot 可执行文件。请设置 COPILOT_BIN。" >&2
  exit 1
fi

if pgrep -f "$APP_BIN" >/dev/null 2>&1; then
  echo "请先完全退出 GitHub Copilot，再运行本启动器。" >&2
  exit 1
fi

if ! command -v node >/dev/null 2>&1; then
  echo "需要 Node.js 22 或更高版本。" >&2
  exit 1
fi

export WEBKIT_INSPECTOR_HTTP_SERVER="${HOST}:${PORT}"

"$APP_BIN" >/tmp/github-copilot-zh-app.log 2>&1 &
APP_PID=$!
node "$HERE/inject.mjs" &
INJECT_PID=$!

cleanup() {
  kill "$INJECT_PID" 2>/dev/null || true
}
trap cleanup EXIT

wait "$APP_PID"
