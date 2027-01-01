import assert from 'node:assert/strict'
import {readFileSync, writeFileSync} from 'node:fs'
import {pathToFileURL} from 'node:url'

const png = await import(pathToFileURL(process.argv[2]))
const [w, h, c] = process.argv.slice(3).map(BigInt)
const wrap = bytes => Uint8Array.from(Buffer.concat([Buffer.of(255), bytes, Buffer.of(128)]))
const file = wrap(readFileSync('reference'))
if (c <= 0n) {
    assert(png.refused(file, 1048576n))
} else {
    const samples = readFileSync('plain')
    const n = BigInt(samples.length)
    const needed = png.size(w, h, c)
    assert.equal(n, w*h*c)
    assert(png.layout(file, n, w, h, c))
    assert(!png.layout(file, n-1n, w, h, c))
    assert(png.refused(file, n-1n))
    assert.deepEqual(png.unpack(file, n), Uint8Array.from(samples))
    assert(png.failedWrite(w, h, c, wrap(samples), needed-1n))
    const stored = png.pack(w, h, c, wrap(samples), needed)
    assert.equal(BigInt(stored.length), needed)
    assert.deepEqual(png.unpack(wrap(stored), n), Uint8Array.from(samples))
    writeFileSync('stored', stored, {flag:'wx'})
}
