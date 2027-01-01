// Compile-only coverage. Do not substitute implementations for dependencies.
import {spawnSync} from 'node:child_process'
import {mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join, resolve} from 'node:path'

const [compiler, target = 'wasm', ...selection] = process.argv.slice(2)
if (!compiler) throw Error('expected compiler path and optional target')
const witnesses = selection[0] === '--witnesses'
if (witnesses) selection.shift()
const folder = resolve('stdlib/resources')
const source = readFileSync(join(folder, 'pool.rs.wvl'), 'utf8')
const protocol = readFileSync(join(folder, 'pool_protocol.rs.wvl'), 'utf8')
const manual = readFileSync('tests/resources/portable/manual.rs.wvl', 'utf8')
const prelude = source.slice(0, source.indexOf('\nexport'))
const types = source.slice(source.indexOf('enum Scope'), source.indexOf('fn sameScope'))
const functions = new Map([...source.matchAll(/^fn (\w+)\([\s\S]*?^\}$/gm)]
    .map(([body,name]) => [name,body]))
if (functions.size !== source.match(/^fn /gm).length) throw Error('incomplete parse')

function dependencies(name, set = new Set()) {
    if (set.has(name)) return set
    if (!functions.has(name)) throw Error('unknown function ' + name)
    set.add(name)
    const body = functions.get(name).replace(/\/\/.*|"(?:[^"\\]|\\.)*"/g, '')
    for (const [word] of body.matchAll(/\b\w+\b/g)) {
        if (functions.has(word)) dependencies(word, set)
    }
    return set
}

const work = mkdtempSync(join(tmpdir(), 'pool-coverage-'))
// A neutral entry asks the collector to validate every included body.
// It is never executed and does not count as a runtime test.
const probe = 'module Probe\nimport ResourcePool(Lease)\nexport main\nfn main()->Int{42}\n'
const write = (p,s) => writeFileSync(join(work,p + '.rs.wvl'),s)
try {
    for (const name of selection.length ? selection : ['full', ...functions.keys()]) {
        const full = name === 'full'
        // Preserve the original Lease and Owner representation witnesses
        // even for a consumer that never constructs a new receipt.
        const deps = full ? new Set(functions.keys())
            : dependencies(name, dependencies('unlock', dependencies('reveal')))
        // The default preserves the earlier baseline without a Task seal.
        // A second pass can supply the original one-use witness as well.
        if (witnesses) dependencies('unlockTask', deps)
        const bodies = [...functions].filter(([k]) => deps.has(k)).map(([,s])=>s)
        write('pool', full ? source : [prelude,'export Lease',types,...bodies].join('\n\n') + '\n')
        write('protocol',protocol)
        write('test', full ? manual : probe)
        rmSync(join(work,'out'), {force:true})
        const run = spawnSync(resolve(compiler), [
            'build', '--target', target, '--entry', full ? 'ManualReference.main' : 'Probe.main',
            'protocol.rs.wvl','pool.rs.wvl','test.rs.wvl','-o','out'
        ],{cwd:work,encoding:'utf8'})
        if (run.error || run.signal) throw run.error ?? Error(run.signal)
        const result = run.status === 0 ? 'compiled' : (run.stderr+run.stdout).trim().split('\n')[0]
        console.log([name, deps.size, result].join('\t'))
    }
} finally {
    rmSync(work,{recursive:true,force:true})
}
