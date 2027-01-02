// Build only copies so the autoformatter cannot change the working tree.
import { execFileSync } from 'node:child_process'
import { basename, dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import {
  copyFileSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync,
  renameSync
} from 'node:fs'

const here = dirname(fileURLToPath(import.meta.url))
const root = join(here,'../..')
const dest = join(here,'build')
mkdirSync(dest,{recursive:true})
const tmp = mkdtempSync(join(dest,'stage-'))
const text = file => readFileSync(join(tmp,file),'utf8')
const write = (file,value) => writeFileSync(join(tmp,file),value)
const wvl = process.argv[2] || process.env.WVL || 'wvl'
const run = (...args) => execFileSync(wvl,args,{cwd:tmp,stdio:'inherit'})
const escape = s => s.replaceAll('&','&amp;').replaceAll('<','&lt;')
  .replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'",'&#x27;')
try {
  for (const source of ['stdlib/resources/pool_protocol.rs.wvl',
    'stdlib/resources/pool.rs.wvl','tests/resources/pool/bindings.rs.wvl',
    'lessons/contention/contention.py.wvl','lessons/contention/scene.py.wvl',
    'lessons/contention/contention.py.lawspec']) {
    copyFileSync(join(root,source),join(tmp,basename(source)))
  }
  const spec = 'contention.py.lawspec'
  run('spec','generate',spec,'--target','wavelet','-o','laws.rs.wvl')
  const titles = [...text(spec).matchAll(/^  property "([^"]+)":/gm)]
  if (titles.length !== 3) throw Error('Expected three lesson properties')
  let page = readFileSync(join(here,'page.html'),'utf8')
  const fill = (key,value) => {
    page = page.replaceAll('@@'+key+'@@', () => value)
  }
  titles.forEach((item,i) => fill('LAW'+(i+1),escape(item[1])))
  fill('SPEC',escape(text(spec)))
  fill('APP',escape(text('contention.py.wvl')))
  const protocol = 'pool_protocol.rs.wvl'
  const original = text(protocol)
  const guard = 'if stamp == generation\n'
  if (original.split(guard).length !== 2) throw Error('Missing unique guard')
  for (const mode of ['SAFE','BUG']) {
    if (mode === 'BUG') write(protocol,original.replace(guard,'if stamp > 0\n'))
    run('web','Lesson',protocol,'pool.rs.wvl','bindings.rs.wvl','laws.rs.wvl',
        'contention.py.wvl','scene.py.wvl','-o',mode+'.mjs')
    fill(mode,readFileSync(join(tmp,mode+'.mjs')).toString('base64'))
  }
  if (page.includes('@@')) throw Error('Unresolved placeholder')
  write('index.html',page)
  renameSync(join(tmp,'index.html'),join(dest,'index.html'))
} finally {
  rmSync(tmp,{recursive:true,force:true})
}
