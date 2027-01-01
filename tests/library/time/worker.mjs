import assert from 'node:assert/strict'
import {pathToFileURL} from 'node:url'
const dir = pathToFileURL(process.argv[2]+'/')
const d = await import(new URL('duration.mjs',dir))
const t = await import(new URL('text.mjs',dir))
const p = await import(new URL('pool.mjs',dir))
const {runWorker} = await import(new URL('workers.mjs',dir))

const high = (1n<<63n)-1n
const queue = () => p.submit(p.openQueue(42n, 1n, 1n), 1n)
for (const [now, span] of [[high,1n],[0n,0n],[1n,-1n],[-1n,1n]]) {
    const end = d.deadline(now,span)
    assert.equal(end,-1n)
    assert.throws(() => p.claimUntil(queue(),end,() => 0n), /requires failed/)
}

// Verify the exact boundary with a controlled monotonic sample, independent
// of the wall clock and the scheduling of the real worker below.
for (const at of [high-1n, high]) {
    const end = d.deadline(high-2000000n,t.parseExact('.002s',-1n))
    assert.equal(end, high)
    let finished
    p.claimUntil(queue(),end,(owner,task) => {
        finished = p.finishQueue(p.completeAt(owner,task,true,at))
        return 0n
    })
    assert.equal(p.Dispatch_held(finished),0n)
    assert.equal(p.Dispatch_stopped(finished),at === end)
    assert.equal(p.Dispatch_status(finished),at === end ? 'retired' : 'returned')
}

const entry = new URL('../../resources/workers/worker.mjs',import.meta.url)
const run = (text,payload) => runWorker(entry,payload,{
    timeoutMs: Number(t.timeoutMs(text))
})
for (const text of ['0','-1ns','999999ns','1ms1ns','2147483648ms','1.9ns','foo'])
    await assert.rejects(run(text,{value:0}), /invalid worker timeout/)
assert.equal((await run('10s',{value:42})).value,42)
const signal = new Int32Array(new SharedArrayBuffer(8))
await assert.rejects(run('0.2s',{mode:'stall',signal}), {name:'TimeoutError'})
console.log('Signed cutoff, timer refusal, live worker completion and expiry passed')
