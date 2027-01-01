import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {pathToFileURL} from 'node:url'
const api=await import(pathToFileURL(process.argv[2]))
const [n,s,separator,joined,arranged,fields,words,head]=JSON.parse(readFileSync(0,'utf8'))
function same(name,got,want) {
    assert.equal(Buffer.byteLength(got),Buffer.byteLength(want),name+' size')
    assert(Buffer.from(got).equals(Buffer.from(want)),name+' content')
}
same('split and join',api.separated(s,separator),joined)
same('finite split after',api.prefix(s,separator,BigInt(Math.floor(n/2))),head)
same('fields',api.words(fields),words)
same('uppercase, stable sort, compact and join',api.transform(s,separator),arranged)
console.log(n,'input pieces matched all four Go text results byte for byte')
