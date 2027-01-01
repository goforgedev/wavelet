// New workers see only their local journal. The caller that supplied
// the reservation token never retries after the initial submission.
import assert from 'node:assert/strict'
import {DatabaseSync} from 'node:sqlite'
import {live, site} from './workers.mjs'

const db = new DatabaseSync('producer.db', {timeout: 0})
const bank = new DatabaseSync('sender.db', {timeout: 0})
function rows(conn, sql) {
  const q = conn.prepare(sql)
  q.setReturnArrays(true)
  return q.all()
}
const cursors = () => rows(db, 'SELECT prefix FROM sent ORDER BY stream').flat()
const balances = () => rows(bank,
  'SELECT head,balance FROM accounts ORDER BY stream')
const pending = () => rows(bank,
  'SELECT stream,id,amount FROM jobs ORDER BY stream,id')
const producer = (g=1,p='-') => site('producer',g,p)
const sender = (p='-') => site('sender',1,p)
const scan = p => p.send('scan')
const save = (p, job, response) => p.send('settle', ...job, response)
const admit = (agent, job) => agent.send('admit', ...job)
const none = [0n,0n,0n]

// The supervisor needs a work budget and generation only. All ordering,
// payload, retry and checkpoint decisions are made by the Wavelet modules.
async function restart(g, budget) {
  const p = producer(g)
  const agent = sender()
  const outcomes = []
  try {
    for (let i=0; i<budget; i++) {
      const job = await scan(p)
      if (job[0] <= 0n) break
      if (job[1] <= 0n || job[2] <= 0n) continue
      const status = await admit(agent,job)
      outcomes.push([job[0],status,await save(p,job,status)])
    }
    return outcomes
  } finally {
    await Promise.all([p.stop(),agent.stop()])
  }
}

