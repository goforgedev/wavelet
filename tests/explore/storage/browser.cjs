const { readFileSync } = require('node:fs')
const assert = require('node:assert/strict')
const { join } = require('node:path')
const pw = require(process.env.WVL_PLAYWRIGHT || 'playwright')
const root = process.argv[2]
const fixture = JSON.parse(readFileSync(
  'lessons/explore/fixtures/progress.json', 'utf8'))
const rows = Object.entries(fixture)
  .filter(([key]) => key.startsWith('explore.draft.'))
  .map(([key, s]) => ({ key, ...JSON.parse(s) }))
assert.equal(rows.length, 12)

async function run(engine) {
  const chrome = engine === 'chrome'
  const browser = chrome ? await pw.chromium.launch({ channel: 'chrome' })
    : await pw.webkit.launch()
  try {
    const page = await browser.newPage()
    const errors = []
    page.on('pageerror', e => errors.push(e.message))
    await page.route('**/*', route => {
      const path = new URL(route.request().url()).pathname
      if (path === '/') return route.fulfill({
        contentType: 'text/html',
        body: `<script type="importmap">{"imports":{
          "wavelet-browser/raw-storage.mjs":"./raw-storage.mjs"
        }}</script><script type="module">
          import * as S from "./storage.mjs"
          window.store = S
        </script>`
      })
      if (!['/storage.mjs', '/raw-storage.mjs'].includes(path))
        return route.abort()
      return route.fulfill({
        contentType: 'text/javascript', path: join(root, path.slice(1))
      })
    })
    await page.goto('https://explore.test/')
    assert.deepEqual(errors, [])
    assert.equal(await page.evaluate(() => store.totalDone()), 0n)
    await page.evaluate(data => {
      for (const [k, v] of Object.entries(data)) localStorage.setItem(k, v)
    }, fixture)
    await page.reload()
    const result = await page.evaluate(items => {
      return items.map(({ lesson }) => {
        const i = BigInt(lesson)
        const d = store.openDraft(i, 'starter', false)
        return {
          key: store.draftKey(i), code: store.codeOf(d), lesson,
          ink: Number(store.inkOf(d)), width: Number(store.widthOf(d)),
          done: store.isDone(i)
        }
      })
    }, rows)
    assert.deepEqual(result, rows.map(x => ({ ...x, done: true })))
    assert.equal(await page.evaluate(() => store.totalDone()), 12n)
    assert.deepEqual(await page.evaluate(() => ({ ...localStorage })), fixture)
    const code = 'repeat 2 [ forward 10 ]\n; «🐢» " \\'
    const saved = await page.evaluate(code => {
      localStorage.removeItem(store.doneKey(0n))
      return [
        store.totalDone(), store.markDone(0n), store.markDone(0n),
        store.totalDone(), store.saveDraft(0n, code, 9n, 8n, false),
        store.saveDraft(0n, 'other', 7n, 3n, true),
        store.saveDraft(0n, 'bad', 12n, 3n, false),
        store.saveDraft(0n, 'bad', 1n, 12n, false),
        store.saveDraft(12n, code, 0n, 1n, false), store.markDone(-1n),
        store.codeOf(store.openDraft(0n, 'custom', true))
      ]
    }, code)
    assert.deepEqual(saved, [11n, true, true, 12n, true, false, false, false,
      false, false, 'custom'])
    await page.reload()
    const state = await page.evaluate(() => {
      const s = store.openDraft(0n, 'starter', false)
      return [store.codeOf(s), store.inkOf(s), store.widthOf(s),
        localStorage.getItem('explore.done.flower'),
        JSON.parse(localStorage.getItem('explore.draft.flower')),
        localStorage.getItem('explore.draft.polygon')]
    })
    assert.deepEqual(state, [code, 9n, 8n, 'yes',
      { code, lesson: 0, ink: 9, width: 8 }, fixture['explore.draft.polygon']])
    const invalid = await page.evaluate(() => {
      const samples = ['{', 'null', '{"lesson":0,"code":5}',
        '{"lesson":1,"code":"wrong"}', '{"lesson":0,"lesson":0,"code":"x"}',
        '{"lesson":0,"code":"","ink":42,"width":0}']
      return samples.map(raw => {
        localStorage.setItem(store.draftKey(0n), raw)
        const d = store.openDraft(0n, 'fallback', false)
        return [store.codeOf(d), store.inkOf(d), store.widthOf(d)]
      })
    })
    assert.deepEqual(invalid, [...Array(5).fill(['fallback', 0n, 3n]),
      ['', 0n, 3n]])
    const denied = await page.evaluate(() => {
      const key = store.draftKey(0n)
      const old = localStorage.getItem(key)
      Storage.prototype.setItem = () => {
        throw new DOMException('full', 'QuotaExceededError')
      }
      const quota = store.saveDraft(0n, 'blocked', 1n, 1n, false)
      const intact = old === localStorage.getItem(key)
      Object.defineProperty(window, 'localStorage', {
        get() { throw new DOMException('blocked', 'SecurityError') }
      })
      const d = store.openDraft(0n, 'offline', false)
      return [quota, intact, store.codeOf(d), store.totalDone(),
        store.saveDraft(0n, 'blocked', 0n, 5n, false), store.markDone(0n)]
    })
    assert.deepEqual(denied, [false, true, 'offline', 0n, false, false])
    assert.deepEqual(errors, [])
    console.log(engine, browser.version(),
      '12 lessons restored, edits reloaded, quota and denial passed')
  } finally {
    await browser.close()
  }
}

;(async () => {
  for (const engine of ['chrome', 'webkit']) await run(engine)
})().catch(e => { console.error(e); process.exitCode = 1 })
