// Fixed operations for one site per child. No process writing an effect
// has a connection to the sender database.
import assert from 'node:assert/strict'
import {DatabaseSync} from 'node:sqlite'

const [site, at] = process.argv.slice(2)
assert.ok(site === 'sender' || site === 'receiver')
const db = new DatabaseSync(site + '.db', {timeout: 0})
const wait = new Int32Array(new SharedArrayBuffer(4))

// The harness observes the exact transaction boundary, then kills and
// joins the child. A missing kill fails the run instead of continuing.
function barrier(point) {
  if (at !== point) return
  process.send(point)
  Atomics.wait(wait, 0, 0, 30000)
  throw Error('missed crash barrier')
}

function scalar(sql, ...args) {
  const q = db.prepare(sql)
  q.setReadBigInts(true)
  q.setReturnArrays(true)
  return q.get(...args)?.[0] ?? 0n
}

export function tryBegin() {
  try {
    db.exec('BEGIN IMMEDIATE')
    return db.isTransaction
  } catch (error) {
    if (error.errcode === 5) return false
    throw error
  }
}

export function commit() {
  barrier('before')
  // Two simultaneous BEGIN IMMEDIATE attempts can briefly share a read
  // lock. Keep writer admission nonblocking. Allow only the winning
  // COMMIT a bounded interval to outlast the losing contender's read.
  db.exec('PRAGMA busy_timeout=250')
  try {
    db.exec('COMMIT')
  } catch (e) {
    if (e.errcode !== 5 || !db.isTransaction) throw e
    db.exec('ROLLBACK')
    assert.equal(db.isTransaction, false)
    return false
  } finally {
    db.exec('PRAGMA busy_timeout=0')
  }
  barrier('after')
  return !db.isTransaction
}

export function rollback() {
  db.exec('ROLLBACK')
  return !db.isTransaction
}

export const epoch = () => scalar('SELECT generation FROM sender')
export const pending = (s, i) => scalar(
  'SELECT amount FROM jobs WHERE stream=? AND id=? AND done=0', s, i)
export function confirm(s, i, a) {
  assert.ok(db.isTransaction)
  return db.prepare(`UPDATE jobs SET done=1 WHERE stream=? AND id=?
    AND done=0 AND amount=?`).run(s, i, a).changes === 1
}

export const floorOf = s => scalar('SELECT COALESCE((SELECT base FROM floors WHERE stream=?), -1)', s)
export const saved = (s, i) => scalar(
  'SELECT amount FROM receipts WHERE stream=? AND id=?', s, i)

export function record(s, i, a) {
  assert.ok(db.isTransaction)
  db.prepare('INSERT INTO effects VALUES (?,?,?)').run(s, i, a)
  barrier('during')
  db.prepare('INSERT INTO receipts VALUES (?,?,?)').run(s, i, a)
  return true
}

export function close() {
  assert.equal(db.isTransaction, false)
  db.close()
}

const table = site === 'sender' ? 'jobs' : 'receipts'
const eligible = site === 'sender' ? ' AND done=1' : ''
const range = ' WHERE stream=? AND id>? AND id<=?' + eligible
export function completed(s, base, last) {
  assert.ok(db.isTransaction)
  return scalar('SELECT count(*) FROM ' + table + range, s, base, last)
}
export function retire(s, base, last) {
  assert.ok(db.isTransaction)
  const change = db.prepare(
    'UPDATE floors SET base=? WHERE stream=? AND base=? AND base<?')
  if (change.run(last, s, base, last).changes !== 1) return false
  const drop = db.prepare('DELETE FROM ' + table + range)
  drop.setReadBigInts(true)
  return drop.run(s, base, last).changes === last - base
}

export const headOf = s => scalar(
  'SELECT COALESCE((SELECT head FROM accounts WHERE stream=?),-1)', s)
export const balanceOf = s => scalar(
  'SELECT balance FROM accounts WHERE stream=?', s)
export const jobAmount = (s, i) => scalar(
  'SELECT amount FROM jobs WHERE stream=? AND id=?', s, i)

export function debit(s, oldHead, oldBalance, head, balance) {
  assert.ok(db.isTransaction)
  return db.prepare(`UPDATE accounts SET head=?,balance=?
    WHERE stream=? AND head=? AND balance=?`)
    .run(head, balance, s, oldHead, oldBalance).changes === 1
}

export function appendJob(s, i, a) {
  assert.ok(db.isTransaction)
  barrier('debit')
  return db.prepare('INSERT INTO jobs(stream,id,amount) VALUES (?,?,?)')
    .run(s, i, a).changes === 1
}