try {
  db.exec(`
    CREATE TABLE epoch(generation INTEGER NOT NULL) STRICT;
    INSERT INTO epoch VALUES(1);
    CREATE TABLE streams(stream INTEGER PRIMARY KEY, head INTEGER NOT NULL) STRICT;
    INSERT INTO streams VALUES (1,0),(2,0),(3,0);
    CREATE TABLE requests(token INTEGER PRIMARY KEY, stream INTEGER NOT NULL,
      amount INTEGER NOT NULL, id INTEGER NOT NULL, UNIQUE(stream,id)) STRICT;
    CREATE TABLE sent(stream INTEGER PRIMARY KEY REFERENCES streams(stream),
      prefix INTEGER NOT NULL CHECK(prefix>=0)) STRICT;
    INSERT INTO sent VALUES(1,0),(2,0),(3,0);
    CREATE TABLE rotation(last INTEGER NOT NULL) STRICT;
    INSERT INTO rotation VALUES(0);`)
  bank.exec(`
    CREATE TABLE floors(stream INTEGER PRIMARY KEY, base INTEGER NOT NULL) STRICT;
    INSERT INTO floors VALUES (1,0),(2,0),(3,0);
    CREATE TABLE sender(generation INTEGER NOT NULL) STRICT;
    INSERT INTO sender VALUES(1);
    CREATE TABLE accounts(stream INTEGER PRIMARY KEY, head INTEGER NOT NULL,
      balance INTEGER NOT NULL CHECK(balance>=0)) STRICT;
    INSERT INTO accounts VALUES(1,0,0),(2,0,50),(3,0,100);
    CREATE TABLE jobs(stream INTEGER,id INTEGER,amount INTEGER NOT NULL,
      done INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(stream,id)) STRICT;`)

  const first = producer()
  assert.deepEqual(await scan(first), none)
  for (const [token,s,n,i] of [[1n,1n,5n,1n], [2n,2n,15n,1n],
      [3n,2n,10n,2n], [4n,3n,35n,1n]]) {
    assert.equal(await first.send('reserve', token,s,n), i)
  }
  await first.kill()
  const old = producer()
  const submit = sender()
  const blocked = await scan(old)
  assert.deepEqual(blocked, [1n,1n,5n])
  const denied = await admit(submit,blocked)
  assert.equal(denied, 'refused')
  assert.equal(await save(old,blocked,denied), 0n)
  // A lost offer consumes a turn, never the underlying reservation.
  const lost = producer(1,'after')
  assert.equal(await scan(lost), 'after')
  await lost.kill()
  const three = await scan(old)
  assert.deepEqual(three, [3n,1n,35n])
  const silent = sender('after')
  assert.equal(await admit(silent,three), 'after')
  await silent.kill()
  assert.deepEqual(cursors(), [0,0,0])
  assert.deepEqual(pending(), [[3,1,35]])
  assert.deepEqual(await scan(old), blocked)
  const two = await scan(old)
  assert.deepEqual(two,[2n,1n,15n])
  const committed = await admit(submit,two)
  assert.equal(committed,'admitted')
  for (const bad of [[2n,1n,16n],[2n,2n,10n],[4n,1n,35n]]) {
    assert.equal(await save(old,bad,committed),0n)
  }
  for (const bad of ['busy','refused','unknown']) {
    assert.equal(await save(old,two,bad),0n)
  }
  const before = producer(1,'before')
  assert.equal(await save(before,two,committed),'before')
  assert.deepEqual(await scan(old),[-1n,0n,0n])
  assert.equal(await save(old,two,committed),-1n)
  await before.kill()
  assert.deepEqual(cursors(),[0,0,0])
  db.exec('UPDATE epoch SET generation=2')
  assert.equal(await save(old,two,committed),0n)
  assert.deepEqual(await scan(old),[-2n,0n,0n])
  await old.stop()
  const next = producer(2)
  const rival = producer(2)
  const replay = await scan(next)
  assert.deepEqual(replay,three)
  const response = await admit(submit,replay)
  assert.equal(response,'existing')
  const after = producer(2,'after')
  assert.equal(await save(after,replay,response),'after')
  await after.kill()
  assert.deepEqual(cursors(), [0,0,1])
  assert.equal(await save(next,replay,response),0n)
  assert.deepEqual(await scan(next),blocked)
  const retry = await scan(next)
  assert.deepEqual(retry,two)
  const existing = await admit(submit,retry)
  assert.equal(existing,'existing')
  const race = await Promise.all([next,rival].map(p=>save(p,retry,existing)))
  assert.equal(race.filter(id=>id===1n).length,1)
  assert.ok(race.every(id=>[-1n,0n,1n].includes(id)))
  assert.deepEqual(await scan(next),blocked)
  const following = await scan(next)
  assert.deepEqual(following,[2n,2n,10n])
  assert.equal(await save(next,following,await admit(submit,following)),2n)
  assert.deepEqual(cursors(),[0,2,1])
  bank.exec('UPDATE accounts SET balance=5 WHERE stream=1')
  const last = await scan(next)
  assert.deepEqual(last,blocked)
  assert.equal(await save(next,last,await admit(submit,last)),1n)
  assert.deepEqual(await scan(next),none)
  assert.deepEqual(cursors(),[1,2,1])
  assert.deepEqual(balances(),[[1,0],[2,25],[1,65]])
  assert.deepEqual(pending(),[[1,1,5],[2,1,15],[2,2,10],[3,1,35]])
  assert.deepEqual(rows(db,'SELECT count(*) FROM requests'),[[4]])
  await Promise.all([next.stop(),rival.stop(),submit.stop()])
  const fresh = producer(2)
  assert.deepEqual(await scan(fresh),none)
  await fresh.stop()
  const more = producer(2)
  assert.equal(await more.send('reserve',5n,1n,8n),2n)
  assert.equal(await more.send('reserve',6n,2n,5n),3n)
  assert.equal(await more.send('reserve',7n,2n,4n),4n)
  await more.kill()
  assert.deepEqual(await restart(2,4), [
    [2n,'admitted',3n], [1n,'refused',0n],
    [2n,'admitted',4n], [1n,'refused',0n]
  ])
  assert.deepEqual(cursors(),[1,4,1])
  bank.exec('UPDATE accounts SET balance=8 WHERE stream=1')
  assert.deepEqual(await restart(2,2),[[1n,'admitted',2n]])
  assert.deepEqual(await restart(2,2),[])
  assert.deepEqual(balances(),[[2,0],[4,16],[1,65]])
  assert.deepEqual(cursors(),[2,4,1])
  assert.equal(pending().length,7)
  console.log('Producer scan passed crash recovery, fair rotation and refusal')
} finally {
  await Promise.allSettled([...live].map(p=>p.kill()))
  db.close()
  bank.close()
}
