// The operator owns the http.Server and the executable selection. No
// process handle, shell, command template or arbitrary origin reaches a
// Wavelet client. One grant lives for one synchronous startup callback.
import {spawnSync} from 'node:child_process'
import {Server} from 'node:http'
import {isAbsolute} from 'node:path'

let current
let next = 0n

function endpoint(server) {
  if (!(server instanceof Server) || !server.listening) return null
  const address = server.address()
  if (!address || address.address !== '127.0.0.1' ||
      !Number.isInteger(address.port) || address.port < 1 ||
      address.port > 65535) return null
  return 'http://127.0.0.1:' + address.port
}

function opener() {
  if (process.env.WVL_BROWSER !== undefined) return process.env.WVL_BROWSER
  if (process.platform === 'darwin') return '/usr/bin/open'
  if (process.platform === 'linux') return '/usr/bin/xdg-open'
  return null
}

export function withBrowserLaunch(server, enabled, callback) {
  if (current) throw Error('nested browser launch grant')
  const origin = endpoint(server)
  if (!origin) throw Error('expected a bound HTTP listener on 127.0.0.1')
  const executable = enabled === true ? opener() : ''
  current = {server, origin, executable, id: 0n, used: false}
  try {
    return callback(origin + '/')
  } finally {
    current = undefined
  }
}

export function claimLaunch() {
  if (!current || current.used || current.id) return 0n
  if (current.executable === '' || current.executable === 'none') return -1n
  current.id = ++next
  return current.id
}

function valid(origin, text) {
  if (typeof text !== 'string' || text.length > 4096 ||
      /[\x00-\x20\x7f\\]/.test(text)) return false
  // Compare the raw authority too. Reject even empty credentials, alternate
  // IPv4 spellings, extra port digits and noncanonical scheme spelling.
  if (text !== origin && !text.startsWith(origin + '/')) return false
  const parsed = URL.parse(text)
  return parsed !== null && !parsed.username && !parsed.password &&
    parsed.origin === new URL(origin).origin
}

export function submitLaunch(id, text) {
  if (!current || current.used || !current.id || id !== current.id) return 0n
  current.used = true
  const {server, origin, executable} = current
  if (endpoint(server) !== origin) return 0n
  if (text === '') return -1n
  if (!valid(origin, text)) return 0n
  if (!executable || !isAbsolute(executable)) return -2n
  const result = spawnSync(executable, [text], {
    shell: false, stdio: 'ignore', timeout: 5000, killSignal: 'SIGKILL',
    windowsHide: true,
  })
  if (['ENOENT', 'EACCES', 'ENOTDIR'].includes(result.error?.code)) return -2n
  return !result.error && result.status === 0 ? 1n : -3n
}
