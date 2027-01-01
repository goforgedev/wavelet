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

// Each call crosses the generated public boundary. The host cannot turn
// its own array into a checked vector, or swap two public vector types.
const empty = Catalog.Parts_empty()
const stocked = Catalog.Parts_push(empty, part)
const otherPart = Catalog.Part(10n, false)
const latest = Catalog.Parts_set(stocked, 0n, otherPart)
const both = Catalog.Parts_concat(stocked, latest)
assert.equal(Catalog.Parts_len(empty), 0n)
assert.equal(Catalog.Parts_len(both), 2n)
assert.equal(Catalog.Parts_get(both, 0n), part)
assert.equal(Catalog.Parts_get(both, 1n), otherPart)
assert.equal(Cart.quote(Cart.fromParts(both, 2n)), 42n)
assert.equal(Cart.Line_part(Cart.fromParts(latest, 3n)), otherPart)
assert.deepEqual(Catalog.Parts_set.signature.args,
  ['Catalog.Parts', 'Int', 'Catalog.Part'])
assert.deepEqual(Cart.fromParts.signature.args, ['Catalog.Parts', 'Int'])
assert.equal(Object.isFrozen(both), true)
assert.equal(Array.isArray(both), false)
const selected = Catalog.Chosen(part)
const choices = Catalog.Selections_push(Catalog.Selections_empty(), selected)
assert.equal(Catalog.Selections_get(choices, 0n), selected)
assert.throws(() => Catalog.Parts_push(stocked, Other.Part(21n, true)), /Catalog.Part/)
assert.throws(() => Catalog.Parts_get(both, 0), /expected Wavelet Int/)
assert.throws(() => Catalog.Parts_get(both, -1n), /out of range/)
assert.throws(() => Catalog.Parts_set(both, 2n, part), /out of range/)
assert.throws(() => Catalog.Parts_concat(both, choices), /Catalog.Parts/)
assert.throws(() => Catalog.Parts_len(Cart.Lines_empty()), /Catalog.Parts/)
assert.throws(() => Cart.fromParts([part], 1n), /Catalog.Parts/)
assert.throws(() => Cart.fromParts(structuredClone(both), 1n), /Catalog.Parts/)
assert.throws(() => copy.Catalog.Parts_len(both), /Catalog.Parts/)

const original = Catalog.ByCode_empty()
const index = Catalog.ByCode_put(original, 21n, part)
const saved = Catalog.Saved_insert(Catalog.Saved_empty(), 21n)
assert.equal(Catalog.ByCode_len(original), 0n)
assert.equal(Catalog.ByCode_len(index), 1n)
assert.equal(Catalog.ByCode_get(index, 21n), part)
assert.equal(Cart.pinned(index, saved, 21n), true)
assert.equal(Cart.pinned(original, saved, 21n), false)
assert.equal(Cart.pinned(index, Catalog.Saved_remove(saved, 21n), 21n), false)
assert.equal(Catalog.Saved_len(Catalog.Saved_insert(saved, 21n)), 1n)
assert.equal(Catalog.ByCode_has(Catalog.ByCode_remove(index, 21n), 21n), false)
assert.equal(Catalog.ByCode_get(index, 21n), part)
assert.equal(Catalog.Saved_has(saved, 21n), true)
assert.deepEqual(Catalog.ByCode_put.signature.args,
  ['Catalog.ByCode', 'Int', 'Catalog.Part'])
assert.equal(Object.isFrozen(index) && Object.isFrozen(saved), true)
assert.throws(() => Catalog.ByCode_get(index, 0n), /missing key/)
assert.throws(() => Catalog.ByCode_get(index, 21), /Wavelet Int/)
assert.throws(() => Catalog.ByCode_put(index, 1n, line), /Catalog.Part/)
assert.throws(() => Catalog.ByCode_get(new Map([[21n,part]]), 21n), /Catalog.ByCode/)
assert.throws(() => Catalog.Saved_has(new Set([21n]), 21n), /Catalog.Saved/)
assert.throws(() => Catalog.Saved_len(index), /Catalog.Saved/)
assert.throws(() => copy.Catalog.ByCode_len(index), /Catalog.ByCode/)
assert.throws(() => Catalog.Saved_len(structuredClone(saved)), /Catalog.Saved/)
console.log('Checked vectors, maps and sets preserved nominal identity')
