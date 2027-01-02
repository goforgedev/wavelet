import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import * as C from './build/course.mjs'

// Use the same Logo implementations as the static playground.
const page = readFileSync(new URL('./site/turtle.html',import.meta.url),'utf8')
const start = page.indexOf('const library=')
const end = page.indexOf('const lessons = [',start)
assert(start > 0 && end > start)
const code = page.slice(start,end) + '\nexport {library,Turtle}'
const engine = 'data:text/javascript;base64,' + Buffer.from(code).toString('base64')
const {library,Turtle} = await import(engine)
const fields = e => [e.op,BigInt(e.id), BigInt(Math.round(e.v * 1e6))]
const same = (a,b) => a.length === b.length &&
  a.every((e,i) => C.matches(...fields(e), ...fields(b[i])))

test('all 12 starting drafts differ from the goals in both engines',()=>{
  assert.equal(C.count(),12n)
  for(let i=0n;i<C.count();i++){
    const card = C.lesson(i)
    const slug = C.Card_slug(card)
    const draft = i === 0n ? C.Card_old(card) : library[slug]
    const answer = draft.replace(C.Card_old(card),C.Card_replacement(card))
    for (const seed of [1,2,3,4]) {
      const a = Turtle.trace(answer,'wasm',seed)
      const b = Turtle.trace(answer,'js',seed)
      assert(a.length > 0)
      assert(same(a,b),slug)
      for(const target of ['wasm','js']){
        assert(!same(Turtle.trace(draft,target,seed),a),slug)
      }
    }
  }
  const manual = 'forward 80 right 90 '.repeat(4)
  assert(same(Turtle.trace(manual),Turtle.trace(C.Card_replacement(C.lesson(0n)))))
})

test('serve the three pages and two modules on loopback only',async t=>{
  const server = spawn(process.execPath,['build/site_entry.mjs','--serve','--port','0'])
  t.after(()=>server.kill())
  const [line] = await once(server.stdout,'data')
  const url = line.toString().trim()
  assert.match(url,/^http:\/\/127\.0\.0\.1:\d+\/$/)
  for(const path of ['','logo?lesson=star','course.mjs','logo.mjs','contention']){
    const res = await fetch(url+path)
    assert.equal(res.status,200)
    assert((await res.text()).length > 100)
  }
  assert.equal((await fetch(url+'package.json')).status,404)
  assert.equal((await fetch(url,{method:'POST'})).status,405)
})

test('Wavelet keeps failures terminal and checks all required seeds',()=>{
  const values = e => e ? fields(e) : ['',0n,0n]
  function verdict(slug, attempt) {
    let t = C.startTrial(slug)
    const seen = []
    const {answer} = JSON.parse(readFileSync(
      new URL('fixtures/'+slug+'.json',import.meta.url)))
    while (C.Trial_status(t) === 'checking') {
      const seed = Number(C.Trial_seed(t))
      assert.equal(seed, seen.length+1)
      assert(seed <= 4)
      seen.push(seed)
      const b = Turtle.trace(answer, 'js',seed)
      const a = attempt(structuredClone(b),seed)
      for(let i=0; i<=Math.max(a.length,b.length); i++) {
        assert.equal(C.Trial_step(t),BigInt(i))
        t = C.observe(t,!!a[i],!!b[i],...values(a[i]),...values(b[i]))
        if(C.Trial_status(t)!=='checking')break
      }
    }
    const status = C.Trial_status(t)
    assert.equal(C.Trial_status(C.observe(t,false,false,'',0n,0n,'',0n,0n)),status)
    return [status,seen.length]
  }
  assert.deepEqual(verdict('flower',()=>Turtle.trace(
    'forward 80 right 90 '.repeat(4))),['passed',1])
  assert.deepEqual(verdict('flower',a=>a.slice(1)),['different',1])
  assert.deepEqual(verdict('flower',a=>a.slice(0,-1)),['short',1])
  assert.deepEqual(verdict('flower',a=>a.concat(a[0])),['long',1])
  assert.deepEqual(verdict('flower',a=>[a[1],a[0],...a.slice(2)]),['different',1])
  assert.deepEqual(verdict('orchestra',a=>{a[0].id++;return a}),['different',1])
  assert.deepEqual(verdict('wander',a=>a),['passed',4])
  assert.deepEqual(verdict('wander',(a,n)=>n===4?[]:a),['short',4])
})
