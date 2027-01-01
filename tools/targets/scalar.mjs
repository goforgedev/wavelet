// Shared host boundary for trusted Wavelet build artifacts. Instantiate
// with no ambient imports. JS would otherwise coerce or wrap arguments.
const words = new Set(['Int', 'Char', 'Bool'])
function scalar(n) {
  return n >= 0n && n <= 0x10ffffn && (n < 0xd800n || n > 0xdfffn)
}

function pack(type, value) {
  if (type === 'Int' && typeof value === 'bigint' &&
      BigInt.asIntN(64, value) === value) return value
  if (type === 'Bool' && typeof value === 'boolean') return value ? 1n : 0n
  if (type === 'Char' && typeof value === 'string' &&
      value.length > 0 && value.length <= 2) {
    const code = value.codePointAt(0)
    if (scalar(BigInt(code)) && String.fromCodePoint(code) === value)
      return BigInt(code)
  }
  throw TypeError('expected Wavelet ' + type)
}

function unpack(type, value) {
  if (typeof value === 'bigint') {
    if (type === 'Int') return value
    if (type === 'Bool' && (value === 0n || value === 1n)) return value === 1n
    if (type === 'Char' && scalar(value)) return String.fromCodePoint(Number(value))
  }
  throw TypeError('invalid Wavelet result')
}

export function calculation(module, name, signature) {
  const api = WebAssembly.Module
  const exports = api.exports(module)
  if (api.imports(module).length || exports.length !== 1 ||
      exports[0].kind !== 'function' || exports[0].name !== name)
    throw TypeError('expected one import-free Wavelet export')
  const meta = api.customSections(module, 'wavelet.scalar.1')
  if (meta.length !== 1 ||
      new TextDecoder('utf8', {fatal: true}).decode(meta[0]) !== signature)
    throw TypeError('Wavelet calculation signature mismatch')
  const [result, ...args] = signature.split(' ')
  if (![result, ...args].every(t => words.has(t)))
    throw TypeError('invalid Wavelet scalar descriptor')
  const fn = new WebAssembly.Instance(module, {}).exports[name]
  if (fn.length !== args.length) throw TypeError('Wavelet arity mismatch')
  return (...values) => {
    if (values.length !== args.length) throw TypeError('wrong argument count')
    return unpack(result, fn(...args.map((t, i) => pack(t, values[i]))))
  }
}

// Match a public preview to the service's trusted deployment record.
// Keep one private snapshot across both async operations. In particular,
// Buffer.slice() in Node would leave the validated bytes caller-writable.
export async function verifiedCalculation(bytes, expected, name, signature) {
  if (!(bytes instanceof Uint8Array))
    throw TypeError('expected Wavelet calculation bytes')
  if (typeof expected !== 'string' || !/^[0-9a-f]{64}$/.test(expected))
    throw TypeError('expected SHA-256 from the Wavelet deployment record')
  const copy = new Uint8Array(bytes)
  const hash = await globalThis.crypto.subtle.digest('SHA-256', copy)
  const actual = Array.from(new Uint8Array(hash),
    b => b.toString(16).padStart(2, '0')).join('')
  if (actual !== expected) throw Error('Wavelet calculation digest mismatch')
  return calculation(await WebAssembly.compile(copy), name, signature)
}

// Register a fixed set of trusted deployment records before opening a
// channel. A caller supplies only the digest, never a URL or code.
// A lookup returns a fresh byte copy for transfer to a worker.
export async function calculationSet(entries) {
  const registered = new Map()
  for (const {expected, name, signature, bytes} of entries) {
    if (registered.has(expected)) throw TypeError('duplicate calculation')
    if (!(bytes instanceof Uint8Array) || bytes.length > 8 * 1024 * 1024)
      throw TypeError('expected at most 8 MiB of calculation bytes')
    const copy = new Uint8Array(bytes)
    const call = await verifiedCalculation(copy, expected, name, signature)
    registered.set(expected, () => ({
      name, signature, call, bytes: copy.slice()
    }))
  }
  return digest => registered.get(digest)?.()
}
