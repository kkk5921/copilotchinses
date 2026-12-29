#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

fail() {
  echo "$1" >&2
  if command -v osascript >/dev/null 2>&1; then
    osascript -e "display alert \"GitHub Copilot 中文\" message \"$1\"" >/dev/null 2>&1 || true
  fi
  exit 1
}

APP="${COPILOT_APP:-}"
if [[ -z "$APP" && -f "$HERE/install-state.json" ]]; then
  APP="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("app") or "")' "$HERE/install-state.json")"
fi
if [[ -z "$APP" ]]; then
  APP="/Applications/GitHub Copilot.app"
fi
if [[ ! -d "$APP" ]]; then
  fail "未找到 GitHub Copilot.app"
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

# Do not modify the signed .app bundle. Only set documented WebKit inspector env vars.
export WEBKIT_INSPECTOR_HTTP_SERVER="127.0.0.1:${PORT}"
export COPILOT_ZH_PORT="$PORT"
export COPILOT_ZH_STATUS="$STATUS"
export COPILOT_ZH_EXE="$APP"
open -n -a "$APP" --env "WEBKIT_INSPECTOR_HTTP_SERVER=127.0.0.1:${PORT}"
node "$HERE/inject.mjs" &
INJECT_PID=$!

for _ in $(seq 1 140); do
  if [[ -f "$STATUS" ]] && python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); raise SystemExit(0 if d.get("ok") is True else 1)' "$STATUS"; then
    wait "$INJECT_PID"
    exit 0
  fi
  if ! kill -0 "$INJECT_PID" 2>/dev/null; then
    fail "中文界面注入失败。请查看 $STATUS。"
  fi
  sleep 0.4
done

fail "中文界面注入失败。调试端口 127.0.0.1:${PORT} 未确认属于 GitHub Copilot。"
