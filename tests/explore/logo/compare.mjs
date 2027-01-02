// The installed pilot stays read-only. Compare both evaluators and saved
// golden actions with an independent Wavelet parse of the original source.
import {readFileSync, readdirSync} from 'node:fs'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'

const W = await import(pathToFileURL(process.argv[2]))
const read = file => readFileSync(file,'utf8')
const page = read('lessons/explore/site/turtle.html')
const start = page.indexOf('const library=')
const end = page.indexOf('const lessons = [',start)
assert(start > 0 && end > start)
const source = page.slice(start,end) + '\nexport {Turtle}'
const {Turtle} = await import('data:text/javascript;base64,' +
  Buffer.from(source).toString('base64'))
const g = W.grammar()
let programs = 0, actions = 0, segments = 0, pens = 0
const units = n => Math.round(n * 1e6) || 0
function compare(input, seed, tag, golden) {
  const expected = Turtle.trace(input, 'js', seed)
  assert.deepEqual(Turtle.trace(input, 'wasm', seed), expected, tag)
  const out = W.execute(g, input, BigInt(seed), 80000n)
  assert.equal(W.error(out), '', tag + ' ' + W.error(out))
  const actual = Array.from({length:Number(W.length(out))}, (_, i) => {
    const e = W.event(out, BigInt(i))
    const a = Number(W.start(e)), b = Number(W.endOffset(e))
    assert(a >= 0 && a < b && b <= input.length)
    assert.equal(input.slice(0, a).split('\n').length, Number(W.row(e)))
    return {op:W.op(e),id:Number(W.id(e)),v:W.value(e),line:Number(W.row(e))}
  })
  assert.deepEqual(actual, expected, tag)
  if (golden) assert.deepEqual(
    actual.map(e => [e.op,e.id,units(e.v)]),golden.actions,tag)
  const drawing = W.render(out)
  const lines = Array.from({length:Number(W.lines(drawing))}, (_, i) => {
    const s = W.segment(drawing, BigInt(i))
    return [units(W.sx(s)), units(W.sy(s)), units(W.ax(s)), units(W.ay(s)),
      W.color(s), W.weight(s)]
  })
  const turtles = []
  for (let i=1n; i<=8n; i++) {
    if (!W.hasPen(drawing,i)) continue
    const p = W.pen(drawing,i)
    turtles.push([Number(i),units(W.px(p)),units(W.py(p)),units(W.heading(p)),
      W.down(p),Number(W.ink(p)),W.width(p)])
  }
  const state = Turtle.scene(expected,0,3)
  assert.deepEqual(lines, state.segments.map(s =>
    [units(s.x),units(s.y),units(s.a),units(s.b),s.color,s.width]),tag)
  assert.deepEqual(turtles, Object.entries(state.pens).map(([i,p]) =>
    [+i,units(p.x),units(p.y),units(p.heading),p.down,p.ink,p.width]),tag)
  if (golden) {
    assert.deepEqual(lines,golden.lines,tag)
    assert.deepEqual(turtles,golden.turtles,tag)
  }
  segments += lines.length
  pens += turtles.length
  programs++
  actions += actual.length
}
for (const name of readdirSync('lessons/examples')) {
  if (!name.endsWith('.logo.wvl')) continue
  const slug = name.slice(0,-9)
  const f = JSON.parse(read('lessons/explore/fixtures/'+slug+'.json'))
  compare(read('lessons/examples/'+name), 1, name)
  for (const {seed,wrong,right} of f.pairs) {
    compare(f.draft,seed,slug+' draft '+seed,wrong)
    compare(f.answer,seed,slug+' answer '+seed,right)
  }
}
console.log({programs,actions,segments,pens})
assert.equal(programs,42)
assert.equal(actions,8921)
assert.equal(segments,4002)
assert.equal(pens,48)

for (const s of [
  'FORWARD 100 ; this is a comment\nBACK 40 RIGHT 90 LEFT 90',
  'PENUP FORWARD 30 PENDOWN',
  'Colour blue width 4 fd 8 home lt 45 bk 7 rt 25 clear fd 33',
  'to Hop :Size\n  forward :size\nend\nHOP 70',
  'repeat 4 [ forward 80 right 90 ]',
  'fd (-7 % 3) rt (8 % -3)',
  'if 1 <= 2 [color black] if 3 >= 2 [color red]',
  'turtle 8 colour green width 2.5 fd 0.3 home',
  'repeat 2 [ repeat 3 [fd repcount] rt repcount ]',
  'repeat 3 [fd random 25 + random 12 rt random 360]',
  'together [turtle 3 fd 2] [together [turtle 4 lt 10] [turtle 5 bk 1]] fd 1',
]) compare(s,5,s)

const run = (s,budget=80000n) => W.execute(g,s,1n,budget)
const refusals = [
  ['forward 1 / 0','division by zero'],
  ['repeat 10001 [fd 2]','invalid repeat count'],
  ['forward random 1.2','invalid random range'],
  ['fd :bad','unknown input'],
  ['turtle 9','invalid turtle'],
  ['width 21','invalid width'],
  ['color purple','invalid color'],
  ['mystery 1','unknown word'],
  ['to go :x go :x end go 1','recursion limit'],
  ['fd ' + '1'.repeat(2048),'source exceeds'],
  ['repeat 10000 [repeat 10000 [home]]','event limit'],
  ['repeat 10000 [repeat 10000 [if 0 [fd 1]]]','step limit'],
]
const home = read('lessons/examples/home.logo.wvl')
refusals.push([home.replace('polygon 7','polygon 2'),'polygon needs'])
refusals.push([home.replace('360','359'),'unsupported polygon contract'])
for (const [s,msg] of refusals) {
  const error = W.error(run(s))
  assert(error.includes(msg),s.slice(0,40)+' expected '+msg+' got '+error)
}
const fail = run('fd 4\nrepeat 3 [fd 1')
assert(W.error(fail))
assert.equal(W.length(fail),0n)
const invalid = run('FD 4 ; ok\n  mystery 2')
assert.equal(W.at(invalid),12n)
assert.equal(W.length(invalid),1n)
assert.equal(W.error(run('fd 1',0n)),'step limit')
const long = run('repeat 10000 [fd 1]')
assert.equal(W.error(long),'')
assert.equal(W.lines(W.render(long)),10000n)
let polls = 0
const cancel = W.executeUntil(g,'repeat 10000 [fd 1]',1n,80000n, fuel => {
  polls++
  return fuel === 79900n
})
assert.equal(W.error(cancel),'cancelled')
assert.equal(polls,101)
assert(W.length(cancel)>0n && W.length(cancel)<10000n)
console.log('Guide, spans, contract mutations, bounds and cancellation passed')
