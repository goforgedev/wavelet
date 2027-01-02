// Replay all input budgets against the actual emitted web module. The
// observer exports its private table in a second copy. No compiled
// function body is changed. Proxies retain arities for partial calls.
import assert from 'node:assert/strict'
import {readFileSync, writeFileSync} from 'node:fs'
import {pathToFileURL} from 'node:url'

const file = process.argv[2]
const original = await import(pathToFileURL(file))
const source = readFileSync(file, 'utf8')
writeFileSync(file + '.trace.mjs', source + '\nexport {M}\n')
const {M, run} = await import(pathToFileURL(file + '.trace.mjs'))
const pool = key => M['ResourcePool.' + key]

function around(name, action) {
    assert.equal(typeof M[name], 'function')
    M[name] = new Proxy(M[name], {
        apply(target, self, args) {
            return action(() => Reflect.apply(target, self, args), ...args)
        }
    })
}

let state, left, owner, held, seen, handed = 0, returned = 0

function expect(mode, next) {
    assert.equal(state, mode, 'queue transition')
    state = next
}

function take(actual) {
    assert.equal(actual, owner, 'current owner')
    assert.equal(seen.has(actual), false, 'owner consumed twice')
    seen.add(actual)
    owner = null
}

around('ResourcePool.openQueue', (call, _id, slots, limit) => {
    expect('initial', 'submit')
    assert.equal(slots, 1n)
    assert.equal(limit, 1n)
    owner = call()
    return owner
})
around('ResourcePool.submit', (call, current, id) => {
    take(current)
    if (held === null) {
        expect('submit', 'claim')
        assert.equal(id, 1n)
    } else {
        expect('busy', 'release')
        assert.equal(id, 258n - left)
        assert(left > 0n)
    }
    owner = call()
    return owner
})
around('ResourcePool.claimTask', (call, current) => {
    take(current)
    expect('claim', 'worker')
    return call()
})
around('Drain.worker', (call, debt, current, task) => {
    expect('worker', left === 0n ? 'release' : 'busy')
    assert.equal(debt, left, 'wrong recursive rank')
    assert.equal(held, null, 'task already held')
    assert.equal(seen.has(task), false, 'task reused')
    held = task
    owner = current
    return call()
})
around('ResourcePool.complete', (call, current, task, clean) => {
    take(current)
    expect('release', left === 0n ? 'stop' : 'inspect')
    assert(held && held === task && clean === true, 'task mismatch')
    seen.add(task)
    held = null
    ++returned
    owner = call()
    return owner
})
around('ResourcePool.inspectQueue', (call, current) => {
    take(current)
    expect('inspect', 'advance')
    return call()
})
around('Drain.advance', (call, debt, current, event) => {
    expect('advance', 'claim')
    assert.equal(debt, left)
    assert(left >= 1n)
    assert.equal(pool('Dispatch_id')(event), 258n - left)
    assert.equal(pool('Dispatch_held')(event), 1n)
    assert.equal(pool('Dispatch_waiting')(event), 0n)
    assert.equal(pool('Dispatch_status')(event), 'granted')
    --left
    ++handed
    owner = current
    return call()
})
around('ResourcePool.stopQueue', (call, current) => {
    take(current)
    expect('stop', 'finish')
    owner = call()
    return owner
})
around('ResourcePool.finishQueue', (call, current) => {
    take(current)
    expect('finish', 'done')
    const event = call()
    assert.equal(pool('Dispatch_held')(event), 0n)
    assert.equal(pool('Dispatch_waiting')(event), 0n)
    assert.equal(pool('Dispatch_stopped')(event), true)
    return event
})

for (const bad of [-1n, 257n, -(1n << 63n), (1n << 63n) - 1n]) {
    assert.throws(() => original.run(bad), /requires failed/)
}
for (let budget = 0n; budget <= 256n; ++budget) {
    left = budget
    state = 'initial'
    seen = new Set()
    held = null
    owner = null
    if (!process.argv.includes('--observe-only')) {
        assert.equal(original.run(budget), 42n)
    }
    assert.equal(run(budget), 42n)
    assert.equal(state, 'done')
    assert.equal(owner, null)
    assert.equal(held, null)
    assert.equal(left, 0n)
}
assert.equal(handed, 32896)
assert.equal(returned, 33153)
console.log('257 budgets,', handed, 'handoffs and', returned, 'returns')
