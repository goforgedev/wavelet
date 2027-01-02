const assert = require('node:assert/strict')
const { join } = require('node:path')
const { chromium, webkit } = require(process.env.WVL_PLAYWRIGHT)

const html = `<meta charset="utf-8">
<textarea aria-label="Turtle code" id="code"></textarea>
<button id="run">Run</button>
<script type="module">
  import {connectEditor} from './hook.mjs'
  window.runs = 0
  window.changes = []
  const field = document.querySelector('#code')
  window.api = connectEditor(field,
    () => changes.push(field.value), () => runs++)
</script>`

async function check(engine) {
  const browser = await engine.launch()
  try {
    const page = await browser.newPage()
    const errors = []
    page.on('pageerror', err => errors.push(err.message))
    await page.route('http://127.0.0.1/**', route => {
      const path = new URL(route.request().url()).pathname
      if (path === '/') {
        return route.fulfill({contentType:'text/html', body:html})
      }
      if (path !== '/hook.mjs' && path !== '/editor.mjs') return route.abort()
      return route.fulfill({contentType:'text/javascript',
        path:join(process.argv[2],path)})
    })
    await page.goto('http://127.0.0.1/')
    assert.deepEqual(errors,[])
    const area = page.locator('#code')
    const press = key => area.press(key)
    const check = async (s,a,b,dir) => {
      const v = await area.evaluate(e => [
        e.value,e.selectionStart,e.selectionEnd,e.selectionDirection
      ])
      assert.deepEqual(v.slice(0,3),[s,a,b])
      if (dir) assert.equal(v[3],dir)
    }

    const raw = 'A🚀\ne\u0301\nOak'
    const spaced = '  A🚀\n  e\u0301\nOak'
    await area.fill(raw)
    await area.evaluate(e => e.setSelectionRange(1,7,'backward'))
    await press('Tab')
    await check(spaced,3,11,'backward')
    await press('Shift+Tab')
    await check(raw,1,7,'backward')
    await press('Control+z')
    await check(spaced,3,11,'backward')
    await press('Meta+Shift+z')
    await check(raw,1,7,'backward')
    await press('Meta+Enter')
    assert.equal(await page.evaluate(() => runs),1)
    assert.deepEqual(await page.evaluate(() => changes),
      [raw,spaced,raw,spaced,raw])

    await area.fill('  repeat 4 [')
    await press('Enter')
    await check('  repeat 4 [\n    ',17,17)
    await area.fill('to square')
    await press('Enter')
    await check('to square\n  ',12,12)
    await press('Shift+Enter')
    await check('to square\n  \n',13,13)
    await press('Control+z')
    await check('to square\n  ',12,12)

    await area.evaluate(e => {
      e.value = 'new'
      api.reset()
      window.changes = []
      e.setSelectionRange(0,3,'backward')
    })
    await press('Control+z')
    assert.equal(await area.inputValue(),'new')
    await area.evaluate(e => {
      e.setSelectionRange(0,3,'backward')
      e.dispatchEvent(new CompositionEvent('compositionstart'))
      e.setRangeText('か',0,3,'end')
      e.dispatchEvent(new InputEvent('input',{isComposing:true}))
      e.setRangeText('仮名',0,1,'end')
      e.dispatchEvent(new CompositionEvent('compositionend',{data:'仮名'}))
    })
    assert.deepEqual(await page.evaluate(() => changes),['仮名'])
    await press('Control+z')
    await check('new',0,3,'backward')
    if (engine === chromium) {
      const cdp = await page.context().newCDPSession(page)
      for (const text of ['に','にほん']) {
        await cdp.send('Input.imeSetComposition',{
          text,selectionStart:text.length,selectionEnd:text.length
        })
      }
      await cdp.send('Input.insertText',{text:'日本'})
      await check('日本',2,2)
      await press('Control+z')
      await check('new',0,3,'backward')
      await page.context().grantPermissions(['clipboard-write'])
      await page.evaluate(() => navigator.clipboard.writeText('🌊\r\nmove'))
      await press('ControlOrMeta+v')
      await check('🌊\nmove',7,7)
      await press('Control+z')
      await check('new',0,3,'backward')
    }
    await area.evaluate(e => { e.maxLength = 4 })
    await press('Tab')
    await check('new',0,3,'backward')
    await press('Escape')
    await page.keyboard.press('Tab')
    assert.notEqual(await page.evaluate(() => document.activeElement.id),'code')
    await page.evaluate(() => api.dispose())
    const count = await page.evaluate(() => changes.length)
    await area.fill('x')
    await press('Control+Enter')
    assert.equal(await page.evaluate(() => runs),1)
    assert.equal(await page.evaluate(() => changes.length),count)
    assert.deepEqual(errors,[])
    console.log(engine.name(),'Explore editor bridge passed')
  } finally { await browser.close() }
}

;(async () => {
  for (const engine of [chromium,webkit]) await check(engine)
})()
