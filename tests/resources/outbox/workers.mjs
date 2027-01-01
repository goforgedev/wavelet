import assert from 'node:assert/strict'
import {fork} from 'node:child_process'
import {once} from 'node:events'

export const live = new Set()
export function site(name, generation = 0, point = '-') {
  const proc = fork(new URL(name === 'producer' ? 'producer-site.mjs' : 'site.mjs',
    import.meta.url), [name, point, String(generation)], {
    serialization: 'advanced'
  })
  const joined = once(proc, 'close')
  const api = {
    async send(...command) {
      const reply = once(proc, 'message', {signal: AbortSignal.timeout(15000)})
      proc.send(command)
      const [value] = await Promise.race([reply, joined.then(() => {
        throw Error(name + ' exited before reply')
      })])
      return name === 'producer' && typeof value === 'object' ? value.slot : value
    },
    async kill() {
      proc.kill('SIGKILL')
      assert.deepEqual(await joined, [null, 'SIGKILL'])
      live.delete(api)
    },
    async stop() {
      proc.send(['stop'])
      assert.deepEqual(await joined, [0, null])
      live.delete(api)
    }
  }
  live.add(api)
  return api
}
