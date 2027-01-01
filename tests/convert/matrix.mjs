// Run from any directory with an absolute compiler path or wvl on PATH.
import assert from 'node:assert/strict'
import {spawnSync} from 'node:child_process'
import {
  copyFileSync, cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync,
  rmSync, writeFileSync
} from 'node:fs'
import {tmpdir} from 'node:os'
import {join, resolve} from 'node:path'
import {DatabaseSync} from 'node:sqlite'

const root = resolve(import.meta.dirname,'../..')
const work = mkdtempSync(join(tmpdir(),'wavelet-views-'))
const wvl = process.argv[2] || 'wvl'
const env = {...process.env, WVL_STDLIB:join(root,'stdlib'),
  WVL_REFERENCE:join(work,'disabled')}
const views = ['rs','py','ml','logo','ex','lisp','law','canonical','java']
const suffix=view => view==='canonical'?'.wvl':'.'+view+'.wvl'
const examples = join(import.meta.dirname,'examples')
const read = path => readFileSync(path,'utf8')
const write = (path,text) => writeFileSync(join(work,path),text)

function invoke(program,args,failure) {
  const r = spawnSync(program,args,{cwd:work,env,encoding:'utf8'})
  if (r.error) throw r.error
  assert.equal(r.signal,null)
  if (failure) {
    assert.notEqual(r.status,0)
    assert.match(r.stderr,failure)
  } else {
    assert.equal(r.status,0,args.join(' ') + '\n' + r.stderr)
  }
  return r
}
const cli = (...args) => invoke(wvl,args).stdout
const node = (...args) => invoke(process.execPath,args)

function setup() {
  cpSync(examples,join(work,'source'),{recursive:true})
  mkdirSync(join(work,'node_modules/wavelet-node'),{recursive:true})
  for (const name of ['term','reduce','infer']) {
    const src = 'compiler/kernel/' + name + '.rs.wvl'
    copyFileSync(join(root,src),join(work,name+'.rs.wvl'))
  }
  for (const name of ['host','http_host','sql_host','rows']) {
    const file = name + '.rs.wvl'
    copyFileSync(join(root,'stdlib/node',file),join(work,file))
  }
  write('node_modules/wavelet-node/host.mjs',cli('run','host.rs.wvl'))
  const db = new DatabaseSync(join(work,'rooms.sqlite'))
  try {
    db.exec(`CREATE TABLE rooms(name TEXT PRIMARY KEY,capacity INTEGER,taken INTEGER);
      INSERT INTO rooms VALUES ('Main 🌊',16,2),('Studio',9,1)`)
  } finally {
    db.close()
  }
  write('allow.json', JSON.stringify({version:1,readers:{taken:'tickets'}}))
  write('deny.json', JSON.stringify({version:1}))
}

function compare(folder,view) {
  for (const stem of ['seats','index','report']) {
    const name = stem + suffix(view)
    const actual = read(join(work,folder,name))
    assert.equal(actual, read(join(examples,view,name)),join(folder,name))
    for (const line of actual.split('\n')) assert.ok([...line].length <= 80,line)
  }
}

const build = ['build','--target','js','--entry','Seats.main']

function execute(folder,view,n) {
  const program = folder + '.cjs'
  cli(...build,join(folder,'seats'+suffix(view)),'-o',program)
  write('tickets','x'.repeat(n))
  const result = node(program,'--grants','allow.json','--audit-grants')
  assert.equal(result.stdout.trim(),String((16-n)*3))
  const audit = JSON.parse(result.stderr)
  assert.equal(audit.opened,1)
  assert.equal(audit.closed,1)
  assert.equal(audit.automatic,0)
  assert.equal(audit.active,0)
  if (view === 'py') {
    invoke(process.execPath,[program,'--grants','deny.json'],
      /permission denied for readers grant taken/)
  }
}

function evidence(folder,view) {
  const file = stem => join(folder,stem+suffix(view))
  assert.equal(cli('run',file('index'),'term.rs.wvl','reduce.rs.wvl',
    'infer.rs.wvl').trim(),'42')
  const service = view+'.mjs'
  cli('web','SeatReport','http_host.rs.wvl','sql_host.rs.wvl','rows.rs.wvl',
    file('report'),'-o',service)
  for (const [room,value] of [['Main 🌊','42'],['Studio','24'],["' OR 1=1 --",'null']]) {
    const response = node('node_modules/wavelet-node/host.mjs',service,
      '--db','theatre=rooms.sqlite','--request','GET','/seats?room='+encodeURIComponent(room))
    assert.equal(response.stdout.trim(),value)
  }
}

function reject(source,match) {
  write('broken.py.wvl',source)
  invoke(wvl,[...build,'broken.py.wvl','-o','bad.cjs'],match)
  assert.ok(!existsSync(join(work,'bad.cjs')))
}

try {
  setup()
  cli('format','--check','source')
  for (const [j,dst] of views.entries()) {
    cli('convert','source','--to',dst,'-o',dst)
    cli('format','--check',dst)
    for (const [i,src] of views.entries()) {
      const folder = join(dst,src)
      compare(folder,dst)
      const back = 'back-'+src+'-'+dst
      cli('convert',folder,'--from',dst,'--to',src,'-o',back)
      compare(back,src)
      execute(folder,dst,(i*views.length+j)%16)
      if (i === (j+1)%views.length) evidence(folder,dst)
      compare(folder,dst)
    }
    console.log(dst+': nine executable round trips, vector witness and SQLite passed')
  }
  for (const view of views) compare(join('source',view),view)
  const src = read(join(examples,'py/seats.py.wvl'))
  reject(src.replace('capacity - taken','capacity + taken'),/proof failed/)
  reject(src.replace('consume(batch)','consume(batch) + consume(batch)'),
    /duplicate linear use/)
  console.log('All 81 pairs passed. Rejected missing grants, bad proof and double use.')
} finally {
  rmSync(work,{recursive:true,force:true})
}
