export interface BrowserCapabilities {
  abortController: boolean;
  cryptoDigest: boolean;
  fetch: boolean;
  indexedDB: boolean;
  textDecoder: boolean;
  url: boolean;
}

export type BrowserSupportState = "supported-browser" | "unsupported-browser";

export function browserSupportState(capabilities: BrowserCapabilities): BrowserSupportState {
  return Object.values(capabilities).every(Boolean)
    ? "supported-browser"
    : "unsupported-browser";
}

export function currentBrowserCapabilities(): BrowserCapabilities {
  return {
    abortController: typeof globalThis.AbortController === "function",
    cryptoDigest: typeof globalThis.crypto?.subtle?.digest === "function",
    fetch: typeof globalThis.fetch === "function",
    indexedDB: typeof globalThis.indexedDB?.open === "function",
    textDecoder: typeof globalThis.TextDecoder === "function",
    url: typeof globalThis.URL === "function",
  };
}
