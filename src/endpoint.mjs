/** Identify a Copilot WebView DevTools endpoint. Never fall back to another app. */

export function isForeignInspectorText(text) {
  const value = String(text || "");
  return /Cursor|Visual Studio Code|vscode-file:|Remote inspector/i.test(value) &&
    !/GitHub Copilot|tauri\.localhost|tauri:\/\//i.test(value);
}

export function isCopilotCdpTarget(target) {
  if (!target || !target.webSocketDebuggerUrl) return false;
  if (target.type && target.type !== "page" && target.type !== "webview") return false;
  const haystack = `${target.url || ""} ${target.title || ""} ${target.description || ""}`;
  if (/Cursor|vscode|chrome-extension:/i.test(haystack) && !/GitHub Copilot|tauri\.localhost/i.test(haystack)) {
    return false;
  }
  return /tauri\.localhost|tauri:\/\/|GitHub Copilot/i.test(haystack);
}

export function pickCopilotCdpTarget(targets) {
  if (!Array.isArray(targets)) return null;
  return targets.find((target) => isCopilotCdpTarget(target)) || null;
}

export function isCopilotInspectorHtml(html) {
  const value = String(html || "");
  if (!/Inspectable targets|\/socket\//i.test(value)) return false;
  if (/Cursor/i.test(value) && !/GitHub Copilot|tauri:\/\//i.test(value)) return false;
  return /GitHub Copilot|tauri:\/\/localhost|tauri\.localhost/i.test(value);
}

export function listenerBelongsToCopilot({ command = "", exePath = "", expectedExe = "" } = {}) {
  const values = [command, exePath].map((value) => String(value || "").toLowerCase());
  if (values.some((value) => /\bcursor\b|cursor\.exe|visual studio code|\bcode\.exe\b/.test(value))) {
    return false;
  }
  if (expectedExe) {
    const expected = expectedExe.toLowerCase();
    if (values.some((value) => value && (value.includes(expected) || expected.includes(value)))) {
      return true;
    }
  }
  return values.some((value) =>
    /github\.exe$|[\\/]github$|github-copilot|github copilot/.test(value)
  );
}
