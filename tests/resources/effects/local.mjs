import assert from 'node:assert/strict'
import {spawnSync} from 'node:child_process'
import {existsSync, readFileSync, writeFileSync} from 'node:fs'
import {join} from 'node:path'

const [compiler, work] = process.argv.slice(2)
const observer = join(import.meta.dirname,'../exits/observe.cjs')
const source = readFileSync(join(import.meta.dirname,'local.rs.wvl'),'utf8')
function replace(text, needle, replacement) {
  assert.equal(text.split(needle).length, 2, 'changed fixture: ' + needle)
  return text.replace(needle, () => replacement)
}

function compile(name, code, error) {
  const src = name + '.rs.wvl', artifact = name + '.cjs'
  writeFileSync(join(work, src), code)
  const result = spawnSync(compiler, ['build','--target','js',src,'-o',artifact],
    {cwd: work, encoding:'utf8'})
  if (result.error) throw result.error
  assert.equal(result.status, error ? 1 : 0, name + ' ' + result.stderr)
  if (error) {
    assert.match(result.stderr,error,name)
    assert(!existsSync(join(work,artifact)))
  }
}

// Measure actual OS descriptor closure and generated arena release. Run all
// inputs first with the original artifact. The observer changes no decisions.
compile('local',source)
const js = readFileSync(join(work,'local.cjs'),'utf8')
const observe = artifact => replace(artifact, 'live.delete(a);', `
    live.delete(a);
    fs.writeSync(4, JSON.stringify([a.serial, n, live.size, a.writer === null,
      a.nodes.length, a.marks.length]) + '\\n');`)
const observed = observe(js)
writeFileSync(join(work,'observed.cjs'),observed)
writeFileSync(join(work,'omitted.cjs'),replace(observed,'B.arena_cleanup?.();',''))
writeFileSync(join(work,'grants.json'),JSON.stringify({version:1,readers:{input:'input'}}))

function test(program, input, output, released) {
  writeFileSync(join(work,'input'), input)
  const r = spawnSync(process.execPath, ['--require',observer,program+'.cjs',
    '--grants','grants.json','--audit-grants'],
    {cwd:work,encoding:'utf8',stdio:['ignore','pipe','pipe','pipe','pipe']})
  if (r.error) throw r.error
  const code = output === null ? 1 : 0
  assert.equal(r.status,code,r.stderr)
  assert.equal(r.stdout,code ? '' : output+'\n')
  const lines = r.stderr.trim().split('\n')
  if (code) assert.match(lines.shift(),/invalid UTF-8/)
  assert.equal(lines.length,1)
  assert.deepEqual(JSON.parse(lines[0]), {schema:'wavelet.grants.audit.1',
    opened:1,closed:1,automatic:1,reads:input.length ? 2 : 1,writes:0,launched:0,active:0})
  assert.deepEqual(JSON.parse(r.output[3]),{
    code,opened:['input'],closed:[0],live:0,peak:1})
  if (program !== 'local') {
    assert.equal(r.output[4],JSON.stringify([1,released,0,true,0,0])+'\n',
      'arena release missing or incomplete')
  }
}
const broken = Buffer.from([0xff])
for (const program of ['local','observed']) {
  test(program,'abcdefgh',8,2)
  test(program,'abcdefghi',-1,0)
  test(program,'',-2,0)
  // One node, a live writer and an active mark at the decoder exception.
  test(program,broken,null,1)
}
assert.throws(() => test('omitted',broken,null,1), /arena release missing/)
compile('swapped',replace(source,'<= quota','> quota'))
writeFileSync(join(work,'changed.cjs'),observe(readFileSync(join(work,'swapped.cjs'),'utf8')))
test('changed','abcdefgh',-1,0)

const call = 'invoke(next, read_all_bytes(input))'
const signature = 'fn deliver(next: Continue, input: Reader) -> Reply needs { State, Streams }'
const tests = [
  ['state',signature,signature.replace('State, ',''),/undeclared effects/],
  ['streams',signature,signature.replace(', Streams',''),/undeclared effects/],
  ['latent','-> Reply needs State','-> Reply',/expected/],
  ['double',call,'let first = '+call+'; '+call,/duplicate linear use/],
  ['lost',call,'Cancelled()',/unconsumed linear values/],
  ['onepath',call,'if true { '+call+' } else { Cancelled() }',/branches consume different linear values/],
  ['spent','arena_release(final)','arena_release(final) + arena_len(final)',/retired memory resource/],
  ['borrow','let current = arena_end(w);','let current = arena_end(w); let again = arena_leaf(w,1);',/retired memory resource/],
  ['rewound','let released = arena_release(final);',
    'let stale = arena_value(final, candidate); let released = arena_release(final);',/retired memory resource/],
  ['twice','let released = arena_release(final);',
    'let dup = arena_rewind(final,mark); let released = arena_release(dup);',/retired memory resource/],
  ['escape','fn finish(','type ReadBack = fn(Int) -> Int needs State\n'+
    'fn at(a:Arena,i:Int)->Int needs {State} {arena_len(a)+i}\n'+
    'fn leak(a:Arena)->ReadBack {bind(at,a)}\nfn finish(',/escaping borrow or mutable capture/]
]
for (const [name,key,text,why] of tests) compile(name,replace(source,key,text),why)
console.log('Effects: committed, declined, cancelled, interrupted; two mutations and',tests.length,'compile rejections')
