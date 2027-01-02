// Pilot compatibility test, run by package.py with a separate Playwright install.
const assert = require('node:assert/strict')
const { pathToFileURL } = require('node:url')
const [base, course] = process.argv.slice(2)
const pw = require(process.env.WVL_PLAYWRIGHT)

async function download(page, kind, expectedName) {
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  const [file] = await Promise.all([
    page.waitForEvent('download'),
    page.locator('#modal button.entry').filter({ hasText: kind }).click()
  ])
  assert.equal(file.suggestedFilename(), expectedName)
  return require('node:fs').readFileSync(await file.path())
}

async function lab(browser) {
  const page = await browser.newPage()
  page.setDefaultTimeout(8000)
  await page.goto(base + 'contention')
  for (const bug of [false, true]) {
    if (bug) await page.click('#bug')
    await page.click('#run')
    await page.waitForSelector('#run:enabled')
    const text = await page.innerText('#result')
    assert.match(text, bug ? /Law 2 failed/ : /All 768 checks passed/)
  }
  await page.close()
}

async function twoTabs(browser) {
  const context = await browser.newContext()
  try {
    const first = await context.newPage()
    const second = await context.newPage()
    for (const page of [first,second]) {
      page.on('pageerror', e => console.error(e.message))
      page.setDefaultTimeout(10000)
      await page.goto(base+'logo?lesson=flower')
      await page.waitForSelector('#code')
    }
    await first.fill('#code','forward 11')
    await second.fill('#code','forward 22')
    assert.match(await second.innerText('#toast'), /Another tab changed/)
    assert.equal(await second.inputValue('#code'),'forward 22')
    await second.reload()
    assert.equal(await second.inputValue('#code'),'forward 11')
    await first.fill('#code','forward 33')
    await second.fill('#code','forward 33')
    await second.fill('#code','forward 44')
    await first.reload()
    assert.equal(await first.inputValue('#code'),'forward 44')
  } finally {
    await context.close()
  }
}

async function guide(browser, C) {
  const page = await browser.newPage({viewport:{width:1440,height:960}})
  try {
    page.setDefaultTimeout(8000)
    page.on('pageerror', e => console.error(e.message))
    await page.goto(base+'logo?lesson=flower')
    await page.waitForSelector('#code')
    const idea = page.locator('#idea')
    const start = await idea.textContent()
    assert.match(start, /which way is the turtle facing/)
    assert.deepEqual(await idea.locator('code').allTextContents(), ['forward 80','right 90'])
    for (let i=0; i<5; i++) await page.click('.strip button')
    assert.equal(await idea.textContent(),start)
    await page.getByRole('button',{name:'Lesson guide'}).click()
    for (let i=0n; i<6n; i++) {
      const step = C.walkthrough(i)
      assert.equal(await page.innerText('#modal h3'), C.StepCard_title(step))
      if (i) assert.equal(await page.textContent('#modal pre'), C.StepCard_code(step))
      if (i<5n) await page.getByRole('button',{name:'Next',exact:true}).click()
    }
    await page.getByRole('button',{name:'Try this step'}).click()
    assert.equal(await page.inputValue('#code'),C.example(C.lesson(0n)))
    await page.goto(base+'logo?lesson=star')
    assert.equal(await idea.textContent(), C.Guide_question(C.Card_guide(C.lesson(2n))))
    await page.click('.strip button')
    assert.equal(await idea.textContent(), C.Guide_detail(C.Card_guide(C.lesson(2n))))
  } finally { await page.close() }
}

