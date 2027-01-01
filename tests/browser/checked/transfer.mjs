import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { pathToFileURL } from 'node:url'

const [self, path, peer] = process.argv.slice(1)
const { $wavelet, Catalog: C, Cart, Other } = await import(pathToFileURL(path))
const { describe, encode, decode } = $wavelet
const part = C.Part(21n, true)
const min = -(1n << 63n)
const p = 'Catalog.Part'
const l = 'Cart.Line'
const inputs = [
  [l, Cart.Line(part, 2n)],
  ['Catalog.Selections', C.Selections_push(
    C.Selections_push(C.Selections_empty(), C.Empty()), C.Chosen(part))],
  ['Catalog.ByCode', C.ByCode_put(C.ByCode_empty(), min, part)],
  ['Catalog.Saved', C.Saved_insert(C.Saved_empty(), min)],
  ['Text', 'π\0📚'], ['Char', '🌐'], ['Unit', null], ['Bool', false],
  ['Int', (1n << 63n) - 1n]
]
if (!peer) {
  process.stdout.write(JSON.stringify(inputs.map(([t, x]) => encode(t, x))))
  process.exit(0)
}
const child = spawnSync(process.execPath, [self, peer], { encoding: 'utf8' })
assert.equal(child.status, 0, child.stderr)
const wires = JSON.parse(child.stdout)
const results = inputs.map(([t, x], i) => {
  assert.equal(wires[i], encode(t, x))
  return decode(t, wires[i])
})
const [line, choices, index, saved] = results
assert.equal(Cart.quote(line), 42n)
assert.equal(C.selected(C.Selections_get(choices, 0n)), false)
assert.equal(C.code(C.Selections_get(choices, 1n)), 21n)
assert.equal(C.read(C.ByCode_get(index, min)), 21n)
assert.equal(Cart.pinned(index, saved, min), true)
assert.deepEqual(results.slice(4), inputs.slice(4).map(x => x[1]))
assert.throws(() => Other.code(Cart.Line_part(line)))
assert.throws(() => encode(p, Other.Part(21n, true)))
assert.throws(() => encode(p, [0, 21n, true]))
assert.throws(() => describe('Private.Type'))
const id = describe(l)
assert.equal(id[2][1][0], p)
assert.throws(() => { id[2][1][1][1][0][0] = 'partId' })
assert.throws(() => decode('Other.Part', encode(p, part)))
assert.throws(() => decode(l, wires[0].replace('stocked', 'available')))
assert.throws(() => decode(l, wires[0].replace('Catalog.Part', 'Other.Part')))
assert.throws(() => decode(l, '[]'))
assert.throws(() => decode(l, wires[0] + ' extra'))
function reject(t, payload) {
  assert.throws(() => decode(t, JSON.stringify([describe(t), payload])))
}
for (const invalid of ['01', '-0', '1e2', null, 2, '9223372036854775808',
                       '-9223372036854775809', true]) {
  reject(l, [0, [0, invalid, false], '2'])
}
reject(p, [0, '21', 0])
reject(p, [0, '21'])
reject(p, [0, '21', true, null])
reject('Catalog.Selections', [[2]])
reject('Catalog.Selection', [1, null])
reject('Catalog.Saved', ['0', '0'])
reject('Catalog.ByCode', [['0', [0, '1', true]], ['0', [0, '2', false]]])
reject('Char', 'xx')
reject('Text', '\ud800')
