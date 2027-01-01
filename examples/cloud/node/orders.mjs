// A replacement workload. It discovers the wire contract at startup.
// Pass one grant on stdin when the broker requires it.
import {readFileSync} from 'node:fs'

async function run() {
  const [action, id, ...rest] = process.argv.slice(2)
  const publish = action === 'order'
  if (rest.length || (publish ? !id :
      !['billing','stock'].includes(action) || id !== undefined))
    throw Error('usage: orders.mjs order ID | billing | stock')
  const base = new URL(process.env.BASE)
  if (base.protocol !== 'http:' || base.hostname !== '127.0.0.1')
    throw Error('expected a local broker')
  const request = (path, options) => fetch(new URL(path, base), {
    ...options, redirect: 'error', signal: AbortSignal.timeout(5000)
  })
  const reply = await request('/bindings')
  if (!reply.ok) throw Error('discovery failed')
  const spec = await reply.json()
  const op = publish ? 'publish_orders_v2' : 'receive_' + action + '_v2'
  const [route, entry] = Object.entries(spec.paths).find(
    ([, item]) => item.post.operationId === op) || []
  if (!route || !route.startsWith('/v2/') ||
      new URL(route, base).origin !== base.origin ||
      spec.servers[0].url !== base.origin)
    throw Error('unsupported endpoint')
  const headers = {'Content-Type':'application/json'}
  if (entry.post['x-wavelet-grant']) {
    const grant = readFileSync(0, 'utf8').trim()
    if (!/^[0-9a-f]{64}$/.test(grant)) throw Error('expected grant on stdin')
    headers.Authorization = 'Bearer ' + grant
  }
  const response = await request(route, {
    method:'POST', headers,
    body:publish ? JSON.stringify(Buffer.from(id).toString('base64')) : null
  })
  if (response.status === 204) throw Error('no pending orders')
  if (response.status !== (publish ? 202 : 200))
    throw Error('broker returned ' + response.status)
  if (publish) console.log('Published', id)
  else console.log(Buffer.from(await response.json(), 'base64').toString())
}
run().catch(e => {
  console.error(e.message)
  process.exitCode = 1
})
