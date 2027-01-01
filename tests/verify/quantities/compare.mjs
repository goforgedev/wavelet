import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

// A sentinel at the most significant end retains both length and zero bits.
function unpack(n) {
  assert.ok(Number.isSafeInteger(n) && n >= 1 && n <= 15)
  const bits = []
  while (n !== 1) { bits.push(Boolean(n & 1)); n >>= 1 }
  return Object.freeze(bits)
}
function code(bits) {
  return bits.reduceRight((rest, x) => 2 * rest + Number(x), 1)
}
const oracle = readFileSync('observations', 'utf8').trim().split('\n')
const seen = new Set()
const artifacts = await Promise.all(['proof', 'contract', 'plain'].map(async mode => {
  const rows = await import('./' + mode + '.mjs')
  const client = await import('./' + mode + '-owned.mjs')
  assert.deepEqual([rows.insert.length, rows.selectRows.length,
    rows.nested.length, client.score.length, rows.combine.length], [3, 4, 5, 5, 3])
  return { rows, client }
}))
assert.match(readFileSync('build/exec/oracle', 'utf8'),
  /function Main_insertBit\([^,]+,[^,]+,[^,)]+\)/)
for (const line of oracle) {
  const [u, v, bits, inserted, selected, nested, score, joined] = JSON.parse(line)
  const a = unpack(u), b = unpack(v)
  assert.ok(Number.isInteger(bits) && bits >= 0 && bits < 8)
  seen.add([u, v, bits].join(':'))
  const [outer, x, inner] = [4, 2, 1].map(mask => Boolean(bits & mask))
  for (const { rows, client } of artifacts) {
    const received = [code(rows.insert(a, outer, x)),
      code(rows.selectRows(a, b, outer, inner)),
      code(rows.nested(a, b, outer, x, inner)),
      client.score(a, b, outer, x, inner), code(rows.combine(a, b, 0n))]
    assert.deepEqual(received, [inserted, selected, nested, BigInt(score), joined],
      'different observation for ' + line)
  }
}
assert.equal(oracle.length, 1800)
assert.equal(seen.size, 1800)
console.log('1,800 distinct Idris 2 observations matched three Wavelet variants')