async function run(name, C) {
  const browser = await pw[name].launch()
  try {
    await lab(browser)
    await twoTabs(browser)
    await guide(browser, C)
    const legacy = await browser.newPage()
    const saved = require('../../lessons/explore/fixtures/progress.json')
    await legacy.addInitScript(values => {
      for (const [key, value] of Object.entries(values)) localStorage.setItem(key, value)
    }, saved)
    await legacy.goto(base)
    await legacy.waitForSelector('.complete')
    assert.equal(await legacy.locator('.complete').count(), 12)
    await legacy.goto(base + 'logo?lesson=flower')
    assert.equal(await legacy.inputValue('#code'),
      JSON.parse(saved['explore.draft.flower']).code)
    await legacy.close()
    let firstDrawing
    for (const target of ['js', 'wasm', 'wavelet']) {
      const page = await browser.newPage({ viewport: { width: 1440, height: 960 } })
      page.setDefaultTimeout(8000)
      const errors = []
      page.on('pageerror', e => errors.push(e.message))
      await page.addInitScript(() => {
        window.instances = 0
        WebAssembly.Instance = new Proxy(WebAssembly.Instance, {
          construct(original, args) {
            const result = Reflect.construct(original, args)
            window.instances++
            return result
          }
        })
      })
      assert.equal(C.count(), 12n)
      for (let i = 0n; i < C.count(); i++) {
        const card = C.lesson(i)
        const slug = C.Card_slug(card)
        const label = [name, target, slug].join(' ')
        await page.goto(base + 'logo?lesson=' + encodeURIComponent(slug))
        const code = page.locator('#code')
        const draft = await code.inputValue()
        if (i === 0n) {
          await code.focus()
          await code.press('ControlOrMeta+a')
          await code.press('Tab')
          assert.equal(await code.inputValue(),
            draft.split('\n').map(s => '  ' + s).join('\n'), label)
          await code.press('Shift+Tab')
          assert.equal(await code.inputValue(),draft,label)
        }
        const answer = draft.replace(C.Card_old(card), C.Card_replacement(card))
        assert.notEqual(draft, answer, label)
        await page.selectOption('#engine', target)
        assert.equal(await page.inputValue('#engine'), target, label)
        if (target === 'wavelet' && i === 0n) {
          // The JS and Wasm pilots accept this long whitespace prefix.
          // A distinct Wavelet diagnostic proves the selection took effect.
          await code.fill(' '.repeat(2049) + answer)
          await page.click('#challenge .check')
          assert.match(await page.innerText('#problem'), /source exceeds 2048/)
          await code.fill(draft)
        }
        await page.click('#hint')
        const status = page.locator('#challenge [role=status]')
        assert.equal(await status.textContent(), C.Card_hint(card), label)
        const count = () => page.evaluate(() => window.instances)
        for (const correct of [false, true]) {
          if (correct) await code.fill(answer)
          const before = await count()
          await page.click('#challenge .check')
          assert.equal((await count()) > before, target === 'wasm', label)
          assert.equal(await page.isVisible('#challenge.passed'), correct, label)
          assert.equal(await page.isVisible('#next'), correct, label)
          assert.ok((await status.textContent()).length, label)
          assert.deepEqual(errors, [], label)
        }
        if (i === 0n) {
          const manual = 'forward 80 right 90 '.repeat(4)
          for (const variant of ['right 90 forward 80 '.repeat(4),
                                 'turtle 2 '+manual, manual]) {
            await code.fill(variant)
            await page.click('#challenge .check')
            assert.equal(await page.isVisible('#challenge.passed'),
              variant === manual,label)
          }
          await code.fill(answer)
        }
        if (i === 0n) {
          const program = await download(page, 'Save code', 'my-turtle.logo.wvl')
          assert.equal(program.toString(), answer, label)
          const png = await download(page, 'Save drawing', 'my-turtle.png')
          assert.equal(png.subarray(0, 8).toString('hex'), '89504e470d0a1a0a')
          assert.ok(png.length > 1024)
          if (firstDrawing) assert.ok(png.equals(firstDrawing), label)
          firstDrawing = png
          await code.fill(draft)
          await page.setInputFiles('#file', {
            name: 'test.logo.wvl', mimeType: 'text/plain', buffer: program
          })
          await page.waitForFunction(
            text => document.querySelector('#code').value === text, answer)
        }
        await page.reload()
        await page.waitForSelector('#next')
        assert.equal(await code.inputValue(), answer, label)
        assert.deepEqual(errors, [], label)
      }
      console.log(name, target, '12 challenges, hints, failures and restores passed')
      await page.close()
    }
  } finally {
    await browser.close()
  }
}

async function main() {
  const C = await import(pathToFileURL(course))
  for (const name of ['chromium', 'webkit']) await run(name, C)
}
main().catch(error => {
  console.error(error)
  process.exitCode = 1
})
