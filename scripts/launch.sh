#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
HOST="127.0.0.1"

fail() {
  echo "$1" >&2
  if command -v notify-send >/dev/null 2>&1; then
    notify-send "GitHub Copilot 中文" "$1" || true
  elif command -v zenity >/dev/null 2>&1; then
    zenity --error --title="GitHub Copilot 中文" --text="$1" || true
  fi
  exit 1
}

APP_BIN="${COPILOT_BIN:-}"
if [[ -z "$APP_BIN" && -f "$HERE/install-state.json" ]]; then
  APP_BIN="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("exe") or "")' "$HERE/install-state.json")"
fi
if [[ -z "$APP_BIN" ]]; then
  APP_BIN="$(command -v github || true)"
fi
if [[ -z "$APP_BIN" || ! -x "$APP_BIN" ]]; then
  fail "未找到 GitHub Copilot 可执行文件。请设置 COPILOT_BIN。"
fi

if pgrep -f "$APP_BIN" >/dev/null 2>&1; then
  fail "请先完全退出 GitHub Copilot，再运行本启动器。"
fi

if ! command -v node >/dev/null 2>&1; then
  fail "需要 Node.js 22 或更高版本。"
fi

PORT="$(python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
)"
STATUS="$HERE/inject-status.json"
rm -f "$STATUS"

export WEBKIT_INSPECTOR_HTTP_SERVER="${HOST}:${PORT}"
export COPILOT_ZH_PORT="$PORT"
export COPILOT_ZH_STATUS="$STATUS"
export COPILOT_ZH_EXE="$APP_BIN"
export COPILOT_BIN="$APP_BIN"

"$APP_BIN" >/tmp/github-copilot-zh-app.log 2>&1 &
APP_PID=$!
node "$HERE/inject.mjs" &
INJECT_PID=$!

cleanup() {
  kill "$INJECT_PID" 2>/dev/null || true
}
trap cleanup EXIT

for _ in $(seq 1 140); do
  if [[ -f "$STATUS" ]] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); raise SystemExit(0 if d.get("ok") is True else 1)' "$STATUS"; then
    break
  fi
  if ! kill -0 "$INJECT_PID" 2>/dev/null; then
    fail "中文界面注入失败。请查看 $STATUS 与 /tmp/github-copilot-zh-app.log。"
  fi
  sleep 0.4
done

if [[ ! -f "$STATUS" ]] || ! python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); raise SystemExit(0 if d.get("ok") is True else 1)' "$STATUS"; then
  fail "中文界面注入失败。调试端口 127.0.0.1:${PORT} 未确认属于 GitHub Copilot。"
fi

wait "$APP_PID"
