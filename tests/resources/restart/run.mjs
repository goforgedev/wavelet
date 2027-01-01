import assert from 'node:assert/strict'
import {execFileSync, fork} from 'node:child_process'
import {once} from 'node:events'
import {copyFileSync, mkdirSync, mkdtempSync, rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {DatabaseSync} from 'node:sqlite'

const work = mkdtempSync(join(tmpdir(), 'wvl-restart-'))
const src = 'tests/resources/restart/'
const db = new DatabaseSync(join(work, 'scratch.db'), {timeout: 0})
const actors = []

function spawn(role, expected = 0) {
  const child = fork(join(work, 'actor.mjs'), [role, String(expected)], {
    cwd: work, serialization: 'advanced'
  })
  const joined = once(child, 'close')
  actors.push({child, joined})
  async function exchange(command) {
    const reply = once(child, 'message')
    if (command !== undefined) child.send(command)
    const [answer] = await Promise.race([
      reply, joined.then(() => { throw Error(role + ' stopped before reply') })
    ])
    return answer
  }
  return {child, joined, exchange}
}

function verify(epoch, balance, rows) {
  const account = db.prepare('SELECT epoch, balance FROM account').get()
  assert.deepEqual([account.epoch, account.balance], [epoch, balance])
  for (const table of ['effects', 'receipts']) {
    const sql = 'SELECT id, amount, epoch FROM ' + table + ' ORDER BY id'
    const actual = db.prepare(sql).all().map(r => [r.id, r.amount, r.epoch])
    assert.deepEqual(actual, rows)
  }
}

async function candidate(expected) {
  const actor = spawn('supervisor', expected)
  assert.equal(await actor.exchange(), 'ready')
  return actor
}

// Send both requests before awaiting either. The winning transaction holds
// the write lock until the harness explicitly asks it to publish.
async function compete(pair) {
  const status = await Promise.all(pair.map(c => c.exchange('reserve')))
  assert.deepEqual([...status].sort(), ['busy', 'reserved'])
  const winner = pair[status.indexOf('reserved')]
  const loser = pair[status.indexOf('busy')]
  assert.equal(await winner.exchange('recover'), 'inactive')
  assert.equal(await loser.exchange('publish'), 'inactive')
  assert.throws(() => db.exec('BEGIN IMMEDIATE'), {
    code: 'ERR_SQLITE_ERROR', errcode: 5
  })
  return [winner, loser]
}

async function interrupt(actor) {
  assert.ok(actor.child.kill('SIGKILL'))
  assert.deepEqual(await actor.joined, [null, 'SIGKILL'])
}

async function recover(actor, expected) {
  assert.deepEqual(await actor.exchange('recover'), expected)
  assert.deepEqual(await actor.joined, [0, null])
}

async function client(epoch) {
  const actor = spawn('client', epoch)
  assert.equal(await actor.exchange(), 'ready')
  actor.write = (id, amount = id * 10) =>
    actor.exchange({op: 'write', id: BigInt(id), amount: BigInt(amount)})
  actor.prune = (base, id, pause = false) =>
    actor.exchange({op: 'prune', base: BigInt(base), id: BigInt(id), pause})
  actor.ready = base => actor.exchange({op:'ready', base:BigInt(base)})
  actor.close = async () => {
    assert.equal(await actor.exchange('close'), 'closed')
    assert.deepEqual(await actor.joined, [0, null])
  }
  return actor
}

function windowState(floor, effects, pending = []) {
  const rows = table => db.prepare(
    'SELECT id,amount FROM ' + table + ' ORDER BY id'
  ).all().map(r => [r.id, r.amount])
  const sorted = [...effects].sort((a, b) => a - b)
  const values = ids => ids.map(id => [id, id * 10])
  assert.deepEqual(rows('effects'), values(sorted))
  const live = sorted.filter(id => id > floor)
  assert.ok(live.length <= 3)
  assert.deepEqual(rows('receipts'), values(live))
  assert.deepEqual(rows('intents'), values([...live, ...pending].sort((a,b) => a-b)))
  const acc = db.prepare('SELECT balance,floor FROM account').get()
  assert.deepEqual([acc.balance, acc.floor],
    [effects.reduce((sum, id) => sum + 10 * id, 0), floor])
}

async function retention() {
  const recorded = [1, 2, 3]
  const old = await client(3)
  const writer = await client(4)
  const other = await client(4)
  db.exec('INSERT INTO intents VALUES (4,40),(5,50),(6,60)')
  assert.equal(await old.prune(0, 2), 'fenced')
  assert.equal(await writer.write(4), 'deferred')
  assert.equal(await writer.prune(0, 4), 'refused')
  assert.equal(await writer.prune(0, 2, true), 'staged')
  assert.equal(await other.prune(0, 3), 'busy')
  assert.equal(await other.write(1), 'busy')
  windowState(0, recorded, [4,5,6])
  await interrupt(writer)
  windowState(0, recorded, [4,5,6])
  assert.equal(await other.write(1), 'recorded')
  assert.equal(await other.prune(0, 2), 'committed')
  windowState(2, recorded, [4,5,6])
  assert.equal(await other.prune(0, 3), 'refused')
  assert.equal(await old.write(2), 'fenced')
  await old.close()
  // A newly supplied intent cannot resurrect a retired ID.
  db.exec('INSERT INTO intents VALUES (1,10)')
  assert.equal(await other.write(1), 'expired')
  assert.equal(await other.write(2, 999), 'expired')
  assert.equal(await other.write(3), 'recorded')
  assert.equal(await other.write(3, 999), 'conflict')
  assert.equal(await other.write(5), 'committed')
  assert.equal(await other.prune(2, 5), 'refused')
  assert.equal(await other.write(6), 'deferred')
  assert.equal(await other.write(4), 'committed')
  recorded.push(4,5)
  db.exec('UPDATE intents SET amount=900 WHERE id=4')
  assert.equal(await other.prune(2, 5), 'refused')
  db.exec('UPDATE intents SET amount=40 WHERE id=4')
  assert.equal(await other.prune(2, 5), 'committed')
  windowState(5, recorded, [6])
  db.exec('INSERT INTO intents VALUES (7,70),(8,80),(9,90)')
  assert.equal(await other.write(8), 'committed')
  assert.equal(await other.ready(5), 'refused')
  assert.equal(await other.write(6), 'committed')
  recorded.push(6,8)
  // Lose the acknowledgement after commit. Observe the database from
  // a different connection, without a success message from the writer.
  // Reproduce the former observer/writer race deterministically. Hold a
  // read snapshot until SQLite refuses the first COMMIT. A replacement
  // transaction could apply work twice, so only retry the commit itself.
  db.exec('BEGIN')
  const cutoff = db.prepare('SELECT floor FROM account')
  assert.equal(cutoff.get().floor, 5)
  const stalled = once(other.child, 'message')
  other.child.send({op:'ready', base:5n, dropReply:true})
  assert.equal((await stalled)[0], 'commit blocked')
  assert.equal(cutoff.get().floor, 5)
  db.exec('ROLLBACK')
  db.exec('PRAGMA busy_timeout=2000')
  try {
    const deadline = performance.now() + 5000
    while (cutoff.get().floor === 5) {
      assert.ok(performance.now() < deadline, 'missing committed cutoff')
      await new Promise(resolve => setImmediate(resolve))
    }
  } finally {
    db.exec('PRAGMA busy_timeout=0')
  }
  await interrupt(other)
  windowState(6, recorded, [7,9])
  const retry = await client(4)
  assert.equal(await retry.ready(5), 'refused')
  assert.equal(await retry.write(6), 'expired')
  assert.equal(await retry.write(8), 'recorded')
  const replacement = await candidate(4)
  assert.equal(await replacement.exchange('reserve'), 'reserved')
  assert.deepEqual(await replacement.exchange('publish'),
    {epoch:5n, id:9n, amount:90n})
  assert.equal(await retry.ready(6), 'fenced')
  await retry.close()
  await recover(replacement, ['committed','recorded','committed'])
  recorded.push(7,9)
  windowState(6, recorded)
  const final = await client(5)
  assert.equal(await final.ready(6), 'committed')
  assert.equal(await final.ready(9), 'refused')
  for (const id of recorded) assert.equal(await final.write(id), 'expired')
  await final.close()
  windowState(9, recorded)
  const empty = await candidate(5)
  assert.equal(await empty.exchange('reserve'), 'reserved')
  assert.deepEqual(await empty.exchange('publish'), {epoch:6n, count:0})
  await recover(empty, [])
  windowState(9, recorded)
  console.log('Lost prune acknowledgement and sparse recovery passed')
}

async function exercise() {
  const first = await candidate(0)
  assert.equal(await first.exchange('reserve'), 'reserved')
  const grant = await first.exchange('publish')
  assert.deepEqual(grant, {epoch: 1n, id: 3n, amount: 30n})
  const worker = spawn('worker')
  assert.equal(await worker.exchange(grant), 'paused')
  assert.equal(await first.exchange('fault'), 'fault window')
  verify(1, 10, [[1, 10, 1]])
  assert.throws(() => db.exec('BEGIN IMMEDIATE'), {
    code: 'ERR_SQLITE_ERROR', errcode: 5
  })
  await interrupt(first)

  // An uncommitted successor must never authorize a job.
  const pair = await Promise.all([candidate(1), candidate(1)])
  const [interrupted, retry] = await compete(pair)
  verify(1, 10, [[1, 10, 1]])
  await interrupt(interrupted)
  verify(1, 10, [[1, 10, 1]])

  const [next, stale] = await compete([retry, await candidate(1)])
  assert.equal((await next.exchange('publish')).epoch, 2n)
  assert.equal(await stale.exchange('reserve'), 'obsolete')
  assert.equal(await stale.exchange('publish'), 'inactive')
  assert.equal(await stale.exchange('recover'), 'inactive')
  assert.equal(await stale.exchange('withdraw'), 'withdrawn')
  assert.deepEqual(await stale.joined, [0, null])
  // The old worker's job has no receipt. Only the epoch bars its write.
  assert.equal(await worker.exchange('resume'), 'fenced')
  assert.deepEqual(await worker.joined, [0, null])
  verify(2, 10, [[1, 10, 1]])
  assert.equal(await next.exchange('mismatch'), 'conflict')
  assert.equal(await next.exchange('second'), 'committed')
  const partial = [[1, 10, 1], [2, 20, 2]]
  verify(2, 30, partial)

  // An explicit later authorization supersedes a healthy process too.
  const third = await candidate(2)
  assert.equal(await third.exchange('reserve'), 'reserved')
  assert.equal((await third.exchange('publish')).epoch, 3n)
  await recover(next, ['fenced', 'fenced'])
  verify(3, 30, partial)
  await recover(third, ['recorded', 'recorded', 'committed'])
  const expected = [...partial, [3, 30, 3]]
  verify(3, 60, expected)

  const again = await candidate(3)
  assert.equal(await again.exchange('reserve'), 'reserved')
  assert.equal((await again.exchange('publish')).epoch, 4n)
  await recover(again, ['recorded', 'recorded', 'recorded'])
  verify(4, 60, expected)
  await retention()
  assert.equal(db.prepare('PRAGMA integrity_check').get().integrity_check, 'ok')
}

let timer
try {
  const pkg = join(work, 'node_modules/restart-fixture')
  mkdirSync(pkg, {recursive: true})
  copyFileSync(src + 'store.mjs', join(pkg, 'store.mjs'))
  copyFileSync(src + 'actor.mjs', join(work, 'actor.mjs'))
  execFileSync(process.argv[2], [
    'web', 'Restart', 'stdlib/resources/pool_protocol.rs.wvl',
    'stdlib/resources/receipt_search.rs.wvl',
    'stdlib/resources/pool.rs.wvl', 'stdlib/resources/receipts.rs.wvl', src + 'store.rs.wvl',
    src + 'restart.rs.wvl', '-o', join(work, 'restart.mjs')
  ], {stdio: 'inherit'})
  db.exec(`
    CREATE TABLE account (epoch INTEGER, balance INTEGER,
      floor INTEGER NOT NULL CHECK(floor>=0)) STRICT;
    INSERT INTO account VALUES (0, 0, 0);
    CREATE TABLE intents (
      id INTEGER PRIMARY KEY, amount INTEGER NOT NULL CHECK(amount>0)
    ) STRICT;
    INSERT INTO intents VALUES (1,10), (2,20), (3,30);
    CREATE TABLE receipts (
      id INTEGER PRIMARY KEY, amount INTEGER NOT NULL CHECK(amount>0),
      epoch INTEGER NOT NULL
    ) STRICT;
    CREATE TABLE effects (id INTEGER, amount INTEGER, epoch INTEGER);
  `)
  await Promise.race([exercise(), new Promise((_, reject) => {
    timer = setTimeout(() => reject(Error('supervisor timeout')), 15000)
  })])
  console.log('SQLite takeover, fencing, recovery and bounded receipt cleanup passed')
} finally {
  clearTimeout(timer)
  for (const {child} of actors) {
    if (child.exitCode === null && child.signalCode === null) {
      child.kill('SIGKILL')
    }
  }
  await Promise.all(actors.map(actor => actor.joined))
  db.close()
  rmSync(work, {recursive: true})
}
