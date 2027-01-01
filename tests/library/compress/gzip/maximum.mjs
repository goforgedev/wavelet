// Check the in-memory ceiling separately from the smaller grant fixture.
import assert from 'node:assert/strict'
import {writeFileSync} from 'node:fs'
import {pathToFileURL} from 'node:url'

const api = await import(pathToFileURL(process.argv[2]))
const dir = process.argv[3]
const field = Uint8Array.of(119,118,0,0)
const h = api.metadata(1700000000n,3n,field,'package.tar','Résumé')
const n = 1048576
const raw = Uint8Array.from({length:n+2},(_,i)=>((i*179)^i>>12)&255)
const size = api.length(BigInt(n),h)
assert.equal(api.length(BigInt(n+1),h),-1n)
assert.equal(api.refused(new Uint8Array(n+3),h,2n*size),true)
assert.equal(api.refused(raw,h,size-1n),true)
const result = api.stored(raw,h,size)
assert.equal(BigInt(result.length),size)
writeFileSync(dir+'/full.raw',raw.slice(1,-1),{flag:'wx'})
writeFileSync(dir+'/full.gz',result,{flag:'wx'})
