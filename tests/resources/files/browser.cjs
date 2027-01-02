const assert = require('node:assert/strict')
const { readFileSync } = require('node:fs')
const { pathToFileURL } = require('node:url')
const pw = require(process.env.WVL_PLAYWRIGHT || 'playwright')

// Observe URL lifetime and reader cleanup without accessing provider state.
function observe() {
  const create = URL.createObjectURL
  const revoke = URL.revokeObjectURL
  window.urls = new Set()
  URL.createObjectURL = blob => {
    const url = create.call(URL, blob)
    urls.add(url)
    return url
  }
  URL.revokeObjectURL = url => {
    if (!urls.delete(url)) throw Error('invalid URL lifetime')
    revoke.call(URL, url)
  }
  window.reads = 0
  window.aborts = 0
  const abort = FileReader.prototype.abort
  FileReader.prototype.abort = function () {
    aborts++
    return abort.call(this)
  }
  const read = FileReader.prototype.readAsArrayBuffer
  FileReader.prototype.readAsArrayBuffer = function (file) {
    reads++
    const result = read.call(this, file)
    if (window.abortOnRead) {
      // Cancel while the native reader is busy, before its first task.
      const late = this.onload
      document.getElementById('cancel').click()
      late()
    }
    return result
  }
}

async function run(engine) {
  const browser = await pw[engine].launch()
  const page = await browser.newPage({ acceptDownloads: true })
  page.setDefaultTimeout(5000)
  const errors = []
  const downloads = []
  page.on('pageerror', e => { errors.push(e.message); console.error(e) })
  page.on('download', d => downloads.push(d))
  await page.addInitScript(observe)
  const click = id => page.click('#' + id)
  const inspect = () => page.textContent('#status')
  async function expect(s) {
    try {
      await page.waitForFunction(
        s => document.querySelector('#status')?.textContent === s, s)
    } catch (err) {
      assert.equal(await inspect(), s)
      throw err
    }
  }
  async function choose(files, key = false) {
    const [picker] = await Promise.all([
      page.waitForEvent('filechooser'),
      key ? page.press('#open', 'Enter') : click('open')
    ])
    await expect('waiting')
    await picker.setFiles(files)
  }
  const file = buffer =>
    ({ name: 'my.txt', mimeType: 'text/plain', buffer: Buffer.from(buffer) })
  async function download(id, name) {
    const [d] = await Promise.all([page.waitForEvent('download'), click(id)])
    assert.equal(d.suggestedFilename(), name)
    await expect('event:downloaded')
    return readFileSync(await d.path())
  }
  try {
    await page.goto(pathToFileURL(process.argv[2]).href)
    await expect('denied')
    await click('invalid')
    await expect('invalid')
    await page.evaluate(() => document.getElementById('text').click())
    await expect('denied')
    await click('inspect')
    await expect('stale')
    await choose(file('A🐢Bé'))
    await expect('event:my.txt=A🐢Bé')
    await page.evaluate(() => document.getElementById('open').click())
    await expect('denied')
    await click('inspect')
    await expect('my.txt=A🐢Bé')
    await choose(file('A🐢Bé!'))
    await expect('event:too-large')
    assert.equal(await page.evaluate(() => reads), 1)
    await choose(file([0xc0, 0x80]))
    await expect('event:utf8')
    await choose(file(''), true)
    await expect('event:my.txt=')
    await choose([])
    await expect('event:cancelled')
    await click('release')
    await expect('stale')
    await page.evaluate(() => { window.abortOnRead = true })
    await choose(file('abort'))
    await expect('event:cancelled')
    assert.equal(await page.evaluate(() => aborts), 1)
    await page.evaluate(() => {
      window.abortOnRead = false
      HTMLInputElement.prototype.click = function () {
        this.dispatchEvent(new Event('cancel'))
      }
    })
    await click('release')
    await expect('stale')
    await click('open')
    await expect('event:cancelled')
    await page.evaluate(() => {
      HTMLInputElement.prototype.click = function () {
        throw new DOMException('denied', 'NotAllowedError')
      }
    })
    await click('open')
    await expect('event:denied')
    assert.equal((await download('text', 'note.txt')).toString(), 'Hi 🐢')
    await page.waitForFunction(() => urls.size === 0)
    const png = await download('image', 'output.png')
    assert.equal(png.toString('hex', 0, 8), '89504e470d0a1a0a')
    assert.equal(png.readUInt32BE(16), 2)
    assert.equal(png.readUInt32BE(20), 3)
    const pixel = await page.evaluate(async data => {
      const img = new Image()
      img.src = 'data:image/png;base64,' + data
      await img.decode()
      const ctx = document.createElement('canvas').getContext('2d')
      ctx.drawImage(img, 0, 0)
      return Array.from(ctx.getImageData(1, 2, 1, 1).data)
    }, png.toString('base64'))
    assert.deepEqual(pixel, [26, 69, 251, 255])
    await click('release')
    await expect('stale')
    assert.equal(await page.evaluate(() => urls.size), 0)
    // Hold a real PNG encoder's callback until after replacement.
    await page.evaluate(() => {
      const encode = HTMLCanvasElement.prototype.toBlob
      HTMLCanvasElement.prototype.toBlob = function (cb, type) {
        encode.call(this, blob => { window.resume = () => cb(blob) }, type)
      }
    })
    await click('image')
    await expect('waiting')
    await page.waitForFunction(() => !!window.resume)
    await click('open')
    await expect('event:denied')
    await page.evaluate(() => window.resume())
    assert.equal(await page.evaluate(() => urls.size), 0)
    await expect('event:denied')
    await page.evaluate(() => {
      HTMLCanvasElement.prototype.toBlob = () => {
        throw new DOMException('tainted', 'SecurityError')
      }
    })
    await click('inspect')
    await expect('denied')
    await click('image')
    await expect('event:denied')
    await download('text', 'note.txt')
    await page.evaluate(() => {
      const leave = persisted => window.dispatchEvent(
        new PageTransitionEvent('pagehide', { persisted }))
      leave(true)
      if (urls.size !== 1) throw Error('persisted page lost its URL')
      leave(false)
      leave(false)
      if (urls.size !== 0) throw Error('URL survived disposal')
    })
    assert.equal(downloads.length, 3)
    assert.deepEqual(errors, [])
    console.log(engine, 'file checks passed')
  } finally {
    await browser.close()
  }
}

;(async () => {
  for (const engine of ['chromium', 'webkit']) await run(engine)
})().catch(error => { console.error(error); process.exitCode = 1 })
