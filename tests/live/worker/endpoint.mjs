// Trusted synchronous edge of one worker. Only the private channel to the
// successor accepts transfers. A data frame never supplies the receiver.
// 0 open, 1 send reserved, 2 cancelled by client, 3 abandoned.
import { randomUUID } from 'node:crypto'
import { MessagePort } from 'node:worker_threads'

let current

export function runHandler(grant, successor, callback) {
  if (current || !(grant.address instanceof MessagePort) ||
      !(grant.state instanceof Int32Array) || grant.state.length !== 1 ||
      !(grant.state.buffer instanceof SharedArrayBuffer)) {
    throw Error('invalid or nested endpoint')
  }
  const item = { grant, successor, key: randomUUID(), claimed: false }
  current = item
  try {
    return callback()
  } finally {
    if (current === item) {
      current = undefined
      // A throwing worker or a callback that never claimed its grant.
      Atomics.compareExchange(grant.state, 0, 0, 3)
      grant.address.close()
    }
  }
}

export function claimEndpoint() {
  if (!current || current.claimed ||
      Atomics.load(current.grant.state, 0) !== 0) return ''
  current.claimed = true
  return current.key
}

function take(key) {
  if (!current?.claimed || key !== current.key) return
  const item = current
  current = undefined
  return item
}

export function moveEndpoint(key) {
  const item = take(key)
  if (!item) return false
  const { grant, successor } = item
  if (successor && Atomics.load(grant.state, 0) === 0) {
    try {
      successor.postMessage(grant, [grant.address])
      return true
    } catch {
      // Transfer failed synchronously. The caller spent its grant.
    }
  }
  Atomics.compareExchange(grant.state, 0, 0, 3)
  grant.address.close()
  return false
}

function finish(key, next, value) {
  const item = take(key)
  if (!item) return false
  const { address, state } = item.grant
  try {
    if (Atomics.compareExchange(state, 0, 0, next) !== 0) return false
    if (next === 1) address.postMessage(value)
    return true
  } finally {
    address.close()
  }
}

export function sendEndpoint(key, value) {
  return finish(key, 1, value)
}

export function dropEndpoint(key) {
  return finish(key, 3)
}
