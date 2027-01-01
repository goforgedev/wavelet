import { strict as assert } from 'node:assert'
import { createInterface } from 'node:readline'

const origin = 'https://reader.example'
const input = createInterface({ input: process.stdin, crlfDelay: Infinity })
let checked = 0, refused = 0
for await (const line of input) {
    const [op,expected,link] = JSON.parse(line)
    if (op !== 'href') continue
    if (!expected) {
        refused++
        continue
    }
    const [path,ref] = link.args
    const base = new URL(path,origin)
    const resolved = new URL(ref,base)
    assert.equal(resolved.origin,origin)
    assert.equal(resolved.href,origin+expected,JSON.stringify({path,ref,expected,href:resolved.href}))
    checked++
}
assert(checked > 0 && refused > 0)
console.log(checked,'local links agreed with WHATWG URL and Go,',refused,'refusals')
