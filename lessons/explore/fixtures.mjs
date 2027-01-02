// Canonical coordinates use millionths to match the action comparator.
// Recording is explicit. Normal tests never update the expected output.
import { readFileSync, writeFileSync } from 'node:fs'
import assert from 'node:assert/strict'
import * as C from './build/course.mjs'
const page = readFileSync(new URL('site/turtle.html',import.meta.url),'utf8')
const start = page.indexOf('const library=')
const end = page.indexOf('const lessons = [',start)
assert(start > 0 && end > start)
const source = page.slice(start,end) + '\nexport {library,Turtle}'
const {library,Turtle} = await import('data:text/javascript;base64,' +
  Buffer.from(source).toString('base64'))
const units = n => Math.round(n * 1e6) || 0
function render(program, seed, engine) {
  const events = Turtle.trace(program, engine, seed)
  const state = Turtle.scene(events,0,3)
  return {
    actions:events.map(({op,id,v}) => [op,id,units(v)]),
    lines:state.segments.map(({x,y,a,b,color,width}) =>
      [units(x),units(y),units(a),units(b),color,width]),
    turtles:Object.entries(state.pens).map(([id,p]) =>
      [+id, units(p.x),units(p.y),units(p.heading),p.down,p.ink,p.width])
  }
}
const record = process.argv[2] === '--record'
const storage = {}
for (let i=0n; i<C.count(); i++) {
  const card = C.lesson(i), slug = C.Card_slug(card)
  const draft = i === 0n ? C.Card_old(card) : library[slug]
  const answer = draft.replace(C.Card_old(card),C.Card_replacement(card))
  const file = new URL('fixtures/'+slug+'.json',import.meta.url)
  const pairs = []
  for (const seed of slug === 'wander' ? [1,2,3,4] : [1]) {
    const check = program => {
      const scene = render(program, seed,'js')
      assert.deepEqual(render(program, seed,'wasm'),scene,slug)
      return scene
    }
    const wrong = check(draft), right = check(answer)
    assert.notDeepEqual(wrong.actions, right.actions)
    pairs.push({seed,wrong,right})
  }
  const result = {slug,draft,answer,pairs}
  if (record) writeFileSync(file, JSON.stringify(result)+'\n')
  assert.deepEqual(result, JSON.parse(readFileSync(file)),slug)
  storage['explore.draft.'+slug] = JSON.stringify({
    code:answer,lesson:Number(i),ink:0,width:3
  })
  storage['explore.done.'+slug] = 'yes'
}
const saved = new URL('fixtures/progress.json',import.meta.url)
if (record) writeFileSync(saved,JSON.stringify(storage,null,2)+'\n')
assert.deepEqual(storage,JSON.parse(readFileSync(saved)))
console.log('Drafts, solutions, actions, pen paths, final turtles and legacy keys matched')
