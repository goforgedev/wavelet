import assert from 'node:assert/strict'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {createInterface} from 'node:readline'
import {pathToFileURL} from 'node:url'

const [host, service] = process.argv.slice(2)
const detached = await import(pathToFileURL(host))
assert.equal(detached.claimReply(), 0n)
assert.equal(detached.settleReply(1n, 200n, '', 'true'), false)
const child = spawn(process.execPath, [host, service, '--port', '0'],
  {stdio: ['ignore', 'pipe', 'inherit']})
const closed = once(child, 'close')
const lines = createInterface({input: child.stdout})
const limit = setTimeout(() => child.kill(), 30000)
try {
  const {value:url} = await lines[Symbol.asyncIterator]().next()
  assert.match(url, /^http:\/\/127\.0\.0\.1:\d+$/)
  async function check(path, code, body, allow = null, method = 'GET') {
    const r = await fetch(url + path, {method, signal: AbortSignal.timeout(5000)})
    assert.deepEqual([r.status, r.headers.get('allow'), await r.text()],
      [code, allow, body], path)
  }
  await check('/', 201, 'true')
  await check('/direct', 202, 'true')
  await check('/legacy', 203, 'true')
  await check('/mixed', 405, '{"result":false}', 'GET, HEAD')
  await check('/mixed', 405, '', 'GET, HEAD', 'HEAD')
  await check('/cancel', 503, '{"error":"cancelled"}')
  const methods = Array.from({length:16}, (_, i) =>
    String.fromCharCode(65+i).repeat(i < 2 ? 31 : 30)).join(', ')
  assert.equal(methods.length, 512)
  await check('/limit/' + encodeURIComponent(methods), 405, 'true', methods)
  await check('/limit/' + encodeURIComponent(methods + 'Z'), 503, '{"error":"cancelled"}')
  for (const path of ['/unsupported', '/empty'])
    await check(path, 503, '{"error":"cancelled"}')
  for (const reason of ['inject', 'change', 'abandon', 'bad-allow', 'bad-status', 'bad-json']) {
    await check('/' + reason, 500, '{"error":"invalid service response"}')
    await check('/direct', 202, 'true')
  }
  await Promise.all(Array.from({length: 16}, (_, i) => i % 2
    ? check('/direct', 202, 'true') : check('/mixed', 405, '{"result":false}', 'GET, HEAD')))
} finally {
  clearTimeout(limit)
  lines.close()
  child.kill()
  assert.deepEqual(await closed, [0, null])
}
console.log('HTTP ownership passed 38 loopback requests, including error recovery')
