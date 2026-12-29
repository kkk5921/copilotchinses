#!/usr/bin/env node
/**
 * Runtime UI translator for GitHub Copilot desktop 1.8.0.
 * Connects only to 127.0.0.1. Does not modify the installed app.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const { buildPayload } = require("./payload.js");

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const config = JSON.parse(fs.readFileSync(path.join(ROOT, "config.json"), "utf8"));
const dictionary = JSON.parse(fs.readFileSync(path.join(ROOT, "dictionary.json"), "utf8"));
const translatorSource = fs.readFileSync(path.join(ROOT, "translator.js"), "utf8");
const payload = buildPayload(dictionary, translatorSource);

const host = config.bindAddress || "127.0.0.1";
const port = Number(process.env.COPILOT_ZH_PORT || config.port || 19222);
const once = process.argv.includes("--once");
const timeoutMs = Number(process.env.COPILOT_ZH_TIMEOUT_MS || 45000);

function log(...args) {
  const line = `[copilot-zh] ${args.join(" ")}`;
  console.error(line);
}

async function fetchText(url) {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${url} -> ${res.status}`);
  return res.text();
}

async function detectProtocol() {
  try {
    const json = await fetchText(`http://${host}:${port}/json`);
    const targets = JSON.parse(json);
    if (Array.isArray(targets)) return { kind: "cdp", targets };
  } catch {
    // WebView2 CDP is unavailable; try WebKit inspector.
  }
  try {
    const html = await fetchText(`http://${host}:${port}/`);
    if (html.includes("Inspectable targets") || html.includes("/socket/")) {
      return { kind: "webkit", html };
    }
  } catch {
    // Inspector is not ready yet.
  }
  return null;
}

function waitForOpen(ws) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error("websocket timeout")), 8000);
    ws.addEventListener("open", () => {
      clearTimeout(timer);
      resolve();
    });
    ws.addEventListener("error", (ev) => {
      clearTimeout(timer);
      reject(ev.error || new Error("websocket error"));
    });
  });
}

class CdpClient {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.ws.addEventListener("message", (ev) => {
      const msg = JSON.parse(ev.data);
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) reject(new Error(msg.error.message || "CDP error"));
        else resolve(msg.result);
      }
    });
  }
  async connect() {
    await waitForOpen(this.ws);
  }
  send(method, params = {}) {
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }
  close() {
    this.ws.close();
  }
}

class WebKitClient {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.targetId = null;
    this.ws.addEventListener("message", (ev) => {
      const msg = JSON.parse(ev.data);
      if (msg.method === "Target.targetCreated" && msg.params?.targetInfo?.type === "page") {
        this.targetId = msg.params.targetInfo.targetId;
      }
      if (msg.method === "Target.dispatchMessageFromTarget") {
        const inner = JSON.parse(msg.params.message);
        if (inner.id && this.pending.has(inner.id)) {
          const { resolve, reject } = this.pending.get(inner.id);
          this.pending.delete(inner.id);
          if (inner.error) reject(new Error(inner.error.message || "WebKit error"));
          else resolve(inner.result);
        }
      }
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) reject(new Error(msg.error.message || "inspector error"));
        else resolve(msg.result);
      }
    });
  }
  async connect() {
    await waitForOpen(this.ws);
    this.sendRaw("Target.setPauseOnStart", { pauseOnStart: false });
    const start = Date.now();
    while (!this.targetId && Date.now() - start < 8000) {
      await new Promise((r) => setTimeout(r, 50));
    }
    if (!this.targetId) throw new Error("WebKit page target not found");
  }
  sendRaw(method, params = {}) {
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }
  send(method, params = {}) {
    const id = this.nextId++;
    const message = JSON.stringify({ id, method, params });
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(
        JSON.stringify({
          id: this.nextId++,
          method: "Target.sendMessageToTarget",
          params: { targetId: this.targetId, message },
        })
      );
    });
  }
  close() {
    this.ws.close();
  }
}

function pickCdpTarget(targets) {
  const pages = targets.filter((t) => t.type === "page" && t.webSocketDebuggerUrl);
  return (
    pages.find((t) => /tauri\.localhost|github copilot/i.test(`${t.url} ${t.title}`)) ||
    pages[0] ||
    null
  );
}

function webkitSocketPath(html) {
  const match = html.match(/\/socket\/\d+\/\d+\/WebPage/);
  return match ? match[0] : "/socket/1/1/WebPage";
}

async function connect() {
  const detected = await detectProtocol();
  if (!detected) return null;
  if (detected.kind === "cdp") {
    const target = pickCdpTarget(detected.targets);
    if (!target) return null;
    const client = new CdpClient(target.webSocketDebuggerUrl);
    await client.connect();
    return client;
  }
  const socketPath = webkitSocketPath(detected.html);
  const client = new WebKitClient(`ws://${host}:${port}${socketPath}`);
  await client.connect();
  return client;
}

async function inject(client) {
  await client.send("Runtime.evaluate", {
    expression: payload,
    returnByValue: true,
  });
}

async function main() {
  const started = Date.now();
  let client = null;
  while (!client && Date.now() - started < timeoutMs) {
    try {
      client = await connect();
    } catch (err) {
      log("waiting for inspector:", err.message);
    }
    if (!client) await new Promise((r) => setTimeout(r, 400));
  }
  if (!client) {
    log(`inspector not reachable at ${host}:${port}`);
    process.exit(1);
  }
  log(`connected on ${host}:${port}`);
  await inject(client);
  log("dictionary injected");
  if (once) {
    client.close();
    return;
  }
  while (true) {
    await new Promise((r) => setTimeout(r, 2000));
    try {
      await inject(client);
    } catch (err) {
      log("reinject failed, reconnecting:", err.message);
      try {
        client.close();
      } catch {
        // ignore
      }
      client = null;
      const retryStart = Date.now();
      while (!client && Date.now() - retryStart < 15000) {
        try {
          client = await connect();
        } catch {
          await new Promise((r) => setTimeout(r, 400));
        }
      }
      if (!client) {
        log("app closed or inspector gone; exiting");
        process.exit(0);
      }
    }
  }
}

main().catch((err) => {
  log(err.stack || err.message);
  process.exit(1);
});
