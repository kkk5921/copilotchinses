/* Builds the injectable script: dictionary + translator. */
function buildPayload(dictionary, translatorSource) {
  return (
    "window.__COPILOT_ZH_DICT__ = " +
    JSON.stringify(dictionary) +
    ";\n" +
    translatorSource
  );
}

if (typeof module !== "undefined") {
  module.exports = { buildPayload };
}
