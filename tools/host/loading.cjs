// Node I/O patch for the pinned bootstrap host. Formatting policy stays in
// Wavelet. Compute the result from the same bytes used to discover imports.
function read(file) {
  if (!snapshot.has(file)) {
    const path = require('node:path')
    const absolute = path.resolve(file)
    const parts = absolute.split(path.sep)
    const source = M['Formatter.wavelet'](file)
    const library = path.resolve(process.env.WVL_STDLIB ||
      path.join(__dirname, 'source', 'stdlib')) + path.sep
    const installed = parts.includes('node_modules') || absolute.startsWith(library)
    const record = {original: headers.get(file)}
    const format = source && (!installed ||
      args[0] === 'rebuild' && !parts.includes('node_modules'))
    if (format && formatTransport(['--', file], false, true, record) !== 0)
      throw Error('formatting failed before ' + args[0] + ': ' + file)
    if (format && !fs.lstatSync(file).isFile())
      throw Error('expected regular source: ' + file)
    const data = fs.readFileSync(file)
    const expected = format ? record.result : record.original
    if (expected && !data.equals(expected))
      throw Error('source changed during resolution: ' + file)
    const decoder = new TextDecoder('utf-8', {fatal: true})
    snapshot.set(file, source
      ? Buffer.from(M['Formatter.logical'](decoder.decode(data))) : data)
  }
  return snapshot.get(file)
}

function commitFormats(changes, staged, child, path) {
  function state(c) {
    if (!fs.lstatSync(c.file, {throwIfNoEntry: false})?.isFile()) return 'other'
    const bytes = fs.readFileSync(c.file)
    if (bytes.equals(c.result)) return 'formatted'
    return bytes.equals(c.data) ? 'original' : 'other'
  }
  let index = ''
  for (const c of changes) {
    c.state = state(c)
    if (c.state === 'other' && !staged)
      throw Error('file changed during formatting: ' + c.name)
    if (staged) {
      const hash = child.execFileSync('git', ['hash-object', '-w', '--stdin'],
        {input: c.result, encoding: 'utf8'}).trim()
      index += c.mode.toString(8) + ' ' + hash + '\t' + c.name + '\0'
    }
  }
  function save(c, rollback = false) {
    const temp = path.join(path.dirname(c.file),
      '.wvl-' + process.pid + '-' + require('node:crypto').randomUUID())
    fs.writeFileSync(temp, rollback ? c.data : c.result, {flag: 'wx', mode: 0o600})
    try {
      fs.chmodSync(temp, fs.statSync(c.file).mode & 0o777)
      // Recheck after preparing the temporary file. Only this process's
      // replacements are eligible for rollback, never a peer's output.
      const current = state(c)
      if (rollback) {
        if (current !== 'formatted') return false
      } else {
        if (current === 'formatted') return false
        if (current !== 'original') throw Error('concurrent edit: ' + c.name)
      }
      fs.renameSync(temp, c.file)
      return true
    } finally {
      fs.rmSync(temp, {force: true})
    }
  }
  const saved = []
  try {
    for (const c of changes) {
      if (c.state === 'other')
        console.error('Formatting staged copy only, keeping unstaged edits in ' + c.name)
      else if (c.state === 'original' && save(c)) saved.push(c)
      else if (c.state === 'formatted' && state(c) !== 'formatted')
        throw Error('concurrent edit: ' + c.name)
    }
    if (index)
      child.execFileSync('git', ['update-index', '-z', '--index-info'],
        {input: Buffer.from(index)})
  } catch (e) {
    for (const c of saved)
      if (state(c) === 'formatted') save(c, true)
    throw e
  }
}

