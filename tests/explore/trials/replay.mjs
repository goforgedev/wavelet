// Independent oracle over the checked-in traces. Do not run a replacement
// Logo interpreter or use Course.matches to compute expected verdicts.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import assert from 'node:assert/strict'

const [compiled, fixtures] = process.argv.slice(2)
const C = await import(pathToFileURL(compiled))
const fields = t => [
  C.Trial_status(t), C.Trial_seed(t), C.Trial_total(t), C.Trial_step(t)
]
const action = ([op = '', id = 0, value = 0] = []) =>
  [op, BigInt(id), BigInt(value)]
const send = (t,a,b) =>
  C.observe(t,!!a,!!b,...action(a),...action(b))
const stop = ['stop',1,0]
let calls = 0
let late = 0
let runs = 0

function replay(slug, pairs, rejectedSeed) {
  let trial = C.startTrial(slug)
  let status = 'checking'
  const total = BigInt(pairs.length)
  for (const [index, pair] of pairs.entries()) {
    const seed = BigInt(index+1)
    assert.equal(pair.seed,index+1)
    const expected = pair.right.actions
    const actual = index === rejectedSeed ? pair.wrong.actions : expected
    assert.ok(expected.length > 0)
    runs++
    for (let i=0; i<=Math.max(actual.length,expected.length); i++) {
      assert.deepEqual(fields(trial),['checking',seed,total,BigInt(i)],slug)
      const a = actual[i]
      const b = expected[i]
      trial = send(trial,a,b)
      calls++
      if (!a && !b) {
        if (seed < total) break
        status = 'passed'
      } else if (!a) status = 'short'
      else if (!b) status = 'long'
      else if (a.some((value,j) => value !== b[j])) status = 'different'
      if (status !== 'checking') {
        const state = [status,seed,total,BigInt(i)]
        assert.deepEqual(fields(trial),state,slug)
        for (const [x,y] of [[stop,stop],[stop],[undefined,stop],[]]) {
          trial = send(trial,x,y)
          assert.deepEqual(fields(trial),state,slug)
          late++
        }
        break
      }
    }
    if (status !== 'checking') break
  }
  if (rejectedSeed < 0) assert.equal(status,'passed',slug)
  else {
    assert.ok(['short','long','different'].includes(status),slug)
    assert.equal(C.Trial_seed(trial),BigInt(rejectedSeed+1))
  }
}

const lessons = new Set()
assert.equal(C.count(),12n)
for (let i=0n; i<C.count(); i++) {
  const slug = C.Card_slug(C.lesson(i))
  assert.ok(!lessons.has(slug))
  lessons.add(slug)
  const data = JSON.parse(readFileSync(join(fixtures,slug+'.json'),'utf8'))
  assert.equal(data.slug,slug)
  const card = C.lesson(i)
  assert.equal(C.starter(card),data.draft,slug)
  assert.equal(C.solution(card),data.answer,slug)
  assert.equal(C.example(card).trim(),
    readFileSync(join(fixtures,'../../examples',slug+'.logo.wvl'),'utf8').trim())
  const span = i === 0n ? 5n : 3n
  const options = new Set()
  for (let j=0n; j<span; j++) {
    const prompt = C.idea(card,j)
    const text = C.Prompt_lead(prompt)
    assert.ok(text.length > 0)
    assert.deepEqual(C.idea(card,j+span),prompt)
    options.add(text)
  }
  assert.equal(BigInt(options.size),span)
  if (i === 0n) assert.equal(C.StepCard_code(C.walkthrough(5n)),C.example(card))
  assert.equal(data.pairs.length,slug === 'wander' ? 4 : 1)
  replay(slug,data.pairs,-1)
  for (const index of data.pairs.keys()) replay(slug,data.pairs,index)
}
console.log(lessons.size,'lessons,',runs,'seed runs,',calls,'observations,',
  late,'late observations passed')
