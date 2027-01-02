#!/usr/bin/env node
import { createServer } from 'node:http'
import { readFileSync } from 'node:fs'
import { spawn } from 'node:child_process'

const args = process.argv.slice(2)
const usage = 'wvl-explore --serve [--port 4173] [--open]'
if (args.includes('--help') || args.includes('-h')) {
  console.log(usage)
  process.exit(0)
}
let port = 4173
let open = !args.length
while (args.length) {
  const flag = args.shift()
  if (flag === '--serve') continue
  if (flag === '--open') open = true
  else if (flag === '--port' && /^\d+$/.test(args[0]) && +args[0] <= 65535) {
    port = Number(args.shift())
  } else {
    console.error(usage)
    process.exit(2)
  }
}

const routes = new Map([
  ['/', 'site/index.html'],
  ['/logo', 'site/turtle.html'],
  ['/logo.mjs', 'site/logo.mjs'],
  ['/course.mjs', 'build/course.mjs'],
  ['/contention', 'build/contention.html']
])
for (const [url, path] of routes) {
  try {
    routes.set(url, readFileSync(new URL(path, import.meta.url)))
  } catch {
    console.error('Missing ' + path + '. Build the Explore package first.')
    process.exit(1)
  }
}
const host = '127.0.0.1'
const app = createServer((req, res) => {
  const path = req.url.split('?')[0]
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    res.writeHead(405, { Allow: 'GET, HEAD' }).end()
  } else if (!routes.has(path)) {
    res.writeHead(404).end('Lesson not found')
  } else {
    const mime = path.endsWith('.mjs') ? 'text/javascript' : 'text/html'
    res.writeHead(200, {
      'Content-Type': mime + '; charset=utf-8',
      'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
      'Referrer-Policy': 'no-referrer'
    }).end(routes.get(path))
  }
})
app.on('error', err => {
  console.error(err.code === 'EADDRINUSE'
    ? 'Port in use. Try wvl-explore --serve --port 0' : err.message)
  process.exitCode = 1
})
app.listen(port, host, () => {
  const url = 'http://' + host + ':' + app.address().port + '/'
  console.log(url)
  if (open) {
    const command = process.platform === 'darwin' ? 'open'
      : process.platform === 'win32' ? 'explorer.exe' : 'xdg-open'
    spawn(command, [url], {stdio:'ignore'}).on('error', () => {
      console.warn('Open the link above in a browser.')
    }).unref()
  }
})
