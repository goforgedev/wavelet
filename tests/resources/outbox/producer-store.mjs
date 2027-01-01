// Test port. One process has access to exactly one journal.
import {DatabaseSync} from 'node:sqlite'
import assert from 'node:assert/strict'

const db = new DatabaseSync('producer.db', {timeout: 0})
const point = process.argv[3]
function halt(name) {
  if (point !== name) return
  process.send(name)
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 30000)
  throw Error('missed producer crash barrier')
}
function read(sql, ...args) {
  assert.ok(db.isTransaction)
  const q = db.prepare(sql)
  q.setReadBigInts(true)
  q.setReturnArrays(true)
  return q.get(...args)?.[0]
}
export function beginProducer() {
  try {
    db.exec('BEGIN IMMEDIATE')
    return db.isTransaction
  } catch (e) {
    if (e.errcode === 5) return false
    throw e
  }
}
export const producerEpoch = () => read('SELECT generation FROM epoch')
export const producerHead = s =>
  read('SELECT head FROM streams WHERE stream=?', s) ?? -1n
export const storedId = t =>
  read('SELECT id FROM requests WHERE token=?', t) ?? 0n
export const storedAmount = t =>
  read('SELECT amount FROM requests WHERE token=?', t) ?? 0n
export const storedStream = t =>
  read('SELECT stream FROM requests WHERE token=?', t) ?? 0n
export function advanceProducer(s, old, next) {
  assert.ok(db.isTransaction)
  const change = db.prepare(
    'UPDATE streams SET head=? WHERE stream=? AND head=?')
  change.setReadBigInts(true)
  return change.run(next, s, old).changes === 1n
}
export function recordRequest(t, s, a, id) {
  assert.ok(db.isTransaction)
  halt('advance')
  const q = db.prepare('INSERT INTO requests VALUES(?,?,?,?)')
  q.setReadBigInts(true)
  return q.run(t, s, a, id).changes === 1n
}
export function finishProducer(save) {
  if (save) halt('before')
  db.exec(save ? 'COMMIT' : 'ROLLBACK')
  if (save) halt('after')
  return !db.isTransaction
}
export function close() {
  assert.equal(db.isTransaction, false)
  db.close()
}
