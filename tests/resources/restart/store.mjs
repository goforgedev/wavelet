// Test-only SQLite adapter loaded from a disposable fixture package.
import assert from 'node:assert/strict'
import {DatabaseSync} from 'node:sqlite'

assert.ok(process.send)
const db = new DatabaseSync('scratch.db', {timeout: 0})
function query(sql) {
  const statement = db.prepare(sql)
  statement.setReadBigInts(true)
  return statement
}

export function beginWrite() {
  db.exec('BEGIN IMMEDIATE')
  return db.isTransaction
}
export function currentEpoch() {
  return query('SELECT epoch FROM account').get().epoch
}
export function intent(id) {
  return query('SELECT amount FROM intents WHERE id=?').get(id)?.amount ?? 0n
}
export function receipt(id) {
  return query('SELECT amount FROM receipts WHERE id=?').get(id)?.amount ?? 0n
}
export function addOnce(epoch, id, amount) {
  assert.ok(db.isTransaction)
  const change = db.prepare(
    'UPDATE account SET balance=balance+? WHERE epoch=?'
  ).run(amount, epoch)
  assert.equal(change.changes, 1)
  db.prepare('INSERT INTO effects VALUES (?,?,?)').run(id, amount, epoch)
  db.prepare('INSERT INTO receipts VALUES (?,?,?)').run(id, amount, epoch)
  return true
}
export function commitWrite() {
  try {
    db.exec('COMMIT')
  } catch (error) {
    if (error.code !== 'ERR_SQLITE_ERROR' || error.errcode !== 5) throw error
    assert.ok(db.isTransaction)
    // Test barrier. COMMIT is still pending, no effect has been acknowledged.
    process.send('commit blocked')
    db.exec('PRAGMA busy_timeout=2000')
    try {
      db.exec('COMMIT')
    } finally {
      db.exec('PRAGMA busy_timeout=0')
    }
  }
  return !db.isTransaction
}
export function discardWrite() {
  db.exec('ROLLBACK')
  return !db.isTransaction
}

// A contender gets one immutable observation from the harness. Only
// SQLITE_BUSY before acquisition is a normal refusal here.
export function tryBegin() {
  try {
    return beginWrite()
  } catch (error) {
    if (error.code !== 'ERR_SQLITE_ERROR' || error.errcode !== 5) throw error
    assert.equal(db.isTransaction, false)
    return false
  }
}
export function advance(epoch) {
  assert.ok(db.isTransaction)
  return db.prepare(
    'UPDATE account SET epoch=epoch+1 WHERE epoch=?'
  ).run(epoch).changes === 1
}
export function snapshot(size) {
  assert.ok(db.isTransaction)
  return query(`SELECT id,amount FROM intents, account
    WHERE id > floor AND id - floor <= ? ORDER BY id`).all(size)
}
export function close() {
  assert.equal(db.isTransaction, false)
  db.close()
}

export function retiredThrough() {
  assert.ok(db.isTransaction)
  return query('SELECT floor FROM account').get().floor
}
export function matched(base, last) {
  assert.ok(db.isTransaction)
  return query(`SELECT count(*) AS n FROM receipts JOIN intents USING(id,amount)
    WHERE id > ? AND id <= ?`).get(base, last).n
}
export function compact(epoch, base, last) {
  assert.ok(db.isTransaction)
  assert.equal(db.prepare(`UPDATE account SET floor=?
    WHERE epoch=? AND floor=?`).run(last, epoch, base).changes, 1)
  for (const table of ['receipts', 'intents']) {
    db.prepare('DELETE FROM ' + table + ' WHERE id <= ?').run(last)
  }
  return true
}
