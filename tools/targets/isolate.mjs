// Process transport for Wavelet compiler output. The child runs only this
// fixed adapter and the scalar bridge. No caller-supplied JavaScript entry.
import {spawn} from 'node:child_process'
import {EventEmitter} from 'node:events'
import {readFileSync} from 'node:fs'

const bridge = readFileSync(new URL('./scalar.mjs', import.meta.url), 'utf8')

function childMain() {
  const denied = ['fs.read', 'fs.write', 'net', 'child', 'worker', 'addons',
    'wasi', 'ffi', 'inspector']
  // CoreFoundation can populate this even with an empty environment.
  if (process.platform === 'darwin') delete process.env.__CF_USER_TEXT_ENCODING
  if (!process.permission || denied.some(k => process.permission.has(k)) ||
      Object.keys(process.env).length) throw Error('unexpected host authority')
  process.once('message', ({bytes, name, signature, args}) => {
    let answer
    try {
      const mod = new WebAssembly.Module(bytes)
      const run = calculation(mod, name, signature)
      answer = {result: run(...args)}
    } catch (error) {
      answer = {failure: String(error.message).slice(0, 512)}
    }
    process.send(answer, () => process.disconnect())
  })
}

// Code is fixed before a request is accepted. Arguments, module bytes and
// grant values travel as data on a private IPC pipe, never as source text.
const script = bridge + '\n;(' + childMain.toString() + ')()\n'
export function isolate(bytes, name, signature) {
  if (!(bytes instanceof Uint8Array) || bytes.length > 8 * 1024 * 1024)
    throw TypeError('expected at most 8 MiB of Wasm bytes')
  const code = Uint8Array.from(bytes)
  const mod = new WebAssembly.Module(code)
  const api = WebAssembly.Module
  const exports = api.exports(mod)
  if (api.imports(mod).length || exports.length !== 1 ||
      exports[0].kind !== 'function' || exports[0].name !== name)
    throw TypeError('expected one import-free Wavelet export')
  const meta = api.customSections(mod, 'wavelet.scalar.1')
  if (meta.length !== 1 || typeof signature !== 'string' ||
      new TextDecoder('utf8', {fatal:true}).decode(meta[0]) !== signature)
    throw TypeError('Wavelet calculation signature mismatch')
  const types = signature.split(' ')
  if (types.length > 256 || types.some(t => !['Int','Bool','Char'].includes(t)))
    throw TypeError('invalid scalar descriptor')
  const args = types.slice(1)
  return Object.freeze({
    types: Object.freeze(args),
    start(values, current) {
      const child = spawn(process.execPath, [
        '--permission', '--input-type=module', '--eval', script
      ], {
        env:{}, cwd:'/', serialization:'advanced',
        stdio:['ignore','ignore','ignore','ipc']
      })
      const channel = new EventEmitter()
      channel.terminate = async () => { child.kill('SIGKILL') }
      const fail = error => channel.emit('error', error)
      child.on('error', fail)
      child.on('message', message => {
        if (message.failure) fail(Error(message.failure))
        else channel.emit('message', message)
      })
      child.once('close', code => {
        if (!current()) fail(Error('source grant revoked'))
        channel.emit('exit', code)
      })
      // Defer until the delivery gate has registered its error listeners.
      queueMicrotask(() => {
        if (!current()) {
          fail(Error('source grant revoked'))
          child.kill('SIGKILL')
          return
        }
        try {
          child.send({bytes:code, name, signature, args:values}, error => {
            if (error) { fail(error); child.kill('SIGKILL') }
          })
        } catch (error) {
          fail(error)
          child.kill('SIGKILL')
        }
      })
      return channel
    }
  })
}
