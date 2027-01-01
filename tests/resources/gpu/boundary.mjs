import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'

function observe() {
  function check(b,label) {if(!b)throw Error(label)}
  const open = name => M['GLHost.openGL'](name,false,false)
  const claim = name => M['GLHost.claimGL'](name,false,false)
  const close = id => M['GLHost.closeGL'](id)
  const lost = id => M['GLHost.isLost'](id)
  const shader = id => M['GLHost.compileGL'](id,35633n,'void main(){gl_Position=vec4(0.0);}')
  const canvas = id => {
    const c=document.createElement('canvas')
    c.id=id
    document.body.appendChild(c)
    return c
  }
  const a=canvas('first'), b=canvas('second')
  const x=open(a.id), y=open(a.id)
  check(x && y && x!==y && !claim(a.id),'legacy sharing')
  check(close(x) && !close(x) && !claim(a.id),'other holder')
  check(close(y),'last holder')
  const first=claim(a.id)
  a.id='changed'
  check(first && !open(a.id) && !claim(a.id),'renaming bypassed exclusion')
  const second=claim(b.id)
  check(second && !lost(first) && !lost(second),'independent canvas')
  // Use real Chrome objects. One failing deletion must not prevent either
  // the remaining child or the second context from being cleaned up.
  let deletes=0, error
  const driver=WebGL2RenderingContext.prototype
  const original=driver.deleteShader
  try {
    driver.deleteShader=function(obj){
      original.call(this,obj)
      if(++deletes===1)throw Error('injected driver error')
    }
    shader(first)
    shader(first)
    shader(second)
    try { $close() } catch(e) { error=e }
  } finally { driver.deleteShader=original }
  check(deletes===3 && error instanceof AggregateError,'interrupted cleanup')
  check(lost(first) && lost(second) && !close(first) && !close(second),'stale handle')
  check(!claim(a.id) && !open(b.id),'late acquisition')
  document.body.textContent='GPU cleanup passed.'
}

const path=process.argv[2]
const html=readFileSync(path,'utf8')
const src=html.match(/data:text\/javascript;base64,([^"]+)/)[1]
const program=Buffer.from(src,'base64').toString()
const marker='function $boot(){'
assert.equal(program.split(marker).length,2)
const test=program.replace(marker,()=>marker+'return ('+observe+')();')
writeFileSync(path,html.replace(src,Buffer.from(test).toString('base64')))