// Install the handlers before writing the first DevTools message. The child
// may exit before the parent writes, or leave a pipe open in a descendant.
function watchBrowser(browser, pending) {
  let failure, timer, head = '', tail = ''
  const report = reason => {
    if (failure) return
    clearTimeout(timer)
    const detail = (head + tail).replace(/[\x00-\x1f\x7f]+/g, ' ').trim()
    failure = Error('browser ' + reason + (detail ? ': ' + detail : ''))
    for (const reply of pending.values()) reply({error: failure})
    pending.clear()
  }
  const disconnected = () => {
    // Give stderr time to drain if a pipe error arrived before close.
    if (!timer && !failure)
      timer = setTimeout(() => report('debug pipe closed'), 200)
  }
  browser.stderr.setEncoding('utf8').on('data', chunk => {
    const n = 1024 - head.length
    head += chunk.slice(0, n)
    tail = (tail + chunk.slice(n)).slice(-2048)
  }).on('error', disconnected)
  browser.on('error', e => report('could not start: ' + e.message))
  browser.once('exit', disconnected)
  browser.once('close', (code, signal) => report('exited (' + (signal || code) + ')'))
  browser.stdio[3].on('error', disconnected)
  browser.stdio[4].on('error', disconnected).on('end', disconnected)
  return {
    alive() { if (failure) throw failure },
    timeout(method) { report('timeout ' + method) }
  }
}

module.exports = function loading(host) {
  function replace(old, current) {
    if (host.split(old).length !== 2)
      throw Error('unexpected bootstrap host at ' + old.slice(0, 48))
    host = host.replace(old, () => current)
  }
  function region(start, end, current) {
    const a = host.indexOf(start), b = host.indexOf(end, a)
    if (a < 0 || b < 0) throw Error('unexpected bootstrap boundaries: ' + start)
    replace(host.slice(a, b), current + '\n')
  }
  // These independent teaching apps ship in their own distribution.
  // Keep lessons/examples, which is part of the language distribution.
  replace("git('archive','--format=tar','-o',tar,commit);",
    "git('archive','--format=tar','-o',tar,commit,'--','.'," +
    "':(exclude)lessons/explore',':(exclude)lessons/contention');")
  region('  const read=file=>{', '  function browserBundle(', '  ' + read)
  region('    function selected(file){', '  const allViews=', '    const selected = read')
  replace('function formatTransport(args,spec=false,automatic=false){',
    'function formatTransport(args,spec=false,automatic=false,record){')
  replace('maxBuffer:128*1024*1024}):fs.readFileSync(file);',
    'maxBuffer:128*1024*1024}):(record?.original ?? fs.readFileSync(file));')
  replace('      if(stdout)process.stdout.write(result);',
    '      if(record)record.result=result;\n      if(stdout)process.stdout.write(result);')
  region("  const clean=c=>{", "  if(!automatic&&(files.size||!staged))",
    '  (' + commitFormats + ')(changes, staged, child, path)')
  replace("{stdio:['ignore','ignore','ignore','pipe','pipe']}",
    "{stdio:['ignore','ignore','pipe','pipe','pipe']}")
  replace('const binary=[process.env.WVL_CHROME,',
    'const binary=process.env.WVL_CHROME||[')
  replace("setTimeout(()=>{pending.delete(id);reject(Error('timeout '+method))},30000)",
    'setTimeout(()=>timeout(method),30000)')
  const start = '    const pending=new Map(),errors=[];'
  replace(start, start + '\n    const {alive, timeout} = (' + watchBrowser + ')(browser, pending)')
  replace('    function call(method,params={}){',
    '    function call(method,params={}){\n      alive();')
  replace('for(let i=0;i<600&&!ready;i++)await sleep(25);',
    'for(let i=0;i<600&&!ready;i++){alive();await sleep(25)}')
  replace("if(browser&&browser.exitCode===null){browser.kill();await Promise.race([new Promise(r=>browser.once('exit',r)),sleep(900)])}",
    `if(browser?.pid && browser.exitCode===null && browser.signalCode===null){
      await new Promise(resolve=>{
        const timer=setTimeout(()=>{browser.kill('SIGKILL');resolve()},900);
        browser.once('exit',()=>{clearTimeout(timer);resolve()});
        browser.kill();
      })
    }`)
  return host
}
