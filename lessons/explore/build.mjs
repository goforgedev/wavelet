import { execFileSync } from 'node:child_process'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { copyFileSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'

const root = dirname(fileURLToPath(import.meta.url))
const scratch = mkdtempSync(join(tmpdir(), 'wavelet-explore-'))
const wvl = process.env.WVL || 'wvl'
try {
  copyFileSync(join(root, 'course.rs.wvl'), join(scratch, 'course.rs.wvl'))
  execFileSync(wvl, ['web', 'Course', 'course.rs.wvl', '-o', 'course.mjs'],
    {cwd: scratch, stdio: 'inherit'})
  execFileSync('python3', ['-B', '../contention/build.py', wvl], {
    cwd: root, stdio: 'inherit'
  })
  mkdirSync(join(root, 'build'), {recursive: true})
  copyFileSync(join(scratch, 'course.mjs'), join(root, 'build/course.mjs'))
  const lab = readFileSync(join(root, '../contention/build/index.html'), 'utf8')
  const label = 'Wavelet <span>Interactive lessons</span>'
  if (!lab.includes(label)) throw Error('Lab header changed')
  writeFileSync(join(root, 'build/contention.html'), lab.replace(label,
    '<a href="/" style="color:inherit">Wavelet Explore</a>'))
} finally {
  rmSync(scratch, {recursive:true, force:true})
}
