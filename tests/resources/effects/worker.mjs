import assert from 'node:assert/strict'
import {getEventListeners} from 'node:events'
import {readFileSync,writeFileSync} from 'node:fs'
import {pathToFileURL} from 'node:url'

const uri = pathToFileURL(process.argv[2])
const entry = new URL('entry.mjs',uri)
const grants = token => ({sources:new Map([['title',token]])})
const idle = {held:0,waiting:0,stopped:false}
const aborted = {name:'AbortError'}
const timer = setTimeout(() => {throw Error('worker check timed out')},20000)

// Start with the unmodified host, including the real Wavelet pool.
const service = await import(uri)
const live = await service.openWorkerPool(entry,{capacity:2,limit:2})
try {
  const send = text => live.submit('title',grants(service.createSource(text)))
  assert.deepEqual(await Promise.all([
    send('π'),send('earth'),send('123456789'),live.submit('title')
  ]),['accepted:π','accepted:earth','declined','declined'])
  assert.deepEqual(live.snapshot(),idle)
  const spent = service.createSource('revoked')
  spent.revoke()
  await assert.rejects(live.submit('title',grants(spent)),/invalid source grant/)
  assert.deepEqual(live.snapshot(),idle)
} finally {
  await live.close()
}

// Delay only the dispatch of a real read. Keep the original message,
// shared reply buffer, worker thread, route and answer function intact.
const js = readFileSync(uri,'utf8')
function alter(source, str, replacement) {
  assert.equal(source.split(str).length,2,'worker host changed')
  return source.replace(str,replacement)
}
const delayed = alter(js,'msg => answer(msg,jobs,route,grants)',
  'msg => globalThis.hold(msg,worker,() => answer(msg,jobs,route,grants))')
const reused = alter(delayed,'current.generation, current.deadline',
  'route.generation, current.deadline')
async function load(file,code) {
  const out = new URL(file,uri)
  writeFileSync(out,code)
  return import(out)
}
const host = await load('held.mjs',delayed)
const mutant = await load('reused.mjs',reused)
let inbox
function waitForRead() {
  assert(!inbox)
  inbox = Promise.withResolvers()
  return inbox.promise
}
globalThis.hold = (message,worker,answer) => {
  assert(inbox)
  const cell = new Int32Array(message.reply,0,1)
  assert.equal(Atomics.load(cell,0),0)
  assert.equal(message.name,'title')
  assert(worker.threadId > 0)
  inbox.resolve({
    worker,
    release(){answer(); return Atomics.load(cell,0)}
  })
  inbox = undefined
}

async function generation(api) {
  const q = await api.openWorkerPool(entry,{capacity:1,limit:1})
  try {
    const send = data => q.submit('title',grants(api.createSource(data)))
    const previous = waitForRead()
    const old = send('old')
    const first = await previous
    const pending = waitForRead()
    const fresh = send('new')
    assert.deepEqual(q.snapshot(),{held:1,waiting:1,stopped:false})
    assert.equal(first.release(),4)
    assert.equal(await old,'accepted:old')
    assert.equal(first.worker.threadId,-1)
    const second = await pending
    // Same pool and slot, different generation. Replay the previous
    // listener while the replacement is waiting to read its own grant.
    const stale = first.release()
    second.release()
    assert.equal(await fresh,'accepted:new')
    assert.equal(second.worker.threadId,-1)
    assert.deepEqual(q.snapshot(),idle)
    return stale
  } finally {
    await q.close()
  }
}
assert.equal(await generation(host),-1)
assert.equal(await generation(mutant),4,'wrong generation must change read status')

const q = await host.openWorkerPool(entry,{capacity:2,limit:2})
try {
  const victim = new AbortController()
  const queued = new AbortController()
  const send = (token,controller) => q.submit('title',{
    ...grants(token),signal:controller?.signal
  })
  const a = waitForRead()
  const skipped = assert.rejects(send(host.createSource('one'),victim),aborted)
  const first = await a
  const secondToken = host.createSource('two')
  const b = waitForRead()
  const secondResult = send(secondToken)
  const second = await b
  assert.notEqual(first.worker.threadId,second.worker.threadId)
  const waiting = assert.rejects(send(host.createSource('three'),queued),aborted)
  assert.deepEqual(q.snapshot(),{held:2,waiting:1,stopped:false})
  queued.abort()
  await waiting
  assert.deepEqual(q.snapshot(),{held:2,waiting:0,stopped:false})

  victim.abort()
  assert.equal(first.release(),-1)
  await skipped
  assert.equal(first.worker.threadId,-1)
  assert.deepEqual(q.snapshot(),{held:1,waiting:0,stopped:false})
  assert(second.worker.threadId > 0)
  assert.deepEqual(getEventListeners(victim.signal,'abort'),[])
  assert.deepEqual(getEventListeners(queued.signal,'abort'),[])
  secondToken.revoke()
  assert.equal(second.release(),-1)
  assert.equal(await secondResult,'declined')
  assert.equal(second.worker.threadId,-1)
  assert.deepEqual(q.snapshot(),idle)

  const last = waitForRead()
  const result = send(host.createSource('healthy'))
  const request = await last
  request.release()
  assert.equal(await result,'accepted:healthy')
  assert.equal(request.worker.threadId,-1)
} finally {
  await q.close()
}
assert.deepEqual(q.snapshot(),{...idle,stopped:true})
delete globalThis.hold
clearTimeout(timer)
console.log('Compiled one-shot worker: concurrency, generation mutant, revoke, queue and running cancellation, join and recovery passed')
