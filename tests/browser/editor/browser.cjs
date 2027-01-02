'use strict'
const assert = require('node:assert/strict')
const { pathToFileURL } = require('node:url')
const { chromium, webkit } = require(process.env.WVL_PLAYWRIGHT)

async function run(engine, file) {
  const browser = await engine.launch()
  try {
    const page = await browser.newPage()
    const errors = []
    page.on('pageerror', e => errors.push(e.message))
    await page.goto(pathToFileURL(file).href)
    const area = page.getByRole('textbox', {name: 'Draw a square'})
    await area.waitFor({ timeout: 5000 })
    const original = await area.inputValue()
    const select = (a, b, dir) => area.evaluate((e, [a,b,d]) =>
      e.setSelectionRange(a,b,d), [a,b,dir])
    const check = async (text, a, b, dir) => {
      const actual = await area.evaluate(e => [
        e.value, e.selectionStart, e.selectionEnd, e.selectionDirection
      ])
      assert.deepEqual(actual.slice(0,3), [text,a,b])
      if (dir) assert.equal(actual[3], dir)
    }
    const press = key => area.press(key)
    const base = 'A🚀\ne\u0301\nOak'
    const indented = '  A🚀\n  e\u0301\nOak'
    await area.fill(base)
    await select(1,7,'backward')
    await press('Tab')
    await check(indented,3,11,'backward')
    await press('Shift+Tab')
    await check(base,1,7,'backward')
    await press('Control+z')
    await check(indented,3,11,'backward')
    await press('Meta+Shift+z')
    await check(base,1,7,'backward')

    // Real keyboard navigation treats each grapheme as a unit.
    await select(3,3)
    await press('Shift+ArrowLeft')
    await check(base,1,3,'backward')
    await select(4,4)
    await press('Shift+ArrowRight')
    await check(base,4,6,'forward')
    await press('Tab')
    await check('A🚀\n  e\u0301\nOak',6,8,'forward')
    await press('Control+z')
    await check(base,4,6,'forward')
    await page.keyboard.insertText('🎨')
    await check('A🚀\n🎨\nOak',6,6)
    await press('Control+y')
    await check('A🚀\n🎨\nOak',6,6)
    await press('Control+z')
    await check(base,4,6,'forward')
    await select(3,3)
    await press('Tab')
    await check('A🚀  \ne\u0301\nOak',5,5)
    await press('Control+z')
    await check(base,3,3)

    // Inactive, read-only and in-composition ranges must stay untouched.
    await area.evaluate(e => {e.readOnly=true})
    const native = await area.evaluate(e => e.dispatchEvent(
      new KeyboardEvent('keydown',{key:'Tab',cancelable:true})))
    assert.equal(native,true)
    await check(base,3,3)
    await area.evaluate(e => {e.readOnly=false})
    await select(1,3,'backward')
    await area.evaluate(e => {
      e.dispatchEvent(new CompositionEvent('compositionstart'))
      e.setRangeText('か',1,3,'end')
      e.dispatchEvent(new InputEvent('input',{isComposing:true}))
      const allowed = e.dispatchEvent(new KeyboardEvent('keydown',
        {key:'Tab',isComposing:true,cancelable:true}))
      if (!allowed) throw Error('IME key swallowed')
      e.setRangeText('仮名',1,2,'end')
      e.dispatchEvent(new InputEvent('input',{isComposing:true}))
      e.dispatchEvent(new CompositionEvent('compositionend',{data:'仮名'}))
    })
    await check('A仮名\ne\u0301\nOak',3,3)
    await press('Meta+z')
    await check(base,1,3,'backward')
    if (engine === chromium) {
      const cdp = await page.context().newCDPSession(page)
      for (const text of ['に','にほん']) {
        await cdp.send('Input.imeSetComposition',{
          text,selectionStart:text.length,selectionEnd:text.length
        })
      }
      await cdp.send('Input.insertText',{text:'日本'})
      await check('A日本\ne\u0301\nOak',3,3)
      await press('Control+z')
      await check(base,1,3,'backward')
      await page.context().grantPermissions(['clipboard-write'])
      await page.evaluate(async () => {
        await navigator.clipboard.writeText('🐢\r\nroad')
        window.pasted = false
        document.addEventListener('paste',e => {window.pasted=e.isTrusted})
      })
      await press('ControlOrMeta+v')
      assert.equal(await page.evaluate(() => window.pasted),true)
      await check('A🐢\nroad\ne\u0301\nOak',8,8)
      await press('Control+z')
      await check(base,1,3,'backward')
    }
    await press('Escape')
    await page.keyboard.press('Tab')
    // On macOS, WebKit can skip buttons in the system tab order.
    const focused = await page.evaluate(() => document.activeElement.id)
    assert.notEqual(focused,'draft')
    await page.getByRole('button',{name:'Restore starter'}).focus()
    assert.equal(await area.evaluate(e => e.dispatchEvent(
      new KeyboardEvent('keydown',{key:'Tab',cancelable:true}))),true)
    await page.keyboard.press('Enter')
    assert.equal(await area.inputValue(),original)
    assert.deepEqual(errors,[])
    console.log(engine.name(), browser.version(), 'editor passed')
  } finally {
    await browser.close()
  }
}

;(async () => {
  for (const engine of [chromium,webkit]) await run(engine,process.argv[2])
})()
