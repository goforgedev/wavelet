import assert from 'node:assert/strict'
import {readFileSync, writeFileSync} from 'node:fs'
import {createServer} from 'node:http'
import {dirname, join} from 'node:path'
import {once} from 'node:events'
import {pathToFileURL} from 'node:url'

const [, , hostPath, appPath] = process.argv
const tmp = dirname(appPath)
const launcher = join(tmp, 'browser with spaces')
const log = join(tmp, 'calls')
process.env.WVL_BROWSER = launcher
process.env.CALLS = log
writeFileSync(log, '')
writeFileSync(launcher, `#!/usr/bin/env node
require('node:fs').appendFileSync(process.env.CALLS,
  JSON.stringify(process.argv.slice(2)) + '\\n')
if (process.env.RESULT === 'hang') setInterval(() => {}, 1000)
if (process.env.RESULT === 'fail') process.exitCode = 17
`, {mode: 0o700})
delete process.env.RESULT
const app = await import(pathToFileURL(appPath))
const host = await import(pathToFileURL(hostPath))
const {withBrowserLaunch, claimLaunch, submitLaunch} = host
const calls = () => readFileSync(log, 'utf8').split('\n')
  .filter(Boolean).map(row => JSON.parse(row))

const server = createServer((req, res) => res.end('available'))
const second = createServer()
const bad = /expected a bound HTTP listener/
assert.throws(() => withBrowserLaunch(server, true, app.launch), bad)
assert.throws(() => withBrowserLaunch({listening: true}, true, app.launch), bad)
assert.equal(app.launch('http://127.0.0.1:80/'), 'denied')
try {
  for (const site of [server, second]) {
    site.listen(0, '127.0.0.1')
    await once(site, 'listening')
  }
  const port = server.address().port
  const name = '127.0.0.1:' + port
  const url = 'http://' + name + '/'
  const run = callback => withBrowserLaunch(server, true, callback)
  assert.equal(await (await fetch(url)).text(), 'available')
  for (const flag of [undefined, false, 1, 'true']) {
    assert.equal(withBrowserLaunch(server, flag, app.launch), 'disabled')
  }
  assert.equal(run(app.cancel), 'disabled')
  assert.equal(run(() => 'silent'), 'silent')
  assert.equal(app.launch(url), 'denied')
  assert.throws(() => run(() => {throw Error('callback error')}), /callback error/)
  assert.equal(app.launch(url), 'denied')
  assert.throws(() => run(() => run(app.launch)), /nested browser/)
  assert.equal(await run(async u => {
    await Promise.resolve()
    return app.launch(u)
  }), 'denied')
  assert.equal(withBrowserLaunch(second, true, () => app.launch(url)), 'denied')
  for (const badURL of [
    'https://' + name + '/', 'http://localhost:' + port + '/',
    'http://0.0.0.0:' + port + '/', 'http://127.1:' + port + '/',
    'http://127.0.0.1:0' + port + '/', 'http://@' + name + '/',
    'http://user:secret@' + name + '/', 'http://' + name + '@example.org/',
    'http://' + name + '.example.org/', 'http://' + name + '\\foo',
    url + 'a\tb', url + 'a\nb', url + '\0', url + 'x'.repeat(4096),
    'file:///dev/null', '//example.org', '--bad',
  ]) {
    run(u => {
      assert.equal(app.launch(badURL), 'denied', badURL)
      assert.equal(app.launch(u), 'denied')
    })
  }
  const old = run(claimLaunch)
  assert.ok(old > 0n)
  assert.equal(submitLaunch(old, url), 0n)
  run(() => {
    const id = claimLaunch()
    assert.ok(id > old)
    assert.equal(claimLaunch(), 0n)
    assert.equal(submitLaunch(old, url), 0n)
    assert.equal(submitLaunch(id, ''), -1n)
    assert.equal(submitLaunch(id, url), 0n)
  })
  for (const value of ['', 'none', 'relative', log, join(tmp, 'missing')]) {
    process.env.WVL_BROWSER = value
    assert.equal(run(app.launch), value === '' || value === 'none'
      ? 'disabled' : 'unavailable')
  }
  process.env.WVL_BROWSER = launcher
  assert.deepEqual(calls(), [])
  assert.equal(run(app.launch), 'opened')
  const page = url + 'view?item=1&term=$(whoami);!?%20#section'
  run(u => {
    assert.equal(u, url)
    assert.equal(app.launch(page), 'opened')
    assert.equal(app.launch(page), 'denied')
  })
  assert.deepEqual(calls(), [[url], [page]])
  for (const failure of ['fail', 'hang']) {
    process.env.RESULT = failure
    assert.equal(run(app.launch), 'failed')
  }
  assert.equal(await (await fetch(url)).text(), 'available')
  run(u => {
    server.close()
    assert.equal(app.launch(u), 'denied')
  })
  assert.throws(() => run(app.launch), bad)
  assert.deepEqual(calls(), [[url], [page], [url], [url]])
  console.log('Bound origin, one-use grants, argv, failure and no launch passed')
} finally {
  server.close()
  second.close()
}
