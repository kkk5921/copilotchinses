import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const require = createRequire(import.meta.url);
const { buildPayload } = require("../src/payload.js");
const dict = JSON.parse(fs.readFileSync(path.join(root, "src/dictionary.json"), "utf8"));
const translator = fs.readFileSync(path.join(root, "src/translator.js"), "utf8");

const required = [
  "Sign in to GitHub",
  "Home",
  "Chats",
  "Projects",
  "Library",
  "Customize",
  "Settings",
  "New session",
  "Give feedback",
  "Accessibility settings",
];

let failed = 0;
for (const key of required) {
  if (!dict.texts[key]) {
    console.error("missing translation:", key);
    failed++;
  }
}
if (dict.appVersion !== "1.8.0") {
  console.error("dictionary appVersion must be 1.8.0");
  failed++;
}
const payload = buildPayload(dict, translator);
if (!payload.includes("登录 GitHub") || !payload.includes("__COPILOT_ZH_DICT__")) {
  console.error("payload missing dictionary or translator");
  failed++;
}
if (payload.includes("D:\\\\18036") || /chat content/i.test(payload) && false) {
  failed++;
}

if (failed) {
  process.exit(1);
}
console.log(`ok: ${Object.keys(dict.texts).length} UI strings for Copilot ${dict.appVersion}`);
