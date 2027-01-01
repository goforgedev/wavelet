// Conversion must leave even the input that failed parsing untouched.
import assert from 'node:assert/strict'
import {spawnSync} from 'node:child_process'
import {existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync} from 'node:fs'
import {join} from 'node:path'

const [wvl, tmp] = process.argv.slice(2)
const root = join(tmp,'mixed')
const out = join(tmp,'product')
const malformed = {
  java:'static long broken(long x) { return x }',
  canonical:'function broken() -> Int is 42',
  rs:'fn broken() -> Int { 1',
  py:'def main() -> Int:\n    return (1',
  ml:'main : Int\nmain = (1',
  logo:'to main -> Int\n  output (sum 1 2\nend',
  ex:'def main() -> Int do\n (1\nend',
  lisp:'(defn main [] -> Int 1',
  law:'function main() -> Int is 1'
}

function convert(args,problem) {
  const r = spawnSync(wvl,['convert',root,'--to','py','-o',out,...args],
    {encoding:'utf8'})
  if (r.error) throw r.error
  assert.equal(r.signal,null)
  if (problem) {
    assert.notEqual(r.status,0)
    assert.match(r.stderr,problem)
  } else {
    assert.equal(r.status,0,r.stderr)
  }
  if (problem || args.includes('--check')) assert.ok(!existsSync(out))
}

mkdirSync(join(root,'late'),{recursive:true})
const original = 'fn main()->Int{42}'
const input = join(root,'answer.wvl')
writeFileSync(input,original)
for (const [src,body] of Object.entries(malformed)) {
  const name = src==='canonical'?'late/error.wvl':'late/error.'+src+'.wvl'
  writeFileSync(join(root,name),body)
  for (const mode of [[],['--check']]) {
    convert(['--from',src,...mode],new RegExp(src==='canonical'?'error[.]wvl':'error[.]'+src+'[.]wvl'))
    assert.equal(readFileSync(input,'utf8'),original)
    assert.equal(readFileSync(join(root,name),'utf8'),body)
  }
}
// A selected valid file can coexist with all eight other broken forms.
writeFileSync(join(root,'late/error.rs.wvl'),'fn answer()->Int{6*7}')
convert(['--from','rs','--check'])
convert(['--from','rs'])
assert.deepEqual(readdirSync(out).sort(),['late'])
assert.deepEqual(readdirSync(join(out,'late')),['error.py.wvl'])
assert.equal(readFileSync(input,'utf8'),original)
// Select by filename. A plain source whose contents are legacy Rust-like
// Wavelet still runs and converts when explicitly selected as canonical.
writeFileSync(join(root,'late/error.wvl'),'function answer() -> Int is 42 end function')
const previous=join(tmp,'legacy')
const result=spawnSync(wvl,['convert',root,'--from','canonical','--to','py','-o',previous],{encoding:'utf8'})
assert.equal(result.status,0,result.stderr)
assert.deepEqual(readdirSync(previous).sort(),['answer.py.wvl','late'])
assert.deepEqual(readdirSync(join(previous,'late')),['error.py.wvl'])
assert.equal(readFileSync(input,'utf8'),original)
console.log('All nine parse failures stayed isolated. Mixed input selection passed.')
