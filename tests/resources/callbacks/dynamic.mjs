// Build real applications. Each run chooses a captured scalar from an
// independently granted file. The generated function must not reread it.
import {spawnSync} from 'node:child_process'
import assert from 'node:assert/strict'
import {
  copyFileSync, existsSync, mkdtempSync, readFileSync, rmSync,
  writeFileSync
} from 'node:fs'
import {join} from 'node:path'
import {tmpdir} from 'node:os'

const compiler = process.argv[2]
const work = mkdtempSync(join(tmpdir(), 'wavelet-captures-'))
const stale = /use of closed or revoked resource/
const revoked = /^Wavelet: grant revoked$/
const denied = /permission denied for readers grant missing/
let tested = 0

function build(name, action, finish, error) {
  const input = name + '.rs.wvl'
  const output = join(work,name + '.cjs')
  writeFileSync(join(work,input), `module Probe
grants
import Actions (dispatch, run, makeCancel, makeClose, makeOpen, makeRevoke,
    measureBy, multiOpen, pairFrom, revokeNamed, partial, peek, factory,
    cancel, multiBan)
export main
type Op = fn(Reader) -> Unit needs Streams
fn choice() -> Text needs { Streams } {
    decode_utf8(read_all_bytes(reader("choice")))
}
fn decorated(key:Text)->Op { makeCancel(text_concat(key, "")) }
fn decide(required:Text, revokeKey:Text, n:Int)->Op {
    pairFrom(revokeKey,required,n+1)
}
fn choose(key:Text, flag:Bool, r:Reader)->Unit needs { Streams } {
    cancel(key)
}
fn fromFlag(key:Text, flag:Bool)->Op { choose(key, !flag) }
fn side(r:Reader)->Int needs { Streams } {
    let out=writer("side");
    write_all(out,utf8("hit"))
}
fn main()->Int needs { Streams } {
    let a=reader("one");
    let b=reader("one");
    let c=reader("two");
    let done=${action};
    ${finish}
}`)
  const r=spawnSync(compiler,['build','--target','js','--entry','Probe.main',
    input,'actions.rs.wvl','-o',output],{cwd:work,encoding:'utf8'})
  if (r.error) throw r.error
  assert.equal(r.signal,null)
  if (error) {
    assert.equal(r.status,1,name)
    assert.match(r.stderr,error)
    assert.ok(!existsSync(output))
    tested++
  } else {
    assert.equal(r.status,0,name+' '+r.stderr)
  }
  return output
}

function run(program,key,expected,side=false) {
  const folder = mkdtempSync(join(work,'run-'))
  for (const [file,data] of Object.entries({
    one:'x',two:'yz',choice:key,spare:'q',
    policy:JSON.stringify({version:1,readers:{
      one:'one',two:'two',choice:'choice',spare:'spare'
    },writers:{side:'side'}})
  })) writeFileSync(join(folder,file),data)
  const r=spawnSync(process.execPath,[program,'--grants','policy','--audit-grants'],
    {cwd:folder,encoding:'utf8'})
  if (r.error) throw r.error
  const info = program+' '+key+' '+r.stderr
  const lines = r.stderr.trimEnd().split('\n')
  const audit = JSON.parse(lines.pop())
  assert.equal(audit.opened,audit.closed,info)
  assert.equal(audit.active,0,info)
  assert.equal(audit.writes,side?1:0,info)
  assert.equal(existsSync(join(folder,'side')),side,info)
  if (side) assert.equal(readFileSync(join(folder,'side'),'utf8'),'hit')
  if (typeof expected === 'number') {
    assert.equal(r.status,0,info)
    assert.equal(r.stdout,String(expected)+'\n',info)
    assert.deepEqual(lines,[],info)
  } else {
    assert.equal(r.status,1,info)
    assert.equal(r.stdout,'',info)
    assert.match(lines.join('\n'),expected,info)
  }
  tested++
  return audit
}

try {
  copyFileSync(join(import.meta.dirname,'actions.rs.wvl'),join(work,'actions.rs.wvl'))
  const a = 'byte_len(read_all_bytes(a))'
  const b = 'byte_len(read_all_bytes(b))'
  const c = 'byte_len(read_all_bytes(c))'

  for (const [id,op] of [
    ['factory','makeCancel(choice())'],
    ['partial','bind(revokeNamed,choice())'],
    ['computed','decorated(choice())'],
    ['alias','choice(); let f=makeCancel(done); let applied=f(a)']
  ]) {
    const action = id==='alias' ? op : 'dispatch('+op+',a)'
    const file = build(id,action,'side(b)')
    const ok = run(file,'two',3,true)
    assert.equal(ok.opened,6,id)
    assert.equal(ok.reads,2,id)
    run(file,'one',revoked)
    run(file,'missing',denied)
  }
  const cancel = build('deferred','makeCancel(choice())',b)
  run(cancel,'one',1)
  const read = build('read','dispatch(makeCancel(choice()),a)',c)
  run(read,'one',2)
  run(read,'two',revoked)

  for (const [id,op] of [
    ['implicit','makeClose(text_len(choice()))'],
    ['explicit','bind(partial,text_len(choice()))']
  ]) {
    run(build(id,'dispatch('+op+',a)',b),'one',1)
    build(id+'-closed','dispatch('+op+',a)',a,stale)
  }
  run(build('measure','run(a,measureBy(text_len(choice())))','done + '+a),'two',1)
  build('revoke','dispatch(makeRevoke(text_len(choice())),a)',b,stale)
  for (const [id,op] of [
    ['open','makeOpen(choice())'],
    ['multi','multiOpen(choice())'],
    ['direct','bind(factory,choice())']
  ]) {
    const file = build(id,'invoke('+op+',0); let stopped=revoke_reader(a)',
      'byte_len(read_all_bytes(done))')
    run(file,'one',revoked)
    run(file,'two',2)
  }
  const pair = 'dispatch(decide("spare","two",text_len(choice())),a)'
  run(build('ordered',pair,b),'one',1)
  build('ordered-stopped',pair,c,stale)
  const flag = 'dispatch(fromFlag("two",choice()=="two"),a)'
  run(build('flag',flag,b),'one',1)
  build('flag-stopped',flag,c,stale)
  build('neighbor','dispatch(multiBan(choice(),"two"),a)',c,stale)
  console.log(tested+' dynamic capture checks passed.')
} finally {
  rmSync(work,{recursive:true,force:true})
}
