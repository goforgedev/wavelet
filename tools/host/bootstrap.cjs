// Check the exact bytes before executing any part of a previous compiler.
// Keep the input in a private staging directory after verification.
const fs = require('node:fs')
const {createHash} = require('node:crypto')
const digest = bytes => createHash('sha256').update(bytes).digest('hex')
const [operation, source, out] = process.argv.slice(2)
const seed = 'b6c750c0d2baf0e9c8653342a84f7da1e7ca7cff7f1ac099f6c605144cda331e'
const beta15 = 'a5b94f482e8388b0ff7c6b37b802bdd7d6188dc3cbe2797982c891152a3f0c37'
const prefix = '08403d1685e6fa0db40200ca2ae3f938ec6810c3139d7bce78aebfb02efaad59'
const abi = 'dcb8a64f4b66f16d4a94723ff39a8684dbf8b2fa53866eb1b747d39cb4156c82'
// The seed has its own full-file identity. Current self-rebuilds may
// replace generated Wavelet only. Pin the entire Node transport, including
// the code outside the SEED declaration that implements process and file I/O.
const transport = '31acbaf7a1ac1db25c871f6606a2c5275de2a19f4f26ec4a51b68d2bad24f0f8'
function frame(bytes, current) {
  const text = new TextDecoder('utf-8', {fatal:true, ignoreBOM:true}).decode(bytes)
  const [head, rest, extra] = text.split('\n// WAVELET-BEGIN\n')
  const [body, tail, second] = (rest || '').split('\n// WAVELET-END\n')
  if (!head || !body || !tail || extra !== undefined || second !== undefined)
    throw Error('expected one generated Wavelet section')
  if (digest(head) !== prefix) throw Error('runtime prefix changed')
  const declarations = tail.split('\n').filter(l => l.startsWith('const SEED='))
  if (declarations.length !== 1 || digest(declarations[0]) !== abi)
    throw Error('primitive ABI changed')
  if (current && digest(tail) !== transport) throw Error('host transport changed')
  return {prefix, abi, compiler: digest(body), transport: digest(tail)}
}
const bytes = fs.readFileSync(source)
if (operation === 'stage-beta12' && out) {
  if (digest(bytes) !== seed)
    throw Error('expected the published @goforgedev/wavelet@0.25.0-beta.12 executable')
  frame(bytes, false)
  fs.writeFileSync(out, bytes, {mode:0o700, flag:'wx'})
} else if (operation === 'stage-beta15' && out) {
  if (digest(bytes) !== beta15)
    throw Error('expected the published @goforgedev/wavelet@0.25.0-beta.15 executable')
  const upgraded = Buffer.from(require('./loading.cjs')(bytes.toString('utf8')))
  frame(upgraded, true)
  fs.writeFileSync(out, upgraded, {mode:0o700, flag:'wx'})
} else if (operation === 'inspect' && !out) {
  console.log(JSON.stringify(frame(bytes, true)))
} else throw Error('expected stage-beta12 or stage-beta15 FILE NEWFILE or inspect FILE')
