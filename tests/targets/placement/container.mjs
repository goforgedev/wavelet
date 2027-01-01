// Trusted deployer. Only hashes and public ABIs go into the launch policy.
// The guest reads untrusted code bytes separately from standard input.
import { readFileSync } from 'node:fs'
import { spawnSync } from 'node:child_process'
import { basename } from 'node:path'
import assert from 'node:assert/strict'

const image = process.env.WVL_NODE_IMAGE || 'docker.io/library/node:26-bookworm-slim'
const engine = process.env.WVL_CONTAINER || 'podman'
const policy = []
const payload = []
for (const dir of ['old/rate', 'new/rate', 'bill', 'old/checkout', 'new/checkout']) {
  const path = 'public/' + basename(dir) + '.wasm'
  const {entry: name, signature, files} =
    JSON.parse(readFileSync(dir + '/manifest.json'))
  const expected = files.find(f => f.file === path).sha256
  policy.push({expected, name, signature})
  payload.push(readFileSync(dir + '/' + path, 'base64'))
}
const source = [
  readFileSync(new URL('../../../tools/targets/scalar.mjs', import.meta.url), 'utf8'),
  'const policy = ' + JSON.stringify(policy),
  readFileSync(new URL('guest.mjs', import.meta.url), 'utf8')
].join('\n')
const args = ['run', '--pull=never', '--rm', '-i', '--read-only', '--network=none',
  '--cap-drop=all', '--user=65534:65534', '--security-opt=no-new-privileges', image,
  'node', '--input-type=module', '-e', source]
function place(bytes) {
  const result = spawnSync(engine, args, {
    input: JSON.stringify(bytes), timeout: 30000, encoding: 'utf8'
  })
  if (result.error) throw result.error
  return result
}
// Hand off a verified, incomplete placement between two separate guests.
// The second guest receives the first guest's checkpoint and only the missing
// definitions from the deployer. A checkpoint has no authority of its own.
const partial = place({staged: [], delta: payload.slice(0, 2)})
assert.equal(partial.status, 0, partial.stderr)
const {staged, missing} = JSON.parse(partial.stdout)
assert.deepEqual(staged, payload.slice(0, 2))
assert.deepEqual(missing, policy.slice(2).map(p => p.expected))
const delta = payload.slice(2)
const success = place({staged, delta})
assert.equal(success.status, 0, success.stderr)
assert.deepEqual(JSON.parse(success.stdout), [[42, 44], [6, 8], [-8, -6]])
// A complete same-ABI replacement cannot be substituted under the old pin.
const changed = place({staged: [staged[1], staged[1]], delta})
assert.equal(changed.status, 1, changed.stderr)
assert.match(changed.stderr, /Error: Wavelet calculation digest mismatch/)
assert.equal(changed.stdout, '')
console.log('Guests: resumed placement, matched both Wasm closures, refused substitution')
