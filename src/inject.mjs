#!/usr/bin/env node
/**
 * Runtime UI translator for GitHub Copilot desktop 1.8.0.
 * Connects only to 127.0.0.1 and only to a Copilot WebView target.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";
import { execFileSync } from "node:child_process";
import {
  isCopilotInspectorHtml,
  isForeignInspectorText,
  listenerBelongsToCopilot,
  pickCopilotCdpTarget,
} from "./endpoint.mjs";

const require = createRequire(import.meta.url);
const { buildPayload } = require("./payload.js");

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const config = JSON.parse(fs.readFileSync(path.join(ROOT, "config.json"), "utf8"));
const dictionary = JSON.parse(fs.readFileSync(path.join(ROOT, "dictionary.json"), "utf8"));
const translatorSource = fs.readFileSync(path.join(ROOT, "translator.js"), "utf8");
const payload = buildPayload(dictionary, translatorSource);

const host = config.bindAddress || "127.0.0.1";
const port = Number(process.env.COPILOT_ZH_PORT || config.port || 0);
const once = process.argv.includes("--once");
const timeoutMs = Number(process.env.COPILOT_ZH_TIMEOUT_MS || 45000);
const statusFile = process.env.COPILOT_ZH_STATUS || path.join(ROOT, "inject-status.json");

function log(...args) {
  console.error(`[copilot-zh] ${args.join(" ")}`);
}

function writeStatus(ok, error) {
  fs.writeFileSync(
    statusFile,
    JSON.stringify({ ok, port, bindAddress: host, error: error || "", checkedAt: new Date().toISOString() }, null, 2)
  );
}

async function fetchText(url) {
  const res = await fetch(url);
  const text = await res.text();
  if (!res.ok) throw new Error(`${url} -> ${res.status}`);
  return text;
}

function readListenerIdentity() {
  const expectedExe = process.env.COPILOT_ZH_EXE || process.env.COPILOT_BIN || "";
  try {
    if (process.platform === "win32") return null;
    if (process.platform === "darwin") {
      const out = execFileSync("lsof", ["-nP", `-iTCP:${port}`, "-sTCP:LISTEN"], { encoding: "utf8" });
      const line = out.split("\n").find((row) => row.includes(`:${port}`));
      if (!line) return null;
      const pid = line.trim().split(/\s+/)[1];
      const command = execFileSync("ps", ["-p", pid, "-o", "command="], { encoding: "utf8" }).trim();
      return { pid, command, exePath: command, expectedExe };
    }
    const table = fs.readFileSync("/proc/net/tcp", "utf8").trim().split("\n").slice(1);
    const hexPort = port.toString(16).toUpperCase().padStart(4, "0");
    const listen = table
      .map((line) => line.trim().split(/\s+/))
      .find((parts) => parts[1]?.endsWith(`:${hexPort}`) && parts[3] === "0A");
    if (!listen) return null;
    const inode = listen[9];
    for (const pid of fs.readdirSync("/proc")) {
      if (!/^\d+$/.test(pid)) continue;
      let fds = [];
      try {
        fds = fs.readdirSync(`/proc/${pid}/fd`);
      } catch {
        continue;
      }
      for (const fd of fds) {
        let target = "";
        try {
          target = fs.readlinkSync(`/proc/${pid}/fd/${fd}`);
        } catch {
          continue;
        }
        if (target === `socket:[${inode}]`) {
          const command = fs.readFileSync(`/proc/${pid}/cmdline`, "utf8").replace(/\0/g, " ").trim();
          let exePath = "";
          try {
            exePath = fs.readlinkSync(`/proc/${pid}/exe`);
          } catch {
            exePath = command;
          }
          return { pid, command, exePath, expectedExe };
        }
      }
    }
  } catch {
    return null;
  }
  return null;
}

function assertListenerIsCopilot() {
  const identity = readListenerIdentity();
  if (!identity) return;
  if (!listenerBelongsToCopilot(identity)) {
    throw new Error(
      `127.0.0.1:${port} is owned by ${identity.command || identity.exePath || identity.pid}, not GitHub Copilot`
    );
  }
}

async function detectProtocol() {
  if (!port) throw new Error("COPILOT_ZH_PORT is required");
  assertListenerIsCopilot();
  try {
    const json = await fetchText(`http://${host}:${port}/json`);
    if (isForeignInspectorText(json)) {
      throw new Error(`127.0.0.1:${port} is not the Copilot WebView`);
    }
    const targets = JSON.parse(json);
    if (Array.isArray(targets)) {
      const target = pickCopilotCdpTarget(targets);
      if (!target) throw new Error(`127.0.0.1:${port} has no Copilot WebView target`);
      return { kind: "cdp", target };
    }
  } catch (err) {
    if (/not the Copilot|no Copilot|not GitHub Copilot|owned by/.test(err.message)) throw err;
  }
  const html = await fetchText(`http://${host}:${port}/`);
  if (isForeignInspectorText(html) || !isCopilotInspectorHtml(html)) {
    throw new Error(`127.0.0.1:${port} inspector does not belong to GitHub Copilot`);
  }
  return { kind: "webkit", html };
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

function webkitSocketPath(html) {
  const match = html.match(/\/socket\/\d+\/\d+\/WebPage/);
  return match ? match[0] : "/socket/1/1/WebPage";
}

async function connect() {
  const detected = await detectProtocol();
  if (!detected) return null;
  if (detected.kind === "cdp") {
    const client = new CdpClient(detected.target.webSocketDebuggerUrl);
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
  const check = await client.send("Runtime.evaluate", {
    expression: "Boolean(window.__copilotZhHans && window.__copilotZhHans.dict)",
    returnByValue: true,
  });
  const applied = check?.result?.value === true || check?.result?.result?.value === true;
  if (!applied) throw new Error("dictionary injection did not apply");
}

async function main() {
  const started = Date.now();
  let client = null;
  let lastError = "waiting for Copilot inspector";
  while (!client && Date.now() - started < timeoutMs) {
    try {
      client = await connect();
    } catch (err) {
      lastError = err.message;
      log("waiting for Copilot inspector:", err.message);
    }
    if (!client) await new Promise((r) => setTimeout(r, 400));
  }
  if (!client) {
    writeStatus(false, lastError);
    log(`Copilot inspector not reachable at ${host}:${port}: ${lastError}`);
    process.exit(1);
  }
  log(`connected to Copilot on ${host}:${port}`);
  await inject(client);
  writeStatus(true, "");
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
  writeStatus(false, err.message);
  log(err.stack || err.message);
  process.exit(1);
});
