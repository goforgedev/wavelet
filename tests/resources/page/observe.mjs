import {readFileSync, writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'

const path = process.argv[2]
const html = readFileSync(path,'utf8')
const src = html.match(/data:text\/javascript;base64,([^"]+)/)[1]
const program = Buffer.from(src,'base64').toString()
const mark = "if(document.readyState==='loading')"
assert.equal(program.split(mark).length,2)

// Each trial runs a fresh copy of the real generated page. Intercept entry
// returns only after the compiled program has acquired its resources.
function probe(mode) {
  const ensure = (ok, label) => {
    if (!ok) throw Error(mode+' failed '+label)
  }
  const fault = Error('test event')
  let count = 0, caught
  const main = M['PageLifecycle.main'], event = M['PageLifecycle.event']
  const cleanups = []
  $dispose(()=>cleanups.push(1))
  $dispose(()=>{
    cleanups.push(2)
    if (mode==='both') throw Error('cleanup')
  })
  const boot = () => {
    ensure(main(), 'setup')
    if (mode==='throw' || mode==='both') throw fault
    return mode!=='decline'
  }
  const handler = (...xs) => {
    count++
    if (mode==='event') throw fault
    return event(...xs)
  }
  function check() {
    const hide = persisted =>
      window.dispatchEvent(new PageTransitionEvent('pagehide',{persisted}))
    const click = () => document.querySelector('#app').click()
    try {
      $boot()
      if (mode==='event') route('click','app',0,0,'')
      if (mode==='leave') {
        hide(true)
        ensure(!$closed && !cleanups.length,'persisted page')
        click()
        ensure(count===1,'live listener')
        hide(false)
      }
    } catch (err) { caught = err }
    if (mode==='leave') ensure(!caught,'unexpected error')
    else if (mode==='decline') ensure(caught?.message.includes('failed to start'),'false result')
    else if (mode==='both') {
      ensure(caught instanceof AggregateError && caught.errors[0]===fault &&
        caught.errors[1].errors[0].message==='cleanup','lost primary or cleanup failure')
    } else ensure(caught===fault,'fault identity')
    ensure($closed,'scope left open')
    ensure(cleanups.join(',')==='2,1','cleanup order')
    hide(false)
    ensure(cleanups.length===2,'repeated disposal')
    ensure(M['PackedHost.packSize'](1n,true)===-1n,'writer')
    ensure(M['PackedHost.packOpen'](0n,1n)===0n,'reacquire writer')
    ensure(!M['DOMHost.domExists'](1n),'retained DOM node')
    ensure(!M['DOMHost.domOff'](2n) && !M['DOMHost.domOff'](3n),'listener or frame')
    ensure(M['AssetHost.assetCurrent']('probe')===0n,'retained asset')
    const before = count
    click()
    ensure(route('late','',0,0,'')===false && before===count,'late event')
    return () => ensure(count===before,'queued callback')
  }
  return {boot,handler,check}
}

const body=program.split(mark)[0].replace(/^export \{.*$/gm,'')
  .replace('const $public_main=M["PageLifecycle.main"];',
    'const $public_main=()=>hooks.boot();')
  .replace('const $public_event=M["PageLifecycle.event"];',
    'const $public_event=(...args)=>hooks.handler(...args);')
const code=`function trial(mode) {
${body}
const hooks=(${probe})(mode)
return hooks.check()
}
const late=['throw','decline','leave','event','both'].map(trial)
requestAnimationFrame(()=>requestAnimationFrame(()=>{
  late.forEach(check=>check())
  document.body.textContent='Page lifetimes passed.'
}))`
// Use a script-local wrapper so observations can see private host tables.
writeFileSync(path,html.replace(src,Buffer.from(code).toString('base64')))
