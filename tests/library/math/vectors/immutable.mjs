import assert from 'node:assert/strict'
import {pathToFileURL} from 'node:url'

const {joined, single, nested} = await import(pathToFileURL(process.argv[2]))
assert.equal(nested(),true)
const a = single(20n), b = single(22n)
const pair = joined(a,b)
assert.deepEqual(joined(pair,pair),[20n,22n,20n,22n])
assert.deepEqual(joined(pair,[]), pair)
assert.deepEqual(joined([],pair), pair)
for (const x of [a,b,pair,joined([],[])]) {
    assert(Object.isFrozen(x))
    assert.throws(() => { x[0] = 7n }, TypeError)
}
assert.deepEqual(a,[20n])
assert.deepEqual(b,[22n])
assert.deepEqual(pair,[20n,22n])
const many = Object.freeze(Array.from({length:131072},(_,i)=>BigInt(i)))
const twice = joined(many,many)
assert.equal(twice.length,262144)
assert.equal(twice[131071],131071n)
assert.equal(twice[131072],0n)
assert.equal(twice.at(-1),131071n)
assert(Object.isFrozen(twice))
