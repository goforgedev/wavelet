import assert from 'node:assert/strict'
import { once } from 'node:events'
import { Worker, MessageChannel } from 'node:worker_threads'
import { schedules, predict, observe } from './oracle.mjs'

const workers = new Set()
const timeout = setTimeout(() => { throw Error('pi trace blocked') }, 45000)
function spawn(workerData = {}) {
  const worker = new Worker(new URL('./process.mjs', import.meta.url), {
    workerData, transferList: Object.values(workerData)
  })
  workers.add(worker)
  const receipts = new Map()
  const receipt = id => {
    if (!receipts.has(id)) receipts.set(id, Promise.withResolvers())
    return receipts.get(id)
  }
  let pending
  worker.on('message', ({ arrived, results }) => {
    if (arrived !== undefined) {
      const r = receipt(arrived)
      assert.ok(!r.seen)
      r.seen = true
      r.resolve()
    } else {
      assert.ok(pending)
      const waiter = pending
      pending = undefined
      waiter.resolve(results)
    }
  })
  async function arrived(id) {
    await receipt(id).promise
    receipts.delete(id)
  }
  function issue({ grant }) {
    worker.postMessage({ grant }, [grant.address])
    assert.throws(() => worker.postMessage({}, [grant.address]),
      { name: 'DataCloneError' })
    return arrived(grant.id)
  }
  async function burst(items) {
    assert.ok(!pending)
    pending = Promise.withResolvers()
    worker.postMessage({ items })
    const results = await pending.promise
    assert.equal(results.length, items?.length ?? 2)
    return results
  }
  const act = async (id, op) => (await burst([{ id, op }]))[0]
  async function stop() {
    assert.equal(receipts.size, 0)
    assert.equal(pending, undefined)
    await worker.terminate()
    workers.delete(worker)
  }
  return { issue, arrived, burst, act, stop }
}

let serial = 0
function restrict(onMessage = () => {}) {
  const { port1, port2 } = new MessageChannel()
  const state = new Int32Array(new SharedArrayBuffer(4))
  const id = ++serial
  const value = 101n * BigInt(id)
  const received = []
  port1.on('message', x => { received.push(x); onMessage() })
  const closed = once(port1, 'close').then(() => received)
  const cancel = () => Atomics.compareExchange(state, 0, 0, 2) === 0
  return { id, value, grant: { address: port2, id, value, state },
    closed, cancel, state: () => Atomics.load(state, 0) }
}

function actors() {
  const { port1, port2 } = new MessageChannel()
  return { relay: spawn({ next: port1 }), terminal: spawn({ previous: port2 }) }
}

async function run(routes, via, schedule) {
  const jobs = { a: restrict(), b: restrict() }
  const values = { a: jobs.a.value, b: jobs.b.value }
  await Promise.all(['a', 'b'].map(async lane => {
    const { relay, terminal } = routes[lane]
    const job = jobs[lane]
    await (via ? relay : terminal).issue(job)
    // Knowing a public correlation label does not grant the endpoint.
    assert.equal(await (via ? terminal : relay).act(job.id, 2n), false)
  }))
  const trace = []
  for (const event of schedule.order) {
    const [op, lane] = event
    const { relay, terminal } = routes[lane]
    const { id, cancel, closed } = jobs[lane]
    let won, outputs = []
    if (op === 'M') {
      won = await relay.act(id, 1n)
      if (won) await terminal.arrived(id)
      assert.equal(await relay.act(id, 2n), false)
    } else if (op === 'C') {
      won = cancel()
      assert.equal(cancel(), false)
    } else {
      won = await terminal.act(id, schedule.answer[lane] ? 2n : 3n)
      outputs = await closed
      assert.equal(await terminal.act(id, 2n), false)
    }
    trace.push({ event, won, outputs })
  }
  assert.deepEqual(trace, predict(schedule, values),
    'oracle mismatch ' + JSON.stringify(schedule))
  return { trace, values }
}

async function compare(routes, via) {
  const language = new Set()
  let count = 0
  for (const plan of schedules(via)) {
    const { trace, values } = await run(routes, via, plan)
    observe(language, trace, values, plan.answer)
    count++
  }
  assert.equal(count, via ? 720 : 96)
  assert.equal(language.size, 201)
  console.log(via ? 'relay' : 'direct', count, 'schedules,', language.size, 'prefixes')
  return language
}

// Exercise a single recursive Wavelet activation over a real multi-message
// inbox. Abandon succeeds without output. Prior cancellation cannot advance
// the count, so the next payload witnesses the actual recursion branch.
async function recursive(actor) {
  const jobs = Array.from({length: 12}, restrict)
  await Promise.all(jobs.map(actor.issue))
  const commands = jobs.map(({ id, cancel }, i) => {
    if (i % 3 === 1) assert.equal(cancel(), true)
    return { id, op: i % 3 === 2 ? 3n : 2n }
  })
  const flags = await actor.burst(commands)
  assert.deepEqual(flags, Array(4).fill([true, false, true]).flat())
  for (const [i, job] of jobs.entries()) {
    const expected = i % 3 ? [] : [job.value + BigInt(2 * i / 3)]
    assert.deepEqual(await job.closed, expected, 'recursive count mismatch')
  }
  assert.deepEqual(await actor.burst([]), [])
}

