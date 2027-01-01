import assert from 'node:assert/strict'
import {createInterface} from 'node:readline'
import {pathToFileURL} from 'node:url'

const api = await import(pathToFileURL(process.argv[2]))
assert.deepEqual(api.collect(0n, () => assert.fail('called on empty input')), [])
const seen = []
for await (const line of createInterface({input:process.stdin})) {
    const [kind, raw, ordered, answer, tests] = JSON.parse(line)
    const values = raw.map(BigInt)
    const n = BigInt(values.length)
    let calls = 0n
    const input = api.collect(n, i => {
        assert.equal(i, calls++)
        return values[Number(i)]
    })
    assert(Object.isFrozen(input))
    assert.equal(calls, n)
    assert.deepEqual(input, values)
    assert.equal(api.isSorted(input), ordered)
    const start = performance.now()
    const out = api.sorted(input)
    const elapsed = (performance.now()-start).toFixed(1)
    assert.deepEqual(input, values)
    assert(Object.isFrozen(out))
    assert.deepEqual(out, answer.map(BigInt))
    assert(api.isSorted(out))
    const ix = api.index(out)
    for(const {Target, First, After, Found} of tests) {
        const x = BigInt(Target)
        const result = api.binarySearch(ix,x)
        assert.equal(api.Search_position(result), BigInt(First))
        assert.equal(api.Search_found(result), Found)
        assert.equal(api.lowerBound(ix,x), BigInt(First))
        assert.equal(api.upperBound(ix,x), BigInt(After))
        assert.equal(api.member(ix,x),Found)
    }
    seen.push(kind)
    console.log(kind, values.length, 'Int sort matched Go in',elapsed,'ms with',tests.length,'searches')
}
assert.deepEqual(seen,['sorted','reverse','equal','duplicates','mixed'])
