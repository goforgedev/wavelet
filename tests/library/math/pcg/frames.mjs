import assert from 'node:assert/strict'
import {readFile,writeFile} from 'node:fs/promises'
import {pathToFileURL} from 'node:url'

const root = pathToFileURL(process.argv[2]+'/')
const {openWorkerPool} = await import(new URL('workers.mjs',root))
const source = Uint8Array.from(await readFile(new URL('frames',root)))
assert.equal(source.length,16*20)
const frame = i=>source.slice(20*i,20*i+20)
const order = [10,1,12,8,4,11,7,2,14,0,9,3,5,13,6,15]
const q = await openWorkerPool(new URL('resume/task-entry.mjs',root),{capacity:3,limit:16})
try {
    const replies = await Promise.all(order.map(i=>q.submit(frame(i))))
    const sorted = Array(16)
    order.forEach((i,pos)=>{
        assert(replies[pos] instanceof Uint8Array)
        assert.equal(replies[pos].length,84)
        sorted[i]=replies[pos]
    })
    await writeFile(new URL('replies',root),Buffer.concat(sorted))
    for (const bad of [frame(0).slice(1),new Uint8Array(20),source]) {
        assert.deepEqual(await q.submit(bad),new Uint8Array())
    }
    const resumed = await q.submit(sorted[0].slice(64))
    if (process.argv[3] === '--reversed-words') assert.notDeepEqual(resumed,sorted[1])
    else assert.deepEqual(resumed,sorted[1])
    assert.deepEqual(await q.submit(frame(15)),sorted[15])
    assert.deepEqual(q.snapshot(),{held:0,waiting:0,stopped:false})
} finally {
    await q.close()
}
