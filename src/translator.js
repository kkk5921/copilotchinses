/* Injected into the GitHub Copilot 1.8.0 UI. Translates chrome only. */
(function copilotZhHansTranslator(dict) {
  const FLAG = "__copilotZhHans";
  if (!dict || !dict.texts) return;

  const SKIP_SELECTOR = [
    "script",
    "style",
    "noscript",
    "code",
    "pre",
    "kbd",
    "samp",
    "textarea",
    "input",
    "svg",
    "math",
    "[contenteditable='true']",
    "[contenteditable='']",
    "[data-copilot-zh-skip]",
    ".monaco-editor",
    ".cm-editor",
    ".xterm",
    "[class*='markdown']",
    "[class*='conversation'] [class*='message']",
    "[data-testid*='message']",
    "[data-testid*='chat-message']",
  ].join(",");

  const ATTRS = ["placeholder", "aria-label", "title", "alt", "aria-placeholder"];

  function compilePatterns(list) {
    return (list || []).map(function (row) {
      try {
        return { re: new RegExp(row[0], row[2] || ""), repl: row[1] };
      } catch (err) {
        return null;
      }
    }).filter(Boolean);
  }

  const textPatterns = compilePatterns(dict.textPatterns);
  const attrPatterns = compilePatterns(dict.attrPatterns);

  function looksLikePathOrCode(value) {
    if (!value) return true;
    if (/^[A-Za-z]:[\\/]/.test(value)) return true;
    if (/^(\/|~\/|\.\/|\.\.\/)/.test(value)) return true;
    if (/^https?:\/\//i.test(value)) return true;
    if (/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_./-]+$/.test(value) && value.indexOf(" ") === -1) return true;
    if (/[{};=<>]|=>|function\s*\(/.test(value) && value.length > 24) return true;
    return false;
  }

  function translateExact(value, table, patterns) {
    if (value == null) return null;
    const raw = String(value);
    const trimmed = raw.trim();
    if (!trimmed || looksLikePathOrCode(trimmed)) return null;
    if (Object.prototype.hasOwnProperty.call(table, trimmed)) {
      return raw.replace(trimmed, table[trimmed]);
    }
    for (let i = 0; i < patterns.length; i++) {
      if (patterns[i].re.test(trimmed)) {
        return raw.replace(trimmed, trimmed.replace(patterns[i].re, patterns[i].repl));
      }
    }
    return null;
  }

  function shouldSkip(node) {
    if (!node) return true;
    const el = node.nodeType === 1 ? node : node.parentElement;
    if (!el || !el.closest) return false;
    if (el.closest(SKIP_SELECTOR)) return true;
    if (el.closest("[data-zh-skip]")) return true;
    return false;
  }

  function translateTextNode(node) {
    if (shouldSkip(node)) return;
    const next = translateExact(node.nodeValue, dict.texts, textPatterns);
    if (next != null && next !== node.nodeValue) node.nodeValue = next;
  }

  function translateAttrs(el) {
    if (!el || el.nodeType !== 1 || shouldSkip(el)) return;
    for (let i = 0; i < ATTRS.length; i++) {
      const name = ATTRS[i];
      if (!el.hasAttribute(name)) continue;
      const current = el.getAttribute(name);
      const next = translateExact(current, dict.attrs || dict.texts, attrPatterns.concat(textPatterns));
      if (next != null && next !== current) el.setAttribute(name, next);
    }
  }

  function isPlainInline(el) {
    if (!el || !el.children) return false;
    if (el.querySelector("button,a,input,textarea,select,svg,img")) return false;
    for (let i = 0; i < el.children.length; i++) {
      const child = el.children[i];
      const tag = child.tagName;
      if (tag !== "SPAN" && tag !== "BR" && tag !== "EM" && tag !== "STRONG" && tag !== "B" && tag !== "I") {
        return false;
      }
    }
    return true;
  }

  function translateWholeElement(el) {
    if (!el || el.nodeType !== 1 || shouldSkip(el) || !isPlainInline(el)) return;
    const text = (el.textContent || "").replace(/\s+/g, " ").trim();
    if (!text || text.length > 220) return;
    const next = translateExact(text, dict.texts, textPatterns);
    if (next != null && next !== text) el.textContent = next;
  }

  function walk(root) {
    if (!root) return;
    if (root.nodeType === 3) {
      translateTextNode(root);
      return;
    }
    if (root.nodeType !== 1 && root.nodeType !== 9 && root.nodeType !== 11) return;
    if (root.nodeType === 1) {
      translateAttrs(root);
      translateWholeElement(root);
    }
    const tree = document.createTreeWalker(root, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT);
    let current = tree.currentNode;
    while (current) {
      if (current.nodeType === 3) translateTextNode(current);
      else if (current.nodeType === 1) {
        translateAttrs(current);
        translateWholeElement(current);
      }
      current = tree.nextNode();
    }
  }

  function applyAll() {
    walk(document.documentElement);
    if (document.title) {
      const next = translateExact(document.title, dict.texts, textPatterns);
      if (next) document.title = next;
    }
  }

  if (window[FLAG] && window[FLAG].observer) {
    window[FLAG].dict = dict;
    window[FLAG].applyAll = applyAll;
    applyAll();
    return;
  }

  const observer = new MutationObserver(function (mutations) {
    for (let i = 0; i < mutations.length; i++) {
      const m = mutations[i];
      if (m.type === "characterData") translateTextNode(m.target);
      else if (m.type === "attributes") translateAttrs(m.target);
      else if (m.addedNodes) {
        for (let j = 0; j < m.addedNodes.length; j++) walk(m.addedNodes[j]);
      }
    }
  });

  observer.observe(document.documentElement, {
    subtree: true,
    childList: true,
    characterData: true,
    attributes: true,
    attributeFilter: ATTRS,
  });

  window[FLAG] = { dict: dict, observer: observer, applyAll: applyAll };
  applyAll();
  setInterval(applyAll, 2500);
})(window.__COPILOT_ZH_DICT__);
