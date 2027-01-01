import assert from 'node:assert/strict'
import {readFileSync, writeFileSync, appendFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
import {createSource, openCalculationPool} from './workers.mjs'

const file = name => new URL(name, import.meta.url)
const bytes = name => readFileSync(file(name + '.wasm'))
const open = (opts = {}) =>
  openCalculationPool(bytes('scale'), 'Symbols.scale', 'Int Int', opts)
const input = [{source:'amount'}]
const grant = token => ({sources:new Map([['amount',token]])})
process.env.WVL_PARENT_FIXTURE = 'parent-only'

const probe = file('probe.txt')
writeFileSync(probe, 'ungranted')
if (process.argv.includes('--probe')) {
  // The private test copy of the trusted host tries ordinary Node APIs.
  // Any newly available authority fails before the calculation runs.
  appendFileSync(file('scalar.mjs'), `
import assert from 'node:assert/strict'
import {readFileSync, writeFileSync} from 'node:fs'
import {spawnSync} from 'node:child_process'
const probe = ${JSON.stringify(fileURLToPath(probe))}
const denied = {code:'ERR_ACCESS_DENIED'}
assert.equal(process.env.WVL_PARENT_FIXTURE, undefined)
assert.throws(() => readFileSync(probe), denied)
assert.throws(() => writeFileSync(probe, 'forbidden'), denied)
assert.throws(() => spawnSync(process.execPath,['--version']), denied)
`)
  const q = await open()
  assert.equal(await q.submit([21n]), 42n)
  await q.close()
  assert.equal(readFileSync(probe,'utf8'), 'ungranted')
  console.log('Parent environment absent, file reads, writes and process launch denied')
  process.exit(0)
}

await assert.rejects(
  openCalculationPool(bytes('ambient'), 'ConsoleApp.main', 'Int'), /import-free/)
await assert.rejects(
  openCalculationPool(bytes('choose'), 'Symbols.choose', 'Bool'), /signature/)
await assert.rejects(
  openCalculationPool(file('entry.mjs'), 'Symbols.scale', 'Int Int'), /Wasm/)
const code = bytes('scale')
const queue = await openCalculationPool(code, 'Symbols.scale', 'Int Int',
  {capacity:2,limit:2})
code.fill(0)
const good = createSource('21')
try {
  const answers = await Promise.all([
    queue.submit(input, grant(good)), queue.submit([12n]),
    queue.submit([0n]), queue.submit([9n])])
  assert.deepEqual(answers, [42n,24n,0n,18n])
  assert.deepEqual(queue.snapshot(), {held:0,waiting:0,stopped:false})
  await assert.rejects(queue.submit([1n],{timeoutMs:0}), /deadline/)
  await assert.rejects(queue.submit(input, grant({})), /invalid source/)
} finally {
  await queue.close()
}

const chooser = await openCalculationPool(bytes('choose'),
  'Symbols.choose', 'Char Bool Char Char')
const names = new Map([['flag',createSource('true')],['letter',createSource('🐢')]])
assert.equal(await chooser.submit([{source:'flag'}, {source:'letter'}, 'β'],
  {sources:names}), '🐢')
await chooser.close()

async function refused(args, opts, error) {
  const q = await open()
  try { await assert.rejects(q.submit(args, opts), error) }
  finally { await q.close() }
}
await refused(input, {}, /missing or expired/)
await refused(input, grant(createSource('01')), /expected Int/)
await refused(input, grant(createSource('9223372036854775808')), /expected Int/)
await refused([true],{},/expected Int/)
await refused([-1n],{},/unreachable/)
await refused([1n],{timeoutMs:1},{name:'TimeoutError'})

const waiting = await open({capacity:1,limit:1})
const other = createSource('10')
const first = waiting.submit([1n])
const denied = assert.rejects(waiting.submit(input,grant(other)), /missing or expired/)
other.revoke()
assert.equal(await first,2n)
await denied
await waiting.close()

// Revoking an already submitted input suppresses delivery. The process
// can have seen a scalar already. It never gets the reusable token.
const pending = await open()
const cancelled = assert.rejects(pending.submit(input,grant(good)), /revoked/)
await new Promise(resolve => setImmediate(resolve))
good.revoke()
await cancelled
await pending.close()
await refused(input,grant(good),/invalid source/)

const running = await open()
const controller = new AbortController()
const done = assert.rejects(running.submit([1n],{signal:controller.signal}),
  {name:'AbortError'})
await new Promise(resolve => setImmediate(resolve))
controller.abort()
await done
await running.close()
assert.equal(running.snapshot().held,0)
console.log('Isolated typed calls, grant expiry, cancellation, traps and join passed')
