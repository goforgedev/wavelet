import assert from 'node:assert/strict'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import {request} from 'node:http'
import {createInterface} from 'node:readline'

const [, , host, service] = process.argv
const server = spawn(process.execPath, [host, service, '--port', '0'],
  {stdio: ['ignore', 'pipe', 'inherit']})
const lines = createInterface({input: server.stdout})
const limit = setTimeout(() => server.kill(), 20000)
try {
  const {value} = await lines[Symbol.asyncIterator]().next()
  assert.match(value, /^http:\/\/127\.0\.0\.1:[0-9]+$/)
  const {hostname, port} = new URL(value)
  function send(method, path) {
    return new Promise((resolve, reject) => {
      const req = request({hostname, port, method, path}, res => {
        const chunks = []
        res.on('data', b => chunks.push(b))
        res.on('error', reject)
        res.on('end', () => resolve([res.statusCode, res.headers.allow,
          Buffer.concat(chunks).toString()]))
      })
      req.on('error', reject)
      req.end()
    })
  }
  const path = '/raw/%2F?q=two'
  assert.deepEqual(await send('POST', path),
    [405, 'GET, HEAD, X-2', '{"raw":true}'])
  assert.deepEqual(await send('GET', '/%2E%2e'), [200, undefined, '{"dot":true}'])
  assert.deepEqual(await send('HEAD', path), [405, 'GET, HEAD, X-2', ''])
  assert.deepEqual(await send('GET', '/'), [200, undefined, '{}'])
  assert.deepEqual((await send('GET', '/%ZZ')).slice(0, 2), [400, undefined])
  assert.deepEqual((await send('GET', '/invalid')).slice(0, 2), [500, undefined])
  console.log('Loopback HTTP preserved raw paths, isolated Allow and suppressed HEAD bodies')
} finally {
  clearTimeout(limit)
  lines.close()
  if (server.exitCode === null && server.signalCode === null) {
    const closed = once(server, 'close')
    server.kill()
    await closed
  }
}
