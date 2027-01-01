import assert from 'node:assert/strict'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {join} from 'node:path'
import {createInterface} from 'node:readline'
import {DatabaseSync} from 'node:sqlite'

const [dir,host,service]=process.argv.slice(2)
const input=join(dir,'data.sqlite')
const db=new DatabaseSync(input)
try {
  db.exec("CREATE TABLE entries(name TEXT,value TEXT); INSERT INTO entries VALUES('A B+文','reader 🐢')")
} finally {
  db.close()
}
const child=spawn(process.execPath,[host,service,'--db','demo='+input,'--port','0'],
  {stdio:['ignore','pipe','inherit']})
const closed=once(child,'close')
const lines=createInterface({input:child.stdout})
const timeout=setTimeout(()=>child.kill(),30000)
try {
  const {value:url}=await lines[Symbol.asyncIterator]().next()
  assert.match(url,/^http:\/\/127\.0\.0\.1:\d+$/)
  async function check(path,status,expected) {
    const res=await fetch(url+path,{signal:AbortSignal.timeout(5000)})
    assert.equal(res.status,status,path)
    assert.deepEqual(await res.json(),expected,path)
  }
  // The first successful select binds handle 1. A callback contract failure
  // traps before release. The next request must begin with an empty registry.
  for (let i=0;i<2;i++) {
    await check('/trap',500,{error:'invalid service response'})
    await check('/',200,true)
    await check('/denied',200,true)
  }
} finally {
  lines.close()
  child.kill()
  clearTimeout(timeout)
  assert.deepEqual(await closed,[0,null])
}
console.log('SQL ownership passed live reads, discard, quota recovery and callback traps.')
