// Run a Wavelet section reader against two real compiler products.
// The native WebAssembly engine separately checks instruction validity.
import { strict as assert } from 'node:assert'
import { readFileSync } from 'node:fs'
import { pathToFileURL } from 'node:url'

const { functionCount, functionCountHex, asHex } = await import(pathToFileURL(process.argv[2]))

function fixture(file, name) {
    const raw = Uint8Array.from(readFileSync(file))
    const engine = new WebAssembly.Instance(new WebAssembly.Module(raw))
    assert.equal(engine.exports[name](), 42n)
    const count = functionCount(raw)
    assert(count > 0n)
    const hex = Buffer.from(raw).toString('hex')
    const bytes = s => Uint8Array.from(Buffer.from(s, 'ascii'))
    assert.deepEqual(asHex(raw), bytes(hex))
    assert.equal(functionCountHex(bytes(hex)), count)
    assert.equal(functionCountHex(bytes(hex.toUpperCase())), count)
    // An intact module followed by a bad pair must never run as a prefix.
    for (const tail of ['f', 'g', '00', 'z0', '0z'])
        assert.equal(functionCountHex(bytes(hex + tail)), -1n)
    for (let end = 0; end < raw.length; end++)
        assert.equal(functionCount(raw.subarray(0, end)), -1n, 'incomplete fixture ' + end)

    function invalid(bytes) {
        assert.equal(WebAssembly.validate(bytes), false)
        assert.equal(functionCount(bytes), -1n)
    }
    assert.equal(raw[8], 1)
    const end = raw.findIndex((b, i) => i >= 9 && b < 128)
    assert(end >= 9 && end < 13)
    const head = [...raw.slice(0, end), raw[end] + 128]
    while (head.length < 13) head.push(128)
    const tail = raw.subarray(end + 1)
    // Extra zero groups are legal up to the five-octet u32 limit.
    const padded = Uint8Array.from([...head, 0, ...tail])
    assert(WebAssembly.validate(padded))
    assert.equal(functionCount(padded), count)
    invalid(Uint8Array.from([...head, 128, 0, ...tail]))
    invalid(Uint8Array.from([...head, 16, ...tail]))
    invalid(raw.slice(0, -1))
    invalid(Uint8Array.from([...raw, 0]))
    invalid(raw.with(-1, 0))
    console.log(name, count, 'function bodies and', raw.length, 'incomplete prefixes checked')
    return count
}
assert.notEqual(fixture(process.argv[3], 'BitChecks.main'), fixture(process.argv[4], 'GroupChecks.main'))
