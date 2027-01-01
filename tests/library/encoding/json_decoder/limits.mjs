import assert from 'node:assert/strict'
import {pathToFileURL} from 'node:url'

const decoder = await import(pathToFileURL(process.argv[2]))
const limit = 1048576n
const source = new Uint8Array(Number(limit)+5).fill(49)
source[1] = 32
source[2] = 34
source[source.length-4] = 34
source[source.length-3] = 123
source[source.length-2] = 125
const first = decoder.readValue(source,0n,limit)
assert.equal(decoder.state(first),1n)
assert.equal(decoder.beginning(first),1n)
assert.equal(decoder.position(first),limit+1n)
assert.deepEqual(decoder.raw(first),source.slice(2,-3))
const second = decoder.readValue(source,decoder.position(first),2n)
assert.equal(decoder.state(second),1n)
assert.deepEqual(decoder.raw(second),Uint8Array.of(123,125))
for (const [data,start,maximum] of [
    [source,0n,limit-1n],[source,-1n,limit],[source,limit+4n,limit],
    [new Uint8Array(Number(limit)+3).fill(49),0n,limit]
]) {
    const failed = decoder.readValue(data,start,maximum)
    assert.equal(decoder.state(failed),-1n)
    assert.equal(decoder.position(failed),start)
    assert.equal(decoder.raw(failed).length,0)
}
console.log('JSON raw value, offset and one MiB budget boundaries passed')
