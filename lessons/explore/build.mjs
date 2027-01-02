import { execFileSync } from 'node:child_process'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { chmodSync, copyFileSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'

const root = dirname(fileURLToPath(import.meta.url))
const scratch = mkdtempSync(join(tmpdir(), 'wavelet-explore-'))
const wvl = process.env.WVL || 'wvl'
try {
  copyFileSync(join(root, 'course.rs.wvl'), join(scratch, 'course.rs.wvl'))
  execFileSync(wvl, ['web', 'Course', 'course.rs.wvl', '-o', 'course.mjs'],
    {cwd: scratch, stdio: 'inherit'})
  const lib = join(root,'../../stdlib/node')
  const modules = ['launch_host.rs.wvl','launch.rs.wvl','http_server.rs.wvl']
  for (const file of modules) copyFileSync(join(lib,file),join(scratch,file))
  copyFileSync(join(root,'server.rs.wvl'),join(scratch,'server.rs.wvl'))
  copyFileSync(join(root,'routes.rs.wvl'),join(scratch,'routes.rs.wvl'))
  execFileSync(wvl,['web','Site',...modules,'routes.rs.wvl',
    'server.rs.wvl','-o','app.mjs'],
    {cwd:scratch,stdio:'inherit'})
  execFileSync(process.execPath, ['../contention/build.mjs', wvl], {
    cwd: root, stdio: 'inherit'
  })
  mkdirSync(join(root, 'build'), {recursive: true})
  copyFileSync(join(scratch, 'course.mjs'), join(root, 'build/course.mjs'))
  const out = join(root,'build')
  copyFileSync(join(lib,'http_lifetime.rs.wvl'),join(scratch,'http_lifetime.rs.wvl'))
  execFileSync(wvl,['web','HttpLifetime','http_lifetime.rs.wvl',
    '-o','lifetime.mjs'],{cwd:scratch,stdio:'inherit'})
  copyFileSync(join(scratch,'lifetime.mjs'),join(out,'lifetime.mjs'))
  const source = readFileSync(join(scratch,'app.mjs'),'utf8')
  const name = '"wavelet-node/launch.mjs"'
  if (source.split(name).length !== 2) throw Error('Expected the launch import')
  writeFileSync(join(out,'app.mjs'),source.replace(name,'"./launch.mjs"'))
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
