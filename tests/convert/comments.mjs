// Verify comment anchors independently of the converter's own text check.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {mkdirSync, readFileSync, writeFileSync} from 'node:fs'
import {join} from 'node:path'

const [wvl, tmp] = process.argv.slice(2)
const run = (...args) => execFileSync(wvl, args, {encoding:'utf8'})
const input = join(tmp, 'wallet.rs.wvl')
const note = 'π 🌊 contracts // # ; -- '.repeat(12) + 'end'
const text = '// # ; -- still a string'
const source = `// Wallet reference
module Wallet
// Public API
export
    // Credits
    total,
    // Entry point
    main
// Amount type
struct Credit
{
    // Quantity
    value: Int
}
/// Total documentation
fn total(x: Credit) -> Int
{
    // ${note}
    Credit_value(x) // Value read
}
// Read the label
fn label() -> Text { "${text}" }
/// Main documentation
fn main() -> Int
{
    if label() == "${text}" { total(Credit(42)) } else { 0 }
}
// Last note
`
mkdirSync(tmp)
writeFileSync(input, '\ufeff' + source.replaceAll('\n','\r\n'))
const prior = readFileSync(input)
for (const d of ['rs','ml','py','ex','law','lisp','logo']) {
  const target = join(tmp, d)
  const file = join(target, 'wallet.' + d + '.wvl')
  run('convert', input, '--to', d, '-o', target)
  const before = readFileSync(file, 'utf8')
  assert.ok(before.startsWith('\ufeff'))
  assert.ok(!/(?<!\r)\n/.test(before))
  for (const line of before.split('\r\n')) assert.ok([...line].length <= 80, line)
  run('format', '--check', file)
  assert.equal(run('run', file).trim(), '42')
  assert.equal(readFileSync(file, 'utf8'), before)
  const back = join(tmp, 'back-' + d)
  run('convert', file, '--to', 'rs', '-o', back)
  const result = readFileSync(join(back,'wallet.rs.wvl'), 'utf8')
  assert.equal(result, readFileSync(join(tmp, 'rs', 'wallet.rs.wvl'), 'utf8'))
  const logical = result.replaceAll('\\\r\n|','').replaceAll('\r\n','\n')
  let offset = 0
  for (const snippet of ['// Wallet reference','module Wallet','// Public API',
    'export','// Credits\n    total,','// Entry point\n    main','// Amount type',
    'struct Credit','// Quantity','value: Int','/// Total documentation',
    '// ' + note,'// Value read','fn total','// Read the label','fn label',
    '"' + text + '"','/// Main documentation','fn main','// Last note']) {
    const index = logical.indexOf(snippet, offset)
    assert.ok(index >= 0, d + ' missing or misplaced ' + snippet)
    offset = index + snippet.length
  }
  assert.deepEqual(readFileSync(input), prior)
}
console.log('Comment anchors, CRLF, 80 columns and idempotence passed.')
