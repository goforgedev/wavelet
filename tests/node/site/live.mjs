import assert from 'node:assert/strict'
import { request } from 'node:http'
import { Readable } from 'node:stream'
import { setTimeout as delay } from 'node:timers/promises'
import { pathToFileURL } from 'node:url'
const urlOfApp = process.argv[2] ? pathToFileURL(process.argv[2]) :
  new URL('../../../lessons/explore/build/app.mjs', import.meta.url)
const app = await import(urlOfApp)
const { listen } = await import(new URL('site.mjs',urlOfApp))

let opened = 0, produced = 0, stopped = 0
const block = Buffer.alloc(65536, 0x96)
const bytes = Buffer.from([0, 0xff, 0x80, 0x26, 0x0a])
const grants = new Map([
  ['site/index.html',bytes],
  ['site/turtle.html',signal => {
    opened++
    return Readable.from((async function * () {
      try {
        while (!signal.aborted && produced < 1000) {
          produced++
          yield block
        }
      } finally { stopped++ }
    })(), {objectMode:false})
  }],
  ['site/logo.mjs',() => Readable.from([block, bytes])]
])

async function until(test) {
  for (let n=0;n<200;n++) {
    if (test()) return
    await delay(10)
  }
  assert.fail('Resource did not settle')
}

async function pause(url) {
  return new Promise((resolve, reject) => {
    const req = request(url + 'logo', res => {
      res.on('error',()=>{})
      res.pause()
      resolve(res)
    })
    req.on('error',reject)
    req.end()
  })
}

const server = await listen(app, 0, grants)
const {url} = server
assert.equal(server.launch,'disabled')
const port = Number(new URL(url).port)
try {
  const head = await fetch(url+'logo',{method:'HEAD'})
  assert.equal(head.status,200)
  assert.equal(opened,0)
  assert.equal((await fetch(url+'contention')).status,500)
  const body = async path => Buffer.from(await (await fetch(url+path)).arrayBuffer())
  assert.deepEqual(await body(''),bytes)
  assert.deepEqual(await body('logo.mjs'),Buffer.concat([block,bytes]))
  const paused = await pause(url)
  await delay(100)
  assert.ok(produced > 0 && produced < 1000,'backpressure required')
  assert.equal(server.pending(),1)
  assert.deepEqual(await body(''),bytes)
  paused.destroy()
  await until(() => stopped===1 && server.pending()===0)
  assert.deepEqual(await body(''),bytes)
  produced=0
  const second = await pause(url)
  await server.close()
  await until(() => stopped===2 && server.pending()===0)
  second.destroy()
  await assert.rejects(server.close(),/already closed/)
  const bad = {...app, receipt:() => -1n}
  const retry = await listen(bad, port, grants)
  try {
    const response = await fetch(retry.url)
    assert.equal(response.status,500)
  } finally { await retry.close() }
  console.log('Bytes, HEAD, backpressure, stale receipt, disconnect, shutdown and rebind passed')
} finally {
  await server.close().catch(()=>{})
}
