import {
  isCopilotCdpTarget,
  isCopilotInspectorHtml,
  isForeignInspectorText,
  listenerBelongsToCopilot,
  pickCopilotCdpTarget,
} from "../src/endpoint.mjs";

let failed = 0;
function assert(cond, message) {
  if (!cond) {
    console.error(message);
    failed++;
  }
}

assert(
  isCopilotCdpTarget({
    type: "page",
    title: "GitHub Copilot",
    url: "https://tauri.localhost/",
    webSocketDebuggerUrl: "ws://127.0.0.1:9333/devtools/page/1",
  }),
  "Copilot target should match"
);
assert(
  !isCopilotCdpTarget({
    type: "page",
    title: "Cursor",
    url: "vscode-file://vscode-app",
    webSocketDebuggerUrl: "ws://127.0.0.1:19222/devtools/page/1",
  }),
  "Cursor target must be rejected"
);
assert(
  pickCopilotCdpTarget([
    {
      type: "page",
      title: "Cursor",
      url: "vscode-file://vscode-app",
      webSocketDebuggerUrl: "ws://127.0.0.1:19222/devtools/page/1",
    },
  ]) === null,
  "must not fall back to a non-Copilot page"
);
assert(isForeignInspectorText("Remote inspector Cursor"), "Cursor inspector HTML is foreign");
assert(
  isCopilotInspectorHtml('<div class="targetname">GitHub Copilot</div><div class="targeturl">tauri://localhost</div>/socket/1/1/WebPage'),
  "Copilot inspector HTML should match"
);
assert(
  !isCopilotInspectorHtml("<h1>Remote inspector</h1><div>Cursor</div>/socket/1/1/WebPage"),
  "Cursor inspector HTML must be rejected"
);
assert(
  isCopilotInspectorHtml(
    '<html><head><title>Remote inspector</title></head><body><h1>Inspectable targets</h1><div class="targetname">GitHub Copilot</div><div class="targeturl">tauri://localhost/onboarding</div>/socket/1/1/WebPage</body></html>'
  ),
  "Copilot WebKit inspector HTML should match even when titled Remote inspector"
);
assert(
  listenerBelongsToCopilot({
    command: "/tmp/copilot-app/extracted/usr/bin/github",
    exePath: "/tmp/copilot-app/extracted/usr/bin/github",
    expectedExe: "/tmp/copilot-app/extracted/usr/bin/github",
  }),
  "github listener should match"
);
assert(
  !listenerBelongsToCopilot({
    command: "D:\\\\cursor\\\\cursor\\\\Cursor.exe",
    exePath: "D:\\\\cursor\\\\cursor\\\\Cursor.exe",
    expectedExe: "D:\\\\18036\\\\github\\\\GitHub Copilot\\\\github.exe",
  }),
  "Cursor listener must be rejected"
);

if (failed) process.exit(1);
console.log("ok: Copilot DevTools endpoint checks");
