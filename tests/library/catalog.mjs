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
for (const name of ['code','size','complete','clean','count','lead','legal','sizeOf'])
    registered.get('Utf8Bytes').add(name)
for (const name of ['canonical','trimString','count','has','get','all'])
    registered.get('HttpHeaders').add(name)
for (const name of ['validWidth','canPut','wireByte','pack','append','put'])
    registered.get('BinaryFixed').add(name)
for (const name of ['marshalBinary','appendBinary','accepted','highWord','lowWord'])
    registered.get('PcgBinary').add(name)
for (const name of ['length','wire','refused','roundTrip'])
    registered.get('GzipWriter').add(name)
for (const name of ['splitAt','size','pack','refused'])
    registered.get('TarWriter').add(name)
for (const name of ['state','position','raw','beginning','both'])
    registered.get('JsonDecoder').add(name)
for (const name of ['accepted','members','names','frequency','state','raw','signedOk','signedValue','schema'])
    registered.get('JsonObject').add(name)
for (const name of ['accepted','status','detail','roundTrip'])
    registered.get('ProblemRead').add(name)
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

// The default body and each independent group use the same calls.
// Require every registered module to occur inside one group, then check
// the actual successful calls at the end of check.sh.
if (import.meta.main) {
    const groups = new Set(['text','scalar','streams','archives','binary','service'])
    const runs = new Map()
    let active
    for (const line of read('check.sh').split('\n')) {
        const start = line.match(/^if library_group (\w+); then$/)
        if (start) {
            assert.equal(active,undefined)
            assert(groups.has(start[1]),start[1])
            active = start[1]
        } else if (line === 'fi # library_group') {
            assert(active)
            active = undefined
        } else if (line.startsWith('verify ')) {
            const module = line.split(' ')[3]
            assert(active && registered.has(module) && !runs.has(module),module)
            runs.set(module,active)
        }
    }
    assert.equal(active,undefined)
    assert.deepEqual(new Set(runs.keys()),new Set(registered.keys()))
    assert.deepEqual(new Set(runs.values()),groups)
    if (process.argv[2] === '--modules') {
        const group = process.argv[3]
        assert(group === 'all' || groups.has(group))
        for (const [name, owner] of runs)
            if (group === 'all' || group === owner) console.log(name)
    }
}
