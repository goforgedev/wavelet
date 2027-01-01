import assert from 'node:assert/strict'
import {createInterface} from 'node:readline'
import {pathToFileURL} from 'node:url'

const api = await import(pathToFileURL(process.argv[2]))
const {width,same} = await import(pathToFileURL(process.argv[3]))
const seen = []
for await (const line of createInterface({input:process.stdin})) {
    const [kind, xs, sorted, stable, unique, groups, probes] = JSON.parse(line)
    Object.freeze(xs)
    const lexical = api.sorted(xs)
    const byWidth = api.sortedStableFunc(xs,width)
    assert.deepEqual(lexical,sorted)
    assert.deepEqual(byWidth,stable)
    assert.deepEqual(api.compact(xs),unique)
    assert.deepEqual(api.compactFunc(xs,same),groups)
    const ix = api.index(lexical)
    const iy = api.indexFunc(byWidth,width)
    for (const [word,a,b,c,d] of probes) {
        assert.equal(api.lowerBound(ix,word),BigInt(a))
        assert.equal(api.member(ix,word),b)
        assert.equal(api.lowerBound(iy,word),BigInt(c))
        assert.equal(api.member(iy,word),d)
    }
    seen.push(kind)
    console.log(kind,xs.length,'text values matched Go order, stability, compaction and both searches')
}
assert.deepEqual(seen,['reverse','runs','ties'])
