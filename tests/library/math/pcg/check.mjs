import assert from 'node:assert/strict'
import {readFile} from 'node:fs/promises'
import {pathToFileURL} from 'node:url'

const root = pathToFileURL(process.argv[2]+'/')
const {openWorkerPool} = await import(new URL('workers.mjs',root))
const entry = new URL('task-entry.mjs',root)
const expected = (await readFile(new URL('expected',root),'utf8')).trimEnd().split('\n')
assert.equal(expected.length,16)
assert.match(expected[0],/^3197655477946921881\/2,/)
const order = [15,0,4,11,3,5,8,7,9,1,10,2,12,13,14,6]
const q = await openWorkerPool(entry,{capacity:3,limit:16})
try {
    const actual = await Promise.all(order.map(i=>q.submit(BigInt(i))))
    const sorted = Array(16)
    order.forEach((i,pos)=>{sorted[i]=actual[pos]})
    assert.deepEqual(sorted,expected,'worker partition mismatch')
    assert.equal(await q.submit(0n),expected[0])
    assert.equal(await q.submit(15n),expected[15])
    assert.deepEqual(q.snapshot(),{held:0,waiting:0,stopped:false})
} finally {
    await q.close()
}
console.log('16 out-of-order PCG partitions, 128 raw positions, bounded draws and replay matched Go')
