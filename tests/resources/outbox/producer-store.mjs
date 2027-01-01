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
  // Two simultaneous BEGIN IMMEDIATE attempts can briefly share a read
  // lock. Keep writer admission nonblocking. Allow only the winning
  // COMMIT a bounded interval to outlast the losing contender's read.
  if (save) db.exec('PRAGMA busy_timeout=250')
  try {
    db.exec(save ? 'COMMIT' : 'ROLLBACK')
  } catch (e) {
    if (!save || e.errcode !== 5 || !db.isTransaction) throw e
    db.exec('ROLLBACK')
    assert.equal(db.isTransaction, false)
    return false
  } finally {
    if (save) db.exec('PRAGMA busy_timeout=0')
  }
  if (save) halt('after')
  return !db.isTransaction
}
export function close() {
  assert.equal(db.isTransaction, false)
  db.close()
}

export const scanPosition = () => read('SELECT last FROM rotation')
export const nextStream = after => read(`
  SELECT s.stream FROM streams AS s JOIN sent USING(stream)
  WHERE s.stream>? AND s.head>sent.prefix ORDER BY s.stream LIMIT 1`, after) ?? 0n
export const sentThrough = s =>
  read('SELECT prefix FROM sent WHERE stream=?', s) ?? -1n
export const requestAmount = (s,i) =>
  read('SELECT amount FROM requests WHERE stream=? AND id=?', s,i) ?? 0n
export function rotateStream(s) {
  assert.ok(db.isTransaction)
  return db.prepare('UPDATE rotation SET last=?').run(s).changes === 1
}
export function recordAdmission(s, prior, id) {
  assert.ok(db.isTransaction)
  const save = db.prepare('UPDATE sent SET prefix=? WHERE stream=? AND prefix=?')
  save.setReadBigInts(true)
  return save.run(id, s, prior).changes === 1n
}
