import {producerChecks, restoredRequest} from './producer-check.mjs'
import assert from 'node:assert/strict'
import {live, site} from './workers.mjs'
import {DatabaseSync} from 'node:sqlite'

let sender = new DatabaseSync('sender.db', {timeout: 0})
let receiver = new DatabaseSync('receiver.db', {timeout: 0})
const rows = (db, sql) => db.prepare(sql).all().map(row => Object.values(row))
const effects = () => rows(receiver, 'SELECT * FROM effects ORDER BY stream,id')
const accounts = () => rows(sender,
  'SELECT stream,head,balance FROM accounts ORDER BY stream')
const pending = () => rows(sender,
  'SELECT stream,id,amount FROM jobs WHERE done=0 ORDER BY stream,id')

// Exercise the trusted route. A sender may have lost its admission
// response, yet have finished delivery before the producer can retry.
async function reconcile(p, sender, job) {
  const [s,i,amount] = job
  assert.equal(await p.send('reserve',97100n+i,s,amount),i)
  const status = await sender.send('admit',...job)
  assert.equal(status,'existing')
  assert.equal(await p.send('settle',...job,status),i)
}
const busy = db => assert.throws(() => db.exec('BEGIN IMMEDIATE'), {errcode: 5})
async function deliver(dest, request, expected) {
  const {status, receipt} = await dest.send('deliver', ...request)
  assert.equal(status, expected)
  assert.deepEqual(receipt, ['applied', 'replay'].includes(expected) ? request : [])
  return receipt
}

