// BrowserStorage scopes and tags new values. This binding lets a Wavelet
// application share untagged keys with an existing same-origin application.
export function readRawText(key, fallback) {
  try {
    const value = globalThis.localStorage.getItem(key)
    return value !== null && value.length <= 1048576 &&
      !/[\uD800-\uDFFF]/u.test(value) ? value : fallback
  } catch {
    return fallback
  }
}

export function writeRawText(key, value) {
  try {
    if (value.length > 1048576 || /[\uD800-\uDFFF]/u.test(value)) return false
    globalThis.localStorage.setItem(key, value)
    return true
  } catch {
    return false
  }
}
