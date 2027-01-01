const fs = require('node:fs')
const assert = require('node:assert/strict')
const child = require('node:child_process')
const [, , tmp, ...names] = process.argv
const read = name => JSON.parse(fs.readFileSync(name,'utf8'))
const files = names.map(read)
const worker = tmp+'/proofs.cjs'
const run = require(worker)
assert.deepEqual(read(tmp+'/report'), read(__dirname+'/archive.json'))
assert(!fs.readFileSync(worker,'utf8').includes('function transport('))
for (const [i, d] of files.entries()) {
  assert(run(d).ok)
  const ty = run({mode:'normalize',term:d.type})
  assert(ty.ok)
  assert.deepEqual(ty.value,read(tmp+'/claims').declarations[i].infer)
  assert(run({term:read(tmp+'/forms').declarations[i].normalize,type:d.type}).ok)
}
const id = ['lam',['Bool'],['var',0]]
const p = run({mode:'identity',term:id})
assert(p.ok && run(p.declaration).ok)
const bad = [
  {term:['true'],type:['Bool'],fuel:0},
  {mode:'identity',term:['lam',['Bool'],['false']]},
  {mode:'identity',term:['var',0]},
  {mode:'infer',term:['var',Number.MAX_SAFE_INTEGER]},
  {mode:'infer',term:['U',-1]},
  {mode:'normalize',term:['Bool',['Bool']]},
  {mode:'infer',term:['mu',['pi',['var',0],['Bool']]]},
  {mode:'infer',term:['Vec',['Bool'],['true']]},
  {mode:'check',term:['true'],type:['Nat']},
  {mode:'check',term:['true'],type:['Bool'],fuel:10000001},
  {mode:'replay',trust:'kernel-checked',term:['true'],type:['Bool']}
]
const good = [
  ...files, {mode:'infer',term:id},
  {mode:'normalize',term:['app',id,['true']]}, p.declaration
]
const jobs = [...bad,...good]
const answers = JSON.parse(child.execFileSync(process.execPath,[worker],{
  input:JSON.stringify(jobs),encoding:'utf8',cwd:tmp,env:{PATH:''}
}))
assert.deepEqual(answers,jobs.map(run))
assert(answers.slice(0,bad.length).every(r=>!r.ok && r.error))
assert(answers.slice(bad.length).every(r=>r.ok))
assert.deepEqual(answers.at(-2).value,['true'])