// Race in independent isolates. Compare the public events with both
// admissible orders, without assuming a relative thread speed.
async function parallel(routes) {
  const left = routes.a.terminal, right = routes.b.terminal
  const order = []
  const a = restrict(() => order.push('a')), b = restrict(() => order.push('b'))
  await Promise.all([left.issue(a), right.issue(b)])
  assert.deepEqual(await Promise.all([left.act(b.id, 2n), right.act(a.id, 2n)]),
    [false, false])
  assert.deepEqual(await Promise.all([left.act(a.id, 2n), right.act(b.id, 2n)]),
    [true, true])
  assert.deepEqual(await Promise.all([a.closed, b.closed]), [[a.value], [b.value]])
  assert.ok(['ab', 'ba'].includes(order.join('')))

}

// Direct and relayed offers arrive on different input ports. The chooser
// receives no route hint from the test. Exercise both orders, both failures,
// cancellation of either input, then unsequenced races on the same topology.
async function choice({ relay, terminal }) {
  for (const first of [0, 1, null]) {
    for (let cancelled = 0; cancelled < 4; cancelled++) {
      const jobs = [restrict(), restrict()]
      const [a, b] = jobs
      await relay.issue(b)
      const send = [
        () => terminal.issue(a),
        async () => {
          assert.equal(await relay.act(b.id, 1n), true)
          await terminal.arrived(b.id)
        }
      ]
      if (first === null) await Promise.all(send.map(f => f()))
      else { await send[first](); await send[1 - first]() }
      for (const i of [0, 1]) {
        if (cancelled & (1 << i)) assert.equal(jobs[i].cancel(), true)
      }
      await terminal.burst(null)
      const replies = await Promise.all(jobs.map(job => job.closed))
      const winner = replies.findIndex(messages => messages.length > 0)
      const candidates = (first === 1 ? [1, 0] : [0, 1])
        .filter(i => !(cancelled & (1 << i)))
      if (!candidates.length) assert.equal(winner, -1)
      else if (first === null) assert.ok(candidates.includes(winner))
      else assert.equal(winner, candidates[0], 'wrong guarded choice')
      for (const i of [0, 1]) {
        assert.deepEqual(replies[i], i === winner ? [jobs[i].value] : [],
          'guarded choice delivered twice')
        assert.equal(jobs[i].state(), cancelled & (1 << i) ? 2 : i === winner ? 1 : 3)
      }
    }
  }
}

// The caller competes directly with the worker's atomic reservation. The
// only admissible outcomes are the two replayed serializations on this name.
async function contest(actor) {
  for (let i = 0; i < 32; i++) {
    const job = restrict()
    await actor.issue(job)
    const sending = actor.act(job.id, 2n)
    if (i % 2) await new Promise(resolve => setImmediate(resolve))
    const cancelled = job.cancel()
    assert.equal(await sending, !cancelled)
    assert.deepEqual(await job.closed, cancelled ? [] : [job.value])
  }
}

// Kill a real process after one of two transferred names has delivered.
// Joining the owner cannot synthesize an answer on the untouched port.
async function partial() {
  const { relay, terminal } = actors()
  const a = restrict(), b = restrict()
  for (const job of [a, b]) {
    await relay.issue(job)
    assert.equal(await relay.act(job.id, 1n), true)
    await terminal.arrived(job.id)
  }
  assert.equal(await terminal.act(a.id, 2n), true)
  assert.deepEqual(await a.closed, [a.value])
  assert.equal(b.state(), 0)
  await terminal.stop()
  assert.deepEqual(await b.closed, [])
  assert.equal(b.cancel(), true)
  assert.equal(a.cancel(), false)
  assert.equal(await relay.act(b.id, 2n), false)
  const replacement = spawn()
  assert.equal(await replacement.act(b.id, 2n), false)
  const fresh = restrict()
  await replacement.issue(fresh)
  assert.equal(await replacement.act(fresh.id, 2n), true)
  assert.deepEqual(await fresh.closed, [fresh.value])
  assert.equal(b.state(), 2)
  await Promise.all([relay.stop(), replacement.stop()])
}

try {
  const routes = { a: actors(), b: actors() }
  const direct = await compare(routes, false)
  const relay = await compare(routes, true)
  assert.deepEqual(relay, direct)
  await recursive(routes.a.terminal)
  await parallel(routes)
  await choice(routes.a)
  await contest(routes.b.terminal)
  await partial()
  for (const {relay, terminal} of Object.values(routes)) {
    await Promise.all([relay.stop(), terminal.stop()])
  }
  console.log('Bounded trace equivalence, recursive inbox, parallel and partial delivery passed')
} finally {
  clearTimeout(timeout)
  await Promise.all([...workers].map(w => w.terminate()))
}
