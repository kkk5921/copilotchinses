#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
PORT="${COPILOT_ZH_PORT:-19222}"
APP="${COPILOT_APP:-}"
if [[ -z "$APP" && -f "$HERE/install-state.json" ]]; then
  APP="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("app") or "")' "$HERE/install-state.json")"
fi
if [[ -z "$APP" ]]; then
  APP="/Applications/GitHub Copilot.app"
fi
if [[ ! -d "$APP" ]]; then
  echo "未找到 GitHub Copilot.app" >&2
  exit 1
fi
if ! command -v node >/dev/null 2>&1; then
  echo "需要 Node.js 22 或更高版本。" >&2
  exit 1
fi

# Do not modify the signed .app bundle. Only set documented WebKit inspector env vars.
export WEBKIT_INSPECTOR_HTTP_SERVER="127.0.0.1:${PORT}"
open -n -a "$APP" --env "WEBKIT_INSPECTOR_HTTP_SERVER=127.0.0.1:${PORT}"
node "$HERE/inject.mjs"