try {
  sender.exec(`
    CREATE TABLE floors(stream INTEGER PRIMARY KEY, base INTEGER NOT NULL) STRICT;
    INSERT INTO floors VALUES (1,0),(2,0);
    CREATE TABLE sender(generation INTEGER NOT NULL) STRICT;
    INSERT INTO sender VALUES (1);
    CREATE TABLE accounts(stream INTEGER PRIMARY KEY,
      head INTEGER NOT NULL CHECK(head>=0),
      balance INTEGER NOT NULL CHECK(balance>=0)) STRICT;
    INSERT INTO accounts VALUES (1,0,150),(2,0,10);
    CREATE TABLE jobs(stream INTEGER, id INTEGER, amount INTEGER NOT NULL
      CHECK(amount>0), done INTEGER NOT NULL DEFAULT 0 CHECK(done IN (0,1)),
      PRIMARY KEY(stream,id)) STRICT;
    CREATE TRIGGER immutable BEFORE UPDATE OF stream,id,amount ON jobs
      BEGIN SELECT RAISE(ABORT,'immutable job'); END;`)
  receiver.exec(`
    CREATE TABLE floors(stream INTEGER PRIMARY KEY, base INTEGER NOT NULL) STRICT;
    INSERT INTO floors VALUES (1,0),(2,0);
    CREATE TABLE receipts(stream INTEGER,id INTEGER,amount INTEGER NOT NULL
      CHECK(amount>0), PRIMARY KEY(stream,id)) STRICT;
    CREATE TABLE effects(stream INTEGER,id INTEGER,amount INTEGER) STRICT;`)

  const old = site('sender', 1)
  const first = await producerChecks(site)
  for (const args of [[1n,2n,10n],[1n,1n,0n],[3n,1n,1n],[1n,1n,151n]]) {
    assert.equal(await old.send('admit', ...args), 'refused')
  }
  sender.exec('BEGIN')
  assert.deepEqual(pending(), [])
  assert.equal(await old.send('admit', ...first), 'busy')
  sender.exec('ROLLBACK')
  assert.deepEqual(accounts(), [[1,0,150],[2,0,10]])
  sender.exec(`CREATE TRIGGER blocked BEFORE INSERT ON jobs
    BEGIN SELECT RAISE(IGNORE); END;`)
  assert.equal(await old.send('admit', ...first), 'refused',
    'failed append must abort admission')
  sender.exec('DROP TRIGGER blocked')
  assert.deepEqual(accounts(), [[1,0,150],[2,0,10]])
  assert.deepEqual(pending(), [])
  // No other connection can observe the debit or send an uncommitted job.
  const conflict = [1n, 1n, 11n]
  for (const point of ['debit', 'before']) {
    const crash = site('sender', 1, point)
    assert.equal(await crash.send('admit', ...first), point)
    busy(sender)
    assert.deepEqual(await old.send('read', 1n, 1n), [1n,1n,0n])
    assert.deepEqual(accounts(), [[1,0,150],[2,0,10]])
    assert.deepEqual(pending(), [])
    for (const args of [first, conflict]) {
      assert.equal(await old.send('admit', ...args), 'busy')
    }
    await crash.kill()
    assert.deepEqual(accounts(), [[1,0,150],[2,0,10]])
    assert.deepEqual(pending(), [])
  }
  const lostAdmission = site('sender', 1, 'after')
  assert.equal(await lostAdmission.send('admit', ...first), 'after')
  assert.deepEqual(accounts(), [[1,1,140],[2,0,10]],
    'committed job must debit its account')
  assert.deepEqual(pending(), [[1,1,10]])
  assert.equal(await old.send('admit', ...conflict), 'refused')
  await lostAdmission.kill()
  const competitor = site('sender', 1)
  assert.equal(await competitor.send('admit', ...await restoredRequest(site)), 'existing')
  assert.equal(await competitor.send('admit', ...conflict), 'refused')
  const secondJob = [1n,2n,20n]
  const race = await Promise.all([old,competitor].map(
    client => client.send('admit', ...secondJob)))
  assert.equal(race.filter(status => status === 'admitted').length, 1)
  assert.ok(race.every(status => ['busy','existing','admitted'].includes(status)))
  for (const client of [old,competitor]) {
    assert.equal(await client.send('admit', ...secondJob), 'existing')
  }
  await competitor.stop()
  assert.equal(await old.send('admit', 2n, 1n, 10n), 'admitted')
  assert.equal(await old.send('admit', 2n, 1n, 10n), 'existing')
  assert.throws(() => sender.exec('UPDATE jobs SET amount=42'), /immutable job/)
  assert.deepEqual(accounts(), [[1,2,120],[2,1,0]])
  assert.deepEqual(pending(), [[1,1,10],[1,2,20],[2,1,10]])
  console.log('Source debit and job admission passed three crashes and a race')
  const request = await old.send('read', 1n, 1n)
  assert.deepEqual(request, first)
  const dest = site('receiver')
  for (const point of ['during', 'before']) {
    const crash = site('receiver', 0, point)
    assert.equal(await crash.send('deliver', ...request), point)
    busy(receiver)
    assert.deepEqual(effects(), [])
    await deliver(dest, request, 'busy')
    await crash.kill()
    assert.deepEqual(effects(), [])
  }
  const silent = site('receiver', 0, 'after')
  assert.equal(await silent.send('deliver', ...request), 'after')
  assert.deepEqual(effects(), [[1, 1, 10]])
  assert.equal(pending().length, 3)
  await silent.kill()
  const receipt = await deliver(dest, request, 'replay')
  await deliver(dest, [1n, 1n, 11n], 'refused')
  await deliver(dest, [1n, 3n, 0n], 'refused')
  await deliver(dest, [3n, 1n, 10n], 'refused')
  const interrupted = site('sender', 1, 'before')
  assert.equal(await interrupted.send('ack', 1n, 1n, ...receipt), 'before')
  busy(sender)
  assert.equal(await old.send('ack', 1n, 1n, ...receipt), 'busy')
  await interrupted.kill()
  assert.equal(pending().length, 3)
  sender.exec('UPDATE sender SET generation=2')
  assert.equal(await old.send('ack', 1n, 1n, ...receipt), 'refused')
  assert.equal(await old.send('admit', ...first), 'refused')
  assert.equal(await old.send('admit', 1n, 3n, 30n), 'refused')
  await old.stop()
  const next = site('sender', 2)
  const retry = await next.send('read', 1n, 1n)
  assert.deepEqual(retry, request)
  const confirmed = await deliver(dest, retry, 'replay')
  for (const [s,i,a] of [[2n,1n,10n],[1n,2n,10n],[1n,1n,11n]]) {
    assert.equal(await next.send('ack', 1n, 1n, s, i, a), 'refused')
  }
  assert.equal(await next.send('ack', 1n, 1n, ...confirmed), 'acknowledged')
  assert.equal(await next.send('ack', 1n, 1n, ...confirmed), 'refused')
  const second = await next.send('read', 1n, 2n)
  const other = site('receiver')
  const results = await Promise.all([dest, other].map(d => d.send('deliver', ...second)))
  assert.equal(results.filter(r => r.status === 'applied').length, 1)
  assert.ok(results.every(r => ['busy','replay','applied'].includes(r.status)))
  await other.stop()
  // Sender vanishes after the remote commit and before it handles any receipt.
  await next.kill()
  assert.deepEqual(pending(), [[1, 2, 20], [2, 1, 10]])
  sender.exec('UPDATE sender SET generation=3')
  const final = site('sender', 3)
  for (const [s,i,status] of [[1n,2n,'replay'],[2n,1n,'applied']]) {
    const result = await deliver(dest, await final.send('read', s, i), status)
    assert.equal(await final.send('ack', s, i, ...result), 'acknowledged')
  }
  assert.deepEqual(pending(), [])
  assert.deepEqual(effects(), [[1,1,10], [1,2,20], [2,1,10]])
  assert.deepEqual(rows(receiver,'SELECT * FROM receipts ORDER BY stream,id'), effects())
  console.log('Two-store delivery passed five crash windows and three unique effects')
  // Complete job 4 before job 3. A missing receipt or local acknowledgement
  // must keep the cutoff behind the gap, even with later rows present.
  assert.equal(await final.send('admit', 1n, 3n, 30n), 'admitted')
  assert.equal(await final.send('admit', 1n, 4n, 40n), 'admitted')
  assert.deepEqual(accounts(), [[1,4,50],[2,1,0]])
  const fourth = await deliver(dest, await final.send('read', 1n, 4n), 'applied')
  assert.equal(await final.send('ack', 1n, 4n, ...fourth), 'acknowledged')
  const third = await deliver(dest, await final.send('read', 1n, 3n), 'applied')
  // A lost upstream admission confirmation fences downstream cleanup.
  const origin = site('producer',2)
  const empty = await origin.send('prefix',1n)
  assert.deepEqual(empty,[1n,0n])
  assert.equal(await final.send('release',1n,2n,...empty),'refused',
    'cleanup requires a committed producer checkpoint')
  const lostMark = site('producer',2,'before')
  const status = await final.send('admit',...first)
  assert.equal(await lostMark.send('settle',...first,status),'before')
  const unavailable = await origin.send('prefix',1n)
  assert.deepEqual(unavailable,[1n,-1n])
  assert.equal(await final.send('release',1n,1n,...unavailable),'refused')
  await lostMark.kill()
  assert.deepEqual(await origin.send('prefix',1n),empty)
  await reconcile(origin,final,first)
  const low = await origin.send('prefix',1n)
  assert.deepEqual(low,[1n,1n])
  await reconcile(origin,final,second)
  await reconcile(origin,final,third)
  await reconcile(origin,final,fourth)
  const upper = await origin.send('prefix',1n)
  assert.deepEqual(upper,[1n,4n])
  await origin.stop()
  assert.equal(await final.send('release',1n,2n,...low),'refused')
  assert.equal(await final.send('release',2n,1n,...upper),'refused')
  assert.equal(await final.send('release',1n,4n,...upper),'gap')
  const stale = site('sender', 2)
  assert.equal(await stale.send('release', 1n, 2n, ...upper), 'refused')
  await stale.stop()
  const forgotten = site('sender', 3, 'after')
  assert.equal(await forgotten.send('release', 1n, 2n, ...upper), 'after')
  await forgotten.kill()
  const firstCut = await final.send('cutoff', 1n)
  assert.deepEqual(firstCut, [1n, 2n])
  assert.deepEqual(rows(sender,'SELECT id FROM jobs WHERE stream=1 ORDER BY id'), [[3],[4]])
  await deliver(dest, request, 'replay')
  const pruning = site('receiver', 0, 'before')
  assert.equal(await pruning.send('collect', ...firstCut), 'before')
  await deliver(dest, request, 'busy')
  await pruning.kill()
  await deliver(dest, request, 'replay')
  assert.equal(await dest.send('collect', ...firstCut), 'retired')
  await deliver(dest, request, 'refused')
  await deliver(dest, [2n, 1n, 10n], 'replay')
  assert.deepEqual(rows(receiver, 'SELECT stream,id FROM receipts ORDER BY stream,id'),
    [[1,3],[1,4],[2,1]])
  assert.equal(await final.send('ack', 1n, 3n, ...third), 'acknowledged')
  assert.equal(await final.send('release', 1n, 4n, ...upper), 'retired')
  const cut = await final.send('cutoff', 1n)
  assert.deepEqual(cut, [1n,4n])
  assert.equal(await dest.send('collect', 1n, 5n), 'gap')
  const lost = site('receiver', 0, 'after')
  assert.equal(await lost.send('collect', ...cut), 'after')
  await lost.kill()
  assert.equal(await dest.send('collect', ...firstCut), 'obsolete')
  assert.equal(await dest.send('collect', ...cut), 'obsolete')
  const recovered = await restoredRequest(site)
  assert.deepEqual(recovered, request)
  for (const payload of [recovered,second,third,fourth]) {
    await deliver(dest, payload, 'refused')
  }
  assert.deepEqual(effects(), [[1,1,10],[1,2,20],[1,3,30],[1,4,40],[2,1,10]])
  for (const db of [sender,receiver]) {
    assert.deepEqual(rows(db,'SELECT * FROM floors ORDER BY stream'), [[1,4],[2,0]])
  }
  assert.deepEqual(rows(receiver,'SELECT * FROM receipts'), [[2,1,10]])
  console.log('Two-store cleanup passed three more crashes, a gap and four late retries')
  await final.stop()
  await dest.stop()
  assert.equal(live.size, 0)
  sender.close()
  receiver.close()

  // Cold start with only the two database files, after both sides
  // discarded the first four jobs and their receipts.
  sender = new DatabaseSync('sender.db', {timeout: 0})
  receiver = new DatabaseSync('receiver.db', {timeout: 0})
  sender.exec('UPDATE sender SET generation=4')
  const fresh = site('sender', 4)
  const rival = site('sender', 4)
  const restored = site('receiver')
  const reloadedIntent = await restoredRequest(site)
  assert.deepEqual(reloadedIntent, request)
  for (const payload of [reloadedIntent,second,third,fourth]) {
    const [s, i, a] = payload
    assert.equal(await fresh.send('admit', ...payload), 'refused',
      'collected admission must stay refused')
    assert.equal(await rival.send('admit', s, i, a+1n), 'refused')
    assert.deepEqual(await fresh.send('read', s, i), [s,i,0n])
    assert.equal(await fresh.send('ack', s, i, ...payload), 'refused')
    await deliver(restored, payload, 'refused')
  }
  // A different stream still has its acknowledged job. Its retry must
  // succeed despite zero balance and must not make that job pending.
  assert.equal(await fresh.send('admit', 2n, 1n, 10n), 'existing')
  assert.equal(await fresh.send('admit', 2n, 2n, 1n), 'refused')
  assert.equal(await rival.send('admit', 1n, 6n, 1n), 'refused')
  assert.deepEqual(pending(), [])
  assert.deepEqual(accounts(), [[1,4,50],[2,1,0]])
  assert.deepEqual(rows(sender,'SELECT * FROM jobs'), [[2,1,10,1]])

  // Both warmed senders propose a different amount under one key.
  const proposals = [[1n,5n,49n],[1n,5n,50n]]
  const verdicts = await Promise.all([fresh,rival].map(
    (child, index) => child.send('admit', ...proposals[index])))
  const won = verdicts.indexOf('admitted')
  assert.ok(won >= 0)
  assert.ok(['busy','refused'].includes(verdicts[1-won]))
  const winner = proposals[won]
  const charge = Number(winner[2])
  assert.equal(await fresh.send('admit', ...proposals[1-won]), 'refused')
  assert.equal(await rival.send('admit', ...winner), 'existing')
  assert.deepEqual(pending(), [[1,5,charge]])
  assert.deepEqual(accounts(), [[1,5,50-charge],[2,1,0]])
  const job = await fresh.send('read', 1n, 5n)
  assert.deepEqual(job, winner)
  const result = await deliver(restored, job, 'applied')
  assert.equal(await rival.send('ack', 1n, 5n, ...result), 'acknowledged')
  assert.equal(await fresh.send('admit', ...winner), 'existing')
  assert.deepEqual(pending(), [])
  await deliver(restored, job, 'replay')
  const upstream = site('producer',2)
  assert.deepEqual(await upstream.send('prefix',1n),upper)
  assert.equal(await rival.send('release',1n,5n,...upper),'refused')
  // Import the already-decided race winner before collecting its row.
  await reconcile(upstream,fresh,winner)
  const latest = await upstream.send('prefix',1n)
  assert.deepEqual(latest,[1n,5n])
  await upstream.stop()
  assert.equal(await rival.send('release',1n,5n,...latest),'retired')
  console.log('Producer checkpoints fenced cleanup through loss and restart')
  const renewed = await fresh.send('cutoff', 1n)
  assert.deepEqual(renewed, [1n,5n])
  assert.equal(await restored.send('collect', ...renewed), 'retired')
  for (const proposal of proposals) {
    assert.equal(await fresh.send('admit', ...proposal), 'refused')
    await deliver(restored, proposal, 'refused')
  }
  assert.deepEqual(accounts(), [[1,5,50-charge],[2,1,0]])
  assert.deepEqual(effects(), [[1,1,10],[1,2,20],[1,3,30],[1,4,40],
    [1,5,charge],[2,1,10]])
  assert.deepEqual(rows(sender,'SELECT * FROM jobs'), [[2,1,10,1]])
  assert.deepEqual(rows(receiver,'SELECT * FROM receipts'), [[2,1,10]])
  for (const db of [sender,receiver]) {
    assert.deepEqual(rows(db,'SELECT * FROM floors ORDER BY stream'), [[1,5],[2,0]])
    assert.deepEqual(rows(db,'PRAGMA integrity_check'), [['ok']])
  }
  console.log('Cold restart refused collected keys and charged one conflict winner')
  await Promise.all([fresh.stop(),rival.stop(),restored.stop()])
} finally {
  await Promise.allSettled([...live].map(site => site.kill()))
  if (sender.isOpen) sender.close()
  if (receiver.isOpen) receiver.close()
}
