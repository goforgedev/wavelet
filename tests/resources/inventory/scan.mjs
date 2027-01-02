// Inspect the selected compiler's embedded runtime schema as data, without
// importing it. Keep this review list independent of the compiler's grants.
import {readFileSync, readdirSync, realpathSync} from 'node:fs'
import {resolve} from 'node:path'
import {fileURLToPath} from 'node:url'

const root = resolve(fileURLToPath(new URL('../../../', import.meta.url)))
const library = resolve(process.argv[3] || root + '/stdlib')
const file = p => readFileSync(p, 'utf8').replace(/\\\r?\n\|/g, '')
const source = file(realpathSync(process.argv[2]))
const seed = JSON.parse(source.match(/^const SEED=(\{.*\});$/m)[1])
const rows = []
const declarations = new Set()
function add(...fields) {
  rows.push(fields.join('\t'))
}

for (const [profile, table] of [['plain', seed.plain], ['grants', seed.grants]]) {
  for (const [key, site] of Object.entries(table.sites)) {
    if (profile === 'grants' && Object.hasOwn(seed.plain.sites, key)) continue
    if (key.startsWith('e:') || site[2] === 'special' || site[1] === '@grant' && key.startsWith('t:'))
      add(profile, site[2], key.slice(2))
  }
  for (const [k, desc] of Object.entries(table.globals)) {
    if (profile === 'grants' && Object.hasOwn(seed.plain.globals, k) &&
        JSON.stringify(desc) === JSON.stringify(seed.plain.globals[k]) &&
        table.references[k] === seed.plain.references[k]) continue
    const [, args, result, effects] = desc
    add(profile, effects.join('+') || 'value', k, '(' + args.join(',') + ') -> ' + result, table.references[k])
  }
}
// A compiler-provided primitive extends both the seed and browser profiles.
// Check its sites, type, effect and lowering as well as the seed ABI.
const graph = file(root + '/compiler/driver/graph.rs.wvl')
const core = file(root + '/compiler/interfaces/interfaces.rs.wvl')
const identities = core.split('fn identities(base: Interface) -> Interface')[1]?.split('fn interfaces(')[0]
if (!identities || !graph.includes('Site("@core", "type", "ResourceId"') ||
    !graph.includes('Site("@core", "primitive", "fresh_resource"') ||
    !identities.includes('let name = "fresh_resource"') ||
    !identities.includes('let effect = Names_push(Names_empty(), "State")') ||
    !identities.includes('fn_ty(Args_empty(), named("ResourceId"), effect, false)') ||
    !identities.includes('Links_put(Interface_globals(base), name, "(()=>Symbol())")'))
  throw Error('Review resource identity primitive')
add('core', 'State', 'fresh_resource', '() -> ResourceId', 'Symbol()')
const policy = seed.grantHeader.match(/fields\(policy,\s*(\[.*?\])\)/)
for (const field of JSON.parse(policy[1])) add('grant-policy', 'field', field)
const groups = {
  'wavelet:dom': 'page/events/canvas',
  'wavelet:files': 'user-files',
  'wavelet:webgl2': 'GPU',
  'wavelet:assets': 'fetch/cache',
  'wavelet:storage': 'origin-storage',
  'wavelet:packed': 'typed-memory',
  'wavelet-node/launch.mjs': 'one-use-browser',
  'wavelet-node/worker-data.mjs': 'task-snapshot',
  'wavelet-textarea': 'active-selection',
  'wavelet-node/endpoint.mjs': 'one-use-reply',
  'go:html': 'value',
  'go:net/url': 'value',
  'go:regexp': 'value',
  'go:strconv': 'value',
  'go:unicode': 'value',
  'go:math/bits': 'value',
  'go:unicode/utf8': 'value',
  'go:strings': 'value',
  'go:path': 'value',
  ReplyHost: 'owned-HTTP',
  FileHost: 'startup-files', SqlHost: 'request-SQL', HttpHost: 'request-HTTP'
}
for (const name of readdirSync(library, {recursive: true})) {
  if (!name.endsWith('.wvl')) continue
  const s = file(resolve(library, name))
  const decls = [...s.matchAll(/^\s*foreign\s+(\w+)\s+"([^"]+)"\s*\{((?:[^{}]|\{[^{}]*\})*)\}/gm)]
  if (decls.length !== [...s.matchAll(/^\s*foreign\b/gm)].length)
    throw Error('Unclassified foreign syntax in ' + name)
  for (const [, mod, provider, body] of decls) {
    const group = groups[provider === 'wavelet-node/host.mjs' ? mod : provider]
    if (!group) throw Error('Unclassified foreign provider ' + provider)
    const items = [...body.matchAll(/\bfn\s+(\w+)\s*\(([^)]*)\)\s*->\s*(\w+)(?:\s+needs\s*\{\s*(\w+)\s*\})?/g)]
    if (!items.length || items.length !== [...body.matchAll(/\bfn\b/g)].length)
      throw Error('Unclassified signatures in ' + mod)
    if (items.filter(item => item[4]).length !== [...body.matchAll(/\bneeds\b/g)].length)
      throw Error('Unclassified foreign effects in ' + mod)
    for (const [, member, args, ret, effect] of items) {
      const identity = mod + '.' + member
      if (declarations.has(identity)) throw Error('Duplicate foreign member ' + identity)
      declarations.add(identity)
      add(provider, group, identity, '(' + args.replace(/\s/g, '') + ') -> ' + ret
        + (effect ? ' needs { ' + effect + ' }' : ''))
    }
  }
}
const browser = file(root + '/compiler/browser/profile.rs.wvl')
const standard = browser.split('fn standard() -> Profile')[1]
const entries = standard.matchAll(/\b(register|primitive)\(\s*\w+,\s*"([^"]+)",\s*([^;]+)\);/g)
let count = 0
for (const [, kind, member, signature] of entries) {
  const sig = signature.replace(/\s/g, '')
  const effect = kind === 'register' ? 'host' : sig.endsWith(',state') ? 'State' : null
  if (!effect) throw Error('Unclassified browser effect on ' + member)
  add('browser', effect, member, sig)
  count++
}
if (count !== [...standard.matchAll(/\b(register|primitive)\s*\(/g)].length)
  throw Error('Unclassified browser registration')
const ffi = file(root + '/compiler/browser/foreign.rs.wvl')
for (const [, scheme] of ffi.matchAll(/begins\(pkg,\s*"([a-z]+:)"\)/g))
  add('foreign', 'ambient', scheme)
for (const [name, body] of [
  ['compiler', source], ['node-service', file(library + '/node/host.rs.wvl')],
  ['node-site', file(library + '/node/site.mjs')],
  ['node-launch', file(library + '/node/launch.mjs')],
]) {
  const imports = new Set([...body.matchAll(/['"]node:([\w/-]+)/g)].map(m => m[1]))
  for (const key of imports) add(name, 'node-module', key)
}
console.log([...new Set(rows)].sort().join('\n'))
