// Check the named coverage against both the pinned inventories and the
// modules actually registered in this suite, without fetching anything.
import { strict as assert } from 'node:assert'
import { readFileSync } from 'node:fs'

const read = file => readFileSync(new URL(file, import.meta.url), 'utf8')
const rows = file => read('../../docs/beta13/' + file).trimEnd()
    .split('\n').map(row => row.split('\t'))
const inventory = rows('xgo-methods.tsv').slice(1)
const coverage = rows('xgo-coverage.tsv').slice(1)
const packages = new Set(rows('go-stdlib.txt').map(([name]) => name))
const registered = new Map()
for (const [, folder, file, name] of read('check.sh').matchAll(
    /^verify (\w+) (\w+) (\w+) /gm
)) {
    const source = read('../../stdlib/' + folder + '/' + file + '.rs.wvl')
    assert(source.startsWith('module ' + name + '\n'), name)
    assert(!registered.has(name), name)
    registered.set(name, new Set())
}
const referenced = new Set()
for (const [pkg, names, scope] of rows('go-references.tsv').slice(1)) {
    assert(packages.has(pkg) && scope, pkg)
    for (const name of names.split(',')) {
        assert(registered.has(name), name)
        referenced.add(name)
    }
}
// XGo's range constructor has no matching Go standard package.
assert(rows('xgo-other.tsv').some(([kind, , name]) =>
    kind === 'function' && name === 'newRange'))
referenced.add('RangeCursor')
for (const name of ['current', 'more', 'remaining'])
    registered.get('RangeCursor').add(name)
referenced.add('IntRange')
registered.get('IntRange').add('rangeLength')
registered.get('IntRange').add('rangeAt')
// Both XGo integer interpretations share a pair of signed Int words.
for (const t of ['uint128','int128']) {
    assert(rows('xgo-other.tsv').some(([kind, , name]) => kind === 'type' && name === t))
}
referenced.add('WideArithmetic')
for (const name of ['addHigh','addLow','subHigh','subLow','mulHigh','mulLow','compareSigned','compareUnsigned'])
    registered.get('WideArithmetic').add(name)
for (const name of ['validWidth','canPut','wireByte','pack','append','put'])
    registered.get('BinaryFixed').add(name)
for (const name of ['marshalBinary','appendBinary','accepted','highWord','lowWord'])
    registered.get('PcgBinary').add(name)
for (const name of ['length','wire','refused','roundTrip'])
    registered.get('GzipWriter').add(name)
assert.deepEqual(referenced, new Set(registered.keys()))
const key = row => row.slice(0, 2)
assert.deepEqual(coverage.map(key), inventory.map(key))
for (const [receiver, method, profile, name, operation, scope] of coverage) {
    assert(receiver && method && scope)
    if (profile === 'open') {
        assert.equal(name, '-')
        assert.equal(operation, '-')
    } else {
        const kind = name.startsWith('TextList') ? 'vector' : 'scalar'
        assert.equal(profile, name === 'TextSlice' ? 'view' : kind)
        assert(registered.has(name), name)
        registered.get(name).add(operation)
    }
}

export function verifyCoverage(name, calls) {
    assert(registered.has(name), name)
    for (const operation of registered.get(name))
        assert(calls.has(operation), name + '.' + operation + ' was not exercised')
}
