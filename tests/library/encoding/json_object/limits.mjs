import assert from 'node:assert/strict'
import {pathToFileURL} from 'node:url'

const api = await import(pathToFileURL(process.argv[2]))
const limit = 1048576
const wire = new Uint8Array(limit+3).fill(32)
wire.set(new TextEncoder().encode('{"x":7}'), 1)
const atLimit = api.readObject(wire.subarray(0,-1), 1n, true)
assert(api.accepted(atLimit))
assert.deepEqual(api.raw(atLimit,'x'), Uint8Array.of(55))
const over = api.readObject(wire, 1n, false)
assert(!api.accepted(over))
assert.equal(api.members(over), 0n)
assert.equal(api.state(over,'x'), 0n)
console.log('JsonObject full view budget includes trailing whitespace')
