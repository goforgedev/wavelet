import assert from 'node:assert/strict'
import {DatabaseSync} from 'node:sqlite'

// The input source assigns a stable event token. A supervisor generation,
// PID, unique connection and client memory are all disposable.
const intent = [97101n, 1n, 10n]
export async function restoredRequest(site) {
  const producer = site('producer', 2)
  try {
    const id = await producer.send('reserve', ...intent)
    assert.equal(id, 1n, 'retry must recover the original key')
    assert.equal(await producer.send('reserve', 97101n, 2n, 10n), 0n)
    assert.equal(await producer.send('reserve', 97101n, 1n, 11n), 0n)
    return [intent[1], id, intent[2]]
  } finally {
    await producer.stop()
  }
}

export async function producerChecks(site) {
  const db = new DatabaseSync('producer.db', {timeout: 0})
  try {
    db.exec(`
      CREATE TABLE epoch(generation INTEGER NOT NULL) STRICT;
      INSERT INTO epoch VALUES(1);
      CREATE TABLE streams(stream INTEGER PRIMARY KEY, head INTEGER NOT NULL
        CHECK(head>=0)) STRICT;
      INSERT INTO streams VALUES(1,0),(2,0),(3,9223372036854775806);
      CREATE TABLE sent(stream INTEGER PRIMARY KEY REFERENCES streams(stream),
        prefix INTEGER NOT NULL CHECK(prefix>=0)) STRICT;
      INSERT INTO sent VALUES(1,0),(2,0),(3,9223372036854775806);
      CREATE TABLE rotation(last INTEGER NOT NULL) STRICT;
      INSERT INTO rotation VALUES(0);
      CREATE TABLE requests(token INTEGER PRIMARY KEY CHECK(token>0),
        stream INTEGER NOT NULL REFERENCES streams(stream),
        amount INTEGER NOT NULL CHECK(amount>0),
        id INTEGER NOT NULL CHECK(id>0), UNIQUE(stream,id)) STRICT;
      CREATE TRIGGER fixed BEFORE UPDATE ON requests
        BEGIN SELECT RAISE(ABORT,'immutable'); END;
      CREATE TRIGGER keep BEFORE DELETE ON requests
        BEGIN SELECT RAISE(ABORT,'retained'); END;`)
    function state(head) {
      const row = db.prepare('SELECT head FROM streams WHERE stream=1').get()
      assert.equal(row.head, head, 'producer head must match the durable row')
      const saved = db.prepare('SELECT * FROM requests WHERE stream=1')
      saved.setReturnArrays(true)
      assert.deepEqual(saved.all(), head ? [[97101, 1, 10, 1]] : [])
    }
    const worker = site('producer', 1)
    for (const bad of [[0n,1n,1n],[1n,5n,1n],[1n,1n,0n]]) {
      assert.equal(await worker.send('reserve', ...bad), 0n)
    }
    // A reader can block COMMIT even after BEGIN IMMEDIATE succeeds.
    db.exec("BEGIN")
    state(0)
    assert.equal(await worker.send('reserve', ...intent), -1n)
    db.exec("ROLLBACK")
    state(0)
    db.exec('CREATE TRIGGER blocked BEFORE INSERT ON requests BEGIN SELECT RAISE(IGNORE); END')
    assert.equal(await worker.send('reserve', ...intent), 0n)
    state(0)
    db.exec('DROP TRIGGER blocked')
    for (const point of ['advance', 'before', 'after']) {
      const child = site('producer', 1, point)
      assert.equal(await child.send('reserve', ...intent), point)
      if (point !== 'after') {
        state(0)
        assert.equal(await worker.send('reserve', ...intent), -1n)
      } else {
        state(1)
      }
      await child.kill()
      state(point === 'after' ? 1 : 0)
    }
    db.exec('UPDATE epoch SET generation=2')
    assert.equal(await worker.send('reserve', ...intent), 0n)
    assert.equal(await worker.send('reserve', 97102n, 1n, 10n), 0n)
    await worker.stop()
    const a = site('producer', 2)
    const b = site('producer', 2)
    const max = (1n << 63n) - 1n
    assert.equal(await a.send('reserve', max, 3n, 1n), max)
    assert.equal(await a.send('reserve', 99n, 3n, 1n), 0n)
    assert.equal(await b.send('reserve', max, 3n, 1n), max)
    const results = await Promise.all([a,b].map(child =>
      child.send('reserve', 8n, 2n, 10n)))
    assert(results.includes(1n))
    assert(results.every(id => id === -1n || id === 1n))
    assert.equal(await b.send('reserve', 8n, 2n, 10n), 1n)
    assert.equal(await a.send('reserve', 9n, 2n, 10n), 2n)
    assert.equal(await b.send('reserve', 8n, 2n, 10n), 1n)
    assert.equal(await a.send('reserve', 8n, 2n, 11n), 0n)
    assert.throws(() => db.exec('DELETE FROM requests'), /retained/)
    assert.throws(() => db.exec('UPDATE requests SET amount=19'), /immutable/)
    state(1)
    await Promise.all([a.stop(),b.stop()])
  } finally {
    db.close()
  }
  console.log('Producer retained one key across crashes, replacement and retries')
  return restoredRequest(site)
}
