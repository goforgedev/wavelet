// Node adapter for HttpServer. Routes, MIME, argument policy and the
// resource list come from the compiled Wavelet module. Only grants in the
// byte source map are reachable when handling a request.
import { createServer } from 'node:http'
import { readFileSync, realpathSync } from 'node:fs'
import { resolve, sep } from 'node:path'
import { pipeline } from 'node:stream/promises'
import * as life from './lifetime.mjs'
import { withBrowserLaunch } from './launch.mjs'

export function resources(app, root) {
  const files = new Map()
  const base = realpathSync(root) + sep
  for (let i = 0n; i <= 1024n; i++) {
    const key = app.resource(i)
    if (key === '') return files
    if (files.has(key)) throw Error('Duplicate resource ' + key)
    try {
      const path = realpathSync(resolve(base, key))
      if (!path.startsWith(base)) throw Error()
      files.set(key, readFileSync(path))
    } catch {
      throw Error('Missing or inaccessible asset ' + key)
    }
  }
  throw Error('Too many resources')
}

// Wavelet consumes a distinct type for each resource. Bind each continuation
// once at the JS boundary as well. Foreign callers cannot replay a release.
let generation = 0n
function acquire(begin, finish, abort) {
  const id = ++generation
  let ticket = begin(id)
  return (cancel = false) => {
    if (!ticket) throw Error('Already released')
    const grant = ticket
    ticket = undefined
    const returned = cancel ? abort(grant) : finish(grant)
    if (returned !== (cancel ? -id : id)) throw Error('Stale resource')
  }
}

export async function listen(app, port, files, open = false) {
  const grants = new Map(files)
  const active = new Set()
  const sockets = new Set()
  let sequence = 0n
  let closing = false

  async function handle(req, res) {
    const id = ++sequence
    const abort = new AbortController()
    const release = acquire(life.started, life.complete, life.interrupt)
    const stop = () => abort.abort()
    active.add(abort)
    res.once('close', stop)
    const settled = new Promise(resolve => res.once('close', resolve))
    try {
      const response = app.serve(id, req.method, req.url.split('?')[0])
      if (app.receipt(response) !== id || closing) throw Error('Stale reply')
      const status = Number(app.code(response))
      if (!Number.isInteger(status) || status < 200 || status > 599)
        throw Error('Bad HTTP status')
      const value = app.body(response)
      const data = app.isFile(response) ? grants.get(value) : Buffer.from(value)
      const stream = typeof data === 'function'
      if (!stream && !Buffer.isBuffer(data)) throw Error('No byte grant')
      const headers = {
        'Content-Type': app.mime(response),
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
        'Referrer-Policy': 'no-referrer'
      }
      const allow = app.allow(response)
      if (allow) headers.Allow = allow
      if (!stream) headers['Content-Length'] = data.length
      res.writeHead(status, headers)
      if (req.method === 'HEAD' || status === 204 || status === 304) res.end()
      else if (stream) {
        const source = data(abort.signal)
        await pipeline(source, res, {signal: abort.signal})
      } else res.end(data)
    } catch {
      if (!res.headersSent && !res.destroyed) res.writeHead(500).end()
      else if (!res.writableEnded) res.destroy()
    } finally {
      if (!res.writableFinished && !res.destroyed) await settled
      release(!res.writableFinished)
      active.delete(abort)
      res.off('close', stop)
    }
  }
  const server = createServer(handle)
  server.on('connection', socket => {
    const disconnect = acquire(life.accepted, life.disconnect)
    sockets.add(socket)
    socket.once('close', () => {
      sockets.delete(socket)
      disconnect()
    })
    if (closing) socket.destroy()
  })
  await new Promise((resolve, reject) => {
    server.once('error', reject)
    server.listen(port, '127.0.0.1', () => {
      server.off('error', reject)
      resolve()
    })
  })

  const shutdown = acquire(life.bound, life.shutdown)
  async function close() {
    if (closing) throw Error('Listener already closed')
    closing = true
    const done = new Promise(resolve => server.close(resolve))
    for (const a of active) a.abort()
    for (const socket of sockets) socket.destroy()
    await done
    shutdown()
  }
  try {
    const url = 'http://127.0.0.1:' + server.address().port + '/'
    const launch = open ? withBrowserLaunch(server, true, app.launch) : 'disabled'
    return {url, launch, close, pending: () => active.size}
  } catch (e) {
    await close()
    throw e
  }
}

export async function run(app, root, args) {
  const options = args.reduce(app.argument, app.initial())
  const state = app.Options_state(options)
  if (state === 'help') return console.log(app.usage())
  if (state !== 'ready') {
    console.error(app.usage())
    process.exitCode = 2
    return
  }
  try {
    const open = app.Options_opening(options)
    const service = await listen(app, Number(app.Options_port(options)),
                                 resources(app, root), open)
    const stop = () => {
      process.off('SIGINT', stop)
      process.off('SIGTERM', stop)
      service.close().catch(e => { console.error(e.message); process.exitCode = 1 })
    }
    process.once('SIGINT', stop)
    process.once('SIGTERM', stop)
    console.log(service.url)
    if (open && service.launch !== 'opened')
      console.warn('Browser ' + service.launch + '. Open the link manually.')
  } catch (e) {
    console.error(e.code === 'EADDRINUSE' ? 'Port in use. Try --port 0' : e.message)
    process.exitCode = 1
  }
}
