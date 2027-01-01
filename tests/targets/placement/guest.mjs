// Launched with the repository scalar library and independently pinned
// metadata. No source tree, compiler, host mounts or network in the guest.
import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'

const {staged, delta} = JSON.parse(readFileSync(0, 'utf8'))
const bodies = [...staged, ...delta]
assert.ok(bodies.length <= policy.length)
const resolve = await calculationSet(policy.slice(0, bodies.length).map((record, i) => ({
  ...record, bytes: Buffer.from(bodies[i], 'base64')
})))
assert.equal(resolve('0'.repeat(64)), undefined)
if (bodies.length < policy.length) {
  const verified = policy.slice(0, bodies.length).map(({expected}) =>
    Buffer.from(resolve(expected).bytes).toString('base64'))
  const missing = policy.slice(bodies.length).map(p => p.expected)
  console.log(JSON.stringify({staged: verified, missing}))
} else {
  const [a, b, c, old, next] = policy.map(({expected}) => resolve(expected).call)
  const answers = [17n, -1n, -8n].map(n => {
    const before = c(a(n)), after = c(b(n))
    assert.equal(before, old(n))
    assert.equal(after, next(n))
    return [Number(before), Number(after)]
  })
  console.log(JSON.stringify(answers))
}
