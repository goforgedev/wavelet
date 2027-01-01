import assert from 'node:assert/strict'
import { pathToFileURL } from 'node:url'

const path = pathToFileURL(process.argv[2]).href
const {Catalog, Cart, Other} = await import(path)
const copy = await import(path + '?other')
const part = Catalog.Part(21n, true)
const line = Cart.Line(part, 2n)
assert.equal(Cart.quote(line), 42n)
assert.equal(Cart.Line_part(line), part)
assert.equal(Catalog.echo(part), part)
assert.equal(Catalog.Part_code(part), 21n)
assert.equal(Catalog.Part_stocked(part), true)
assert.equal(Catalog.selected(Catalog.Empty()), false)
assert.equal(Catalog.selected(Catalog.Chosen(part)), true)
assert.equal(Catalog.code(Catalog.Chosen(part)), 21n)
assert.equal(Catalog.code(Catalog.Empty()), -1n)
assert.equal(Cart.quote(Cart.with_Line_count(line, 3n)), 63n)
assert.equal(Cart.quote(line), 42n)
assert.equal(Catalog.letter('📚'), '📚')
assert.equal(Catalog.query('é📚'), 'é📚')
assert.equal(Catalog.query(''), '')
assert.equal(Other.code(Other.Part(15n, false)), 15n)
assert.deepEqual(Cart.Line.signature, {
  args: ['Catalog.Part', 'Int'], result: 'Cart.Line'
})
assert.deepEqual(Catalog.Chosen.signature, {
  args: ['Catalog.Part'], result: 'Catalog.Selection'
})
assert.ok(Object.isFrozen(Catalog.Part.signature))
assert.ok(Object.isFrozen(Catalog.Part.signature.args))
assert.ok(Object.isFrozen(part))
assert.equal(Object.getPrototypeOf(part), null)
assert.deepEqual(Object.keys(part), [])
for (const n of [-(1n << 63n), (1n << 63n) - 1n]) {
  assert.equal(Catalog.read(Catalog.Part(n, false)), n)
}
for (const x of [
  Other.Part(21n, true), Catalog.Chosen(part), copy.Catalog.Part(21n, true),
  [0, 21n, true], {code: 21n, stocked: true}, Object.create(part),
  Object.assign({}, part), structuredClone(part), new Proxy(part, {}),
  Catalog.Part.signature, line, 21n, null
]) {
  assert.throws(() => Catalog.read(x), /expected Wavelet Catalog.Part/)
  assert.throws(() => Cart.Line(x, 1n), /expected Wavelet Catalog.Part/)
}
for (const x of [21, '21', 1n << 63n, -(1n << 63n) - 1n, true]) {
  assert.throws(() => Catalog.Part(x, true), /expected Wavelet Int/)
}
for (const x of ['', 'ab', 'e\u0301', '\ud800', 65, false]) {
  assert.throws(() => Catalog.letter(x), /expected Wavelet Char/)
}
assert.throws(() => Catalog.query('\udfff'), /expected Wavelet Text/)
assert.throws(() => Catalog.Part(0n, 1), /expected Wavelet Bool/)
assert.throws(() => Catalog.selected(part), /expected Wavelet Catalog.Selection/)
assert.throws(() => Catalog.read(), /wrong argument count/)
assert.throws(() => Catalog.read(part, true), /wrong argument count/)
assert.equal(Cart.quote(line), 42n)
console.log('Checked catalog, quantity and selection across modules')
