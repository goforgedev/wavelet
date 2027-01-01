// Compare a local bundle with the manifest from its trusted build.
// Integrity alone cannot establish the publisher's identity.
import {createHash} from 'node:crypto'
import {lstatSync, readFileSync, readdirSync} from 'node:fs'
import {basename, resolve, join} from 'node:path'
import {calculation} from './scalar.mjs'

const [, , bundle, expected] = process.argv
if (!bundle || !expected || process.argv.length !== 4)
  throw Error('expected BUNDLE TRUSTED_MANIFEST')
const root = resolve(bundle)
const name = basename(root)
const files = [name + '.erl', 'public/' + name + '.wasm', 'public/scalar.mjs']
function contents(dir, names) {
  const path = join(root, dir)
  if (!lstatSync(path).isDirectory() ||
      JSON.stringify(readdirSync(path).sort()) !== JSON.stringify(names.sort()))
    throw Error('unexpected live bundle contents in ' + path)
}
function read(file) {
  const path = join(root, file)
  if (!lstatSync(path).isFile()) throw Error('expected a file at ' + path)
  return readFileSync(path)
}
contents('.', [files[0], 'manifest.json', 'public'])
contents('public', files.slice(1).map(f => basename(f)))
const trusted = readFileSync(expected)
if (!read('manifest.json').equals(trusted))
  throw Error('unexpected live manifest')
const {format, entry, signature, files: hashes} = JSON.parse(trusted)
if (format !== 'wavelet.live.1' || hashes.length !== files.length)
  throw Error('invalid live manifest')
const data = files.map((file, i) => {
  const bytes = read(file)
  const digest = createHash('sha256').update(bytes).digest('hex')
  if (file !== hashes[i].file || digest !== hashes[i].sha256)
    throw Error('live artifact mismatch for ' + file)
  return bytes
})
calculation(new WebAssembly.Module(data[1]), entry, signature)
console.log('Verified', entry, signature)
