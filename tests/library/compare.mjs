// Read only the Go oracle's answers. No reference algorithms live here.
import { strict as assert } from 'node:assert'
import { createInterface } from 'node:readline'
import { pathToFileURL } from 'node:url'

import { verifyCoverage } from './catalog.mjs'

const calls = new Set()
const api = await import(pathToFileURL(process.argv[2]))
const callbacks = process.argv[4] ? await import(pathToFileURL(process.argv[4])) : {}
const hex = process.argv[5] ? await import(pathToFileURL(process.argv[5])) : null
let inputs = 0
const input = createInterface({ input: process.stdin, crlfDelay: Infinity })
const decode = (value, isInput = false) => {
    if (typeof value === 'number') {
        assert(Number.isSafeInteger(value))
        return BigInt(value)
    }
    if (value && typeof value === 'object' && 'callback' in value) {
        assert(Object.hasOwn(callbacks, value.callback))
        assert.equal(typeof callbacks[value.callback], 'function')
        return callbacks[value.callback]
    }
    if (value && typeof value === 'object' && 'call' in value) {
        assert(Object.hasOwn(api, value.call), value.call)
        assert.equal(typeof api[value.call], 'function', value.call)
        return api[value.call](...value.args.map(x => decode(x, isInput)))
    }
    if (value && typeof value === 'object' && 'bytes' in value) {
        assert.match(value.bytes, /^(?:[0-9a-f]{2})*$/)
        const bytes = Uint8Array.from(Buffer.from(value.bytes, 'hex'))
        if (hex && isInput) {
            const binary = hex.unhex(Uint8Array.from(Buffer.from(value.bytes, 'ascii')))
            assert.deepEqual(binary, bytes)
            inputs++
            return binary
        }
        return bytes
    }
    if (value && typeof value === 'object' && 'intVector' in value)
        return Object.freeze(value.intVector.map(BigInt))
    if (value && typeof value === 'object' && 'integer' in value)
        return BigInt(value.integer)
    return value
}
let count = 0
for await (const line of input) {
    const [name, expected, ...raw] = JSON.parse(line)
    assert.equal(typeof api[name], 'function', name)
    assert.deepEqual(api[name](...raw.map(x => decode(x, true))), decode(expected), line)
    calls.add(name)
    count++
}
if (hex) {
    assert(inputs > 0, 'no binary inputs passed through Wavelet')
    console.log(inputs, 'binary inputs decoded by Wavelet')
}
verifyCoverage(process.argv[3], calls)
assert(count > 0, 'empty Go corpus')
console.log(process.argv[3], count, 'Go comparisons passed')
