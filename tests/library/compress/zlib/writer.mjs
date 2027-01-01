import assert from 'node:assert/strict'
import {readFileSync,writeFileSync} from 'node:fs'
import {pathToFileURL} from 'node:url'

const codec = await import(pathToFileURL(process.argv[2]))
const wrap = data => Uint8Array.from(Buffer.concat([Buffer.from([255]),data,Buffer.from([128])]))
const plain = readFileSync('plain')
const reference = wrap(readFileSync('reference'))
const n = BigInt(plain.length)
const needed = codec.length(n)
assert.equal(codec.short(wrap(plain),needed-1n),true)
assert.equal(codec.refused(reference,n-1n),true)
assert.deepEqual(codec.unpacked(reference,n),Uint8Array.from(plain))
const stored = codec.compressed(wrap(plain),needed)
assert.equal(BigInt(stored.length),needed)
assert.deepEqual(codec.unpacked(wrap(stored),n),Uint8Array.from(plain))
writeFileSync('stored',stored,{flag:'wx'})
