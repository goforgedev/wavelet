// Test transport. A command contains a local correlation label, never
// a permission. Only an actual MessagePort in the inbox confers a right.
import assert from 'node:assert/strict'
import { parentPort } from 'node:worker_threads'
import * as host from 'wavelet-node/endpoint.mjs'

const inbox = new Map()
let turn
export function admit(grant) {
  assert.ok(!inbox.has(grant.id))
  inbox.set(grant.id, grant)
}

export function nextCommand() {
  assert.ok(!turn.current)
  turn.current = turn.items.shift()
  return turn.current?.op ?? 0n
}

export function withEndpoint(op, done) {
  const { id } = turn.current
  if (turn.current.op === 4n) assert.ok(op === 2n || op === 3n)
  else assert.equal(op, turn.current.op)
  turn.current = undefined
  const grant = inbox.get(id)
  inbox.delete(id)
  const invoke = () => turn.agent.dispatch(op, (grant?.value ?? 0n) + done)
  const result = grant ? host.runHandler(grant, turn.next, invoke) : invoke()
  if (!grant) assert.equal(result, false)
  if (op === 1n && result) {
    // A saved JS alias is detached even outside Wavelet's linear checker.
    assert.throws(() => parentPort.postMessage('leak', [grant.address]),
      { name: 'DataCloneError' })
  }
  assert.equal(host.claimEndpoint(), '')
  assert.equal(turn.agent.dispatch(2n, 999n), false)
  turn.results.push(result)
  return result
}

export function offers() {
  assert.equal(inbox.size, 2)
  return Array.from(inbox.keys(), id => ({ id, op: 4n }))
}

export function run(agent, next, items) {
  assert.ok(!turn)
  turn = { agent, next, items, results: [] }
  try {
    const done = agent.serve(0n)
    assert.equal(items.length, 0)
    assert.equal(done, BigInt(turn.results.filter(Boolean).length))
    return turn.results
  } finally {
    turn = undefined
  }
}
