import { execFileSync } from 'node:child_process'
import { basename, dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { chmodSync, copyFileSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'

const root = dirname(fileURLToPath(import.meta.url))
const scratch = mkdtempSync(join(tmpdir(), 'wavelet-explore-'))
const wvl = process.env.WVL || 'wvl'
const out = join(root,'build')
const lib = join(root,'../../stdlib/node')
const std = (...paths) => paths.map(p => join(lib,'..',p+'.rs.wvl'))
const local = (...paths) => paths.map(p => join(root,p))

function compile(name, file, sources, adapter) {
  const folder = join(scratch,name)
  mkdirSync(folder)
  const inputs = sources.map((source,i) => {
    const input = 'module' + i + '_' + basename(source)
    copyFileSync(source,join(folder,input))
    return input
  })
  execFileSync(wvl,['web',name,...inputs,'-o',file],
    {cwd:folder,stdio:'inherit'})
  let data = readFileSync(join(folder,file),'utf8')
  if (adapter) {
    const specifier = JSON.stringify(adapter)
    if (data.split(specifier).length !== 2) throw Error('Expected import '+adapter)
    data = data.replace(specifier,JSON.stringify('./'+basename(adapter)))
  }
  writeFileSync(join(out,file),data)
}

try {
  mkdirSync(out,{recursive:true})
  compile('Course','course.mjs',local('course.rs.wvl'))
  compile('Site','app.mjs',[
    ...std('node/launch_host','node/launch','node/http_server'),
    ...local('server.rs.wvl','routes.rs.wvl')
  ],'wavelet-node/launch.mjs')
  compile('HttpLifetime','lifetime.mjs',std('node/http_lifetime'))
  compile('ExploreEditor','editor.mjs',[
    ...local('browser/editor/editor.rs.wvl'),
    ...std('editor/editor','text/parts','text/replace','text/list','text/search')
  ])
  copyFileSync(join(root,'browser/editor/hook.mjs'),join(out,'hook.mjs'))
  compile('LogoAPI','runtime.mjs',std('browser/browser',
    'parsing/grammar','parsing/grammar_source',
    'languages/logo','languages/turtle','languages/logo_api'))
  compile('ExploreStorage','storage.mjs',[
    ...local('course.rs.wvl','browser/draft.py.wvl',
      'browser/storage.py.wvl','browser/raw_storage.rs.wvl'),
    ...std('encoding/byte_view','encoding/json_stream',
      'encoding/json_object','encoding/json_write')
  ],'wavelet-browser/raw-storage.mjs')
  copyFileSync(join(root,'browser/raw-storage.mjs'),join(out,'raw-storage.mjs'))
  execFileSync(process.execPath, ['../contention/build.mjs', wvl], {
    cwd: root, stdio: 'inherit'
  })
  for (const file of ['launch.mjs','site.mjs','site_entry.mjs']) {
    copyFileSync(join(lib,file),join(out,file))
  }
  chmodSync(join(out,'site_entry.mjs'),0o755)
  const lab = readFileSync(join(root, '../contention/build/index.html'), 'utf8')
  const label = 'Wavelet <span>Interactive lessons</span>'
  if (!lab.includes(label)) throw Error('Lab header changed')
  writeFileSync(join(root, 'build/contention.html'), lab.replace(label,
    '<a href="/" style="color:inherit">Wavelet Explore</a>'))
} finally {
  rmSync(scratch, {recursive:true, force:true})
}
