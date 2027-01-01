import assert from 'node:assert/strict'
import {pathToFileURL} from 'node:url'

const api = await import(pathToFileURL(process.argv[2]))
const limit = 1048576n
const boundary = new Uint8Array(2 + Number(limit) - 1536)
boundary[1] = 255
boundary[boundary.length-2] = 99
const one = api.push(api.empty(),'one',420n,boundary)
assert.equal(api.size(one,0n,1n),limit)
const data = api.pack(one,0n,1n,limit)
assert.equal(data.length,Number(limit))
assert.equal(data[512],255)
assert.equal(data[data.length-1025],99)
assert.equal(api.refused(one,0n,1n,limit-1n),true)
const extra = api.push(api.empty(),'past',0n,new Uint8Array(boundary.length+1))
assert.equal(api.refused(extra,0n,1n,limit+512n),true)

const body = Uint8Array.of(0,0)
let files = api.empty()
for (let i=0; i<2046; i++)
    files = api.push(files,'file-'+i,0n,body)
assert.equal(api.size(files,0n,2046n),limit)
const full = api.pack(files,0n,2046n,limit)
assert.equal(full.length,Number(limit))
for (let i=0; i<2046; i++) {
    const name = 'file-'+i
    assert.equal(Buffer.from(full.slice(512*i,512*i+name.length)).toString(),name)
}
assert.deepEqual(full.slice(-1024),new Uint8Array(1024))
assert.equal(api.refused(api.push(files,'extra',0n,body),0n,2047n,limit+512n),true)
console.log('USTAR byte and entry limits passed with 1 large and 2046 empty files')
