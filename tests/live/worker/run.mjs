import { Worker, MessageChannel } from 'node:worker_threads'
import { once } from 'node:events'
import assert from 'node:assert/strict'
import * as host from 'wavelet-node/endpoint.mjs'

const deadline = setTimeout(() => { throw Error('endpoint timed out') }, 15000)
const start = new MessageChannel()
const ab = new MessageChannel()
const bc = new MessageChannel()
function spawn(previous, next) {
  return new Worker(new URL('./worker.mjs', import.meta.url), {
    workerData: { previous, next }, transferList: next ? [previous, next] : [previous]
  })
}
const a = spawn(start.port2, ab.port1)
const b = spawn(ab.port2, bc.port1)
const c = spawn(bc.port2)
function issue() {
  const { port1, port2 } = new MessageChannel()
  const state = new Int32Array(new SharedArrayBuffer(4))
  const messages = []
  port1.on('message', msg => messages.push(msg))
  const closed = once(port1, 'close').then(() => messages)
  return { grant: { address: port2, state }, closed }
}
async function arrive(worker, action) {
  const arrived = once(worker, 'message')
  await action()
  assert.deepEqual(await arrived, ['arrived'])
}
async function dispatch(worker, op, expected = true) {
  const result = once(worker, 'message')
  worker.postMessage(op)
  assert.deepEqual(await result, [expected])
}
async function route() {
  const { grant, closed } = issue()
  await arrive(a, () => start.port1.postMessage(grant, [grant.address]))
  await arrive(b, () => dispatch(a, 1n))
  await arrive(c, () => dispatch(b, 1n))
  return { state: grant.state, closed }
}
try {
  const first = await route()
  await dispatch(c, 2n)
  assert.equal(Atomics.compareExchange(first.state, 0, 0, 2), 1)
  assert.deepEqual(await first.closed, [42n])

  const cancelled = await route()
  assert.equal(Atomics.compareExchange(cancelled.state, 0, 0, 2), 0)
  await dispatch(c, 2n, false)
  assert.deepEqual(await cancelled.closed, [])
  assert.equal(Atomics.load(cancelled.state, 0), 2)

  const abandoned = await route()
  await dispatch(c, 3n)
  assert.deepEqual(await abandoned.closed, [])
  assert.equal(Atomics.load(abandoned.state, 0), 3)

  const missing = await route()
  await dispatch(c, 1n, false)
  assert.deepEqual(await missing.closed, [])
  assert.equal(Atomics.load(missing.state, 0), 3)

  const failed = await route()
  await c.terminate()
  assert.deepEqual(await failed.closed, [])
  assert.equal(Atomics.compareExchange(failed.state, 0, 0, 2), 0)

  const replacement = new MessageChannel()
  const resumed = spawn(replacement.port2)
  try {
    const retry = issue()
    await arrive(resumed, () => replacement.port1.postMessage(
      retry.grant, [retry.grant.address]))
    await dispatch(resumed, 2n)
    assert.deepEqual(await retry.closed, [42n])
    assert.equal(Atomics.load(failed.state, 0), 2)
  } finally {
    await resumed.terminate()
    replacement.port1.close()
  }

  let stale
  const trap = issue()
  assert.throws(() => host.runHandler(trap.grant, null, () => {
    stale = host.claimEndpoint()
    assert.ok(stale)
    throw Error('trap')
  }), /trap/)
  assert.deepEqual(await trap.closed, [])
  const fresh = issue()
  host.runHandler(fresh.grant, null, () => {
    const key = host.claimEndpoint()
    assert.notEqual(key, stale)
    assert.equal(host.claimEndpoint(), '')
    assert.equal(host.sendEndpoint(stale, 1n), false)
    assert.equal(host.sendEndpoint(key, 42n), true)
    assert.equal(host.sendEndpoint(key, 1n), false)
  })
  assert.deepEqual(await fresh.closed, [42n])
  console.log('One-use reply, two transfers, cancellation, traps and exit passed')
} finally {
  start.port1.close()
  await Promise.all([a, b, c].map(worker => worker.terminate()))
  clearTimeout(deadline)
}
