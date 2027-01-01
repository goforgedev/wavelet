import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {calculation} from './scalar.mjs'
import {runWorker, createSource, openWorkerPool} from './workers.mjs'

function load(key) {
  return new WebAssembly.Module(readFileSync(new URL(key + '.wasm', import.meta.url)))
}
const module = load('choose')
const sig = 'Char Bool Char Char'
assert.deepEqual(WebAssembly.Module.imports(module), [])
assert.deepEqual(WebAssembly.Module.exports(module),
  [{name: 'Symbols.choose', kind: 'function'}])
const choose = calculation(module, 'Symbols.choose', sig)
assert.equal(choose(true, '𐌀', 'β'), '𐌀')
assert.equal(choose(false, 'a', '\0'), '\0')
assert.throws(() => calculation(module, 'Symbols.same', sig), /export/)
assert.throws(() => calculation(module, 'Symbols.choose', 'Bool Int'), /signature/)
assert.throws(() => choose(false, 'a'), /count/)
assert.throws(() => choose(1n, 'a', 'b'), /Bool/)
for (const ch of ['', 'ab', 'é', '\ud800']) {
  assert.throws(() => choose(true, ch, 'a'), /Char/)
}
const raw = new WebAssembly.Instance(module).exports['Symbols.choose']
for (const args of [[-1n,0n,0n],[2n,0n,0n],[1n,0xd800n,0n],[0n,0n,0x110000n]])
  assert.throws(() => raw(...args), WebAssembly.RuntimeError)
const same = calculation(load('same'), 'Symbols.same', 'Bool Int Int')
for (const n of [-(1n<<63n), (1n<<63n)-1n, 0n]) {
  assert.equal(same(n,n), true)
  assert.equal(same(n,42n), false)
}
for (const n of [1n<<63n, -(1n<<63n)-1n, 1, true, '1'])
  assert.throws(() => same(n,0n), /Int/)
const scale = calculation(load('scale'), 'Symbols.scale', 'Int Int')
assert.equal(scale(21n),42n)
assert.throws(() => scale(-1n), WebAssembly.RuntimeError)
assert.throws(() => scale(1n<<62n), WebAssembly.RuntimeError)
assert.throws(() => calculation(load('ambient'), 'ConsoleApp.main', 'Int'),
  /import-free/)
console.log('Single Wasm export, scalar boundaries, traps and no host imports passed')

const entry = new URL('./entry.mjs',import.meta.url)
const grant = text => ({sources:new Map([['amount',createSource(text)]])})
const queue = await openWorkerPool(entry, {capacity:2, limit:4})
try {
  const answers = await Promise.all(['21','17','0','6'].map(text =>
    queue.submit('ignore',grant(text))))
  assert.deepEqual(answers,[42n,34n,0n,12n])
  assert.deepEqual(queue.snapshot(),{held:0,waiting:0,stopped:false})
} finally {
  await queue.close()
}
await assert.rejects(runWorker(entry,'amount'),/missing or invalid amount/)
await assert.rejects(runWorker(entry,'amount',
  {sources:new Map([['other',createSource('10')]])}),/missing or invalid amount/)
await assert.rejects(runWorker(entry,0,grant('9223372036854775808')),/Int/)
const expired = createSource('21')
expired.revoke()
await assert.rejects(runWorker(entry,0,{sources:new Map([['amount',expired]])}),
  /invalid source grant/)
console.log('Fresh Wasm instances, named inputs, retirement and revocation passed')
