import assert from 'node:assert/strict'
import {spawn,spawnSync} from 'node:child_process'
import {once} from 'node:events'
import {mkdirSync,readdirSync,readFileSync,writeFileSync} from 'node:fs'
import {join} from 'node:path'
import {createInterface} from 'node:readline'
import {DatabaseSync} from 'node:sqlite'
import {pathToFileURL} from 'node:url'
import {zstdCompressSync} from 'node:zlib'

const [dir,host,service]=process.argv.slice(2)
const tmp=join(dir,'requests')
mkdirSync(tmp)
const env={...process.env,TMPDIR:tmp,TMP:tmp,TEMP:tmp}
const dbPath=join(dir,'input.sqlite')
const db=new DatabaseSync(dbPath)
db.exec("CREATE TABLE entries(name TEXT,value TEXT); INSERT INTO entries VALUES('A B+文','reader 🐢')")
db.close()
const compressed=dbPath+'.zst'
writeFileSync(compressed,zstdCompressSync(readFileSync(dbPath)))
const text=join(dir,'title')
writeFileSync(text,'reader 🐢')
const assets=['--db','demo='+compressed,'--resource','expected='+text]
const disabled=await import(pathToFileURL(host))
assert.equal(disabled.resource('expected'),'')
assert.equal(disabled.replyStatus(201n),false)
assert.equal(disabled.replyAllow('GET'),false)
assert.equal(disabled.rawPath(),'')
assert.equal(disabled.acceptHeader('no-request'),'no-request')
assert.equal(disabled.selectRows('SELECT 1','',''),0n)

function refuse(reason,...args) {
  const cmd=spawnSync(process.execPath,[host,service,...args,'--request','GET','/after'],
    {env,encoding:'utf8',timeout:15000})
  assert.equal(cmd.status,1)
  assert.match(cmd.stderr,reason)
  assert.deepEqual(readdirSync(tmp),[])
}
refuse(/duplicate resource/,...assets,'--resource','expected='+text)
refuse(/duplicate database/,...assets,'--db','DEMO='+compressed)
const invalid=join(dir,'broken.zst')
writeFileSync(invalid,zstdCompressSync(Buffer.from('not sqlite')))
refuse(/not a database/,'--db','demo='+invalid)
const child=spawn(process.execPath,[host,service,...assets,'--port','0'],
  {stdio:['ignore','pipe','inherit'],env})
const closed=once(child,'close')
const lines=createInterface({input:child.stdout})
const timeout=setTimeout(()=>child.kill(),30000)
try {
  const {value:url}=await lines[Symbol.asyncIterator]().next()
  assert.match(url,/^http:\/\/127\.0\.0\.1:\d+$/)
  assert.equal(readdirSync(tmp).filter(x=>x.startsWith('wavelet-sql-')).length,1)
  async function check(path,status,value,allow=null,vary=null) {
    const res=await fetch(url+path,{headers:{accept:'application/json'},signal:AbortSignal.timeout(5000)})
    assert.equal(res.status,status,path)
    assert.equal(res.headers.get('allow'),allow)
    assert.equal(res.headers.get('vary'),vary)
    assert.deepEqual(await res.json(),value)
  }
  await check('/%72ead?name=A+B%2B%E6%96%87',201,true,'GET','Accept')
  await check('/after',200,true)
  await check('/broken',500,{error:'invalid service response'})
  await check('/after',200,true)
  await Promise.all(Array.from({length:8},()=>check('/after',200,true)))
} finally {
  lines.close()
  child.kill()
  clearTimeout(timeout)
  const [status,signal]=await closed
  assert.deepEqual([status,signal],[0,null])
}
assert.deepEqual(readdirSync(tmp),[])
console.log('All 11 Node service members exercised. Quotas, release, stale handles, 500 recovery, shutdown and startup failure passed.')
