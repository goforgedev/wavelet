// Only the JSON and file boundary lives here. The same compiled Wavelet
// modules implement checking, normalization and proof construction in
// the installed compiler and in the standalone CommonJS worker.
function kernelBoundary(M) {
  function decode(xs) {
    if (!Array.isArray(xs) || typeof xs[0] !== 'string') throw Error('malformed term')
    const tag = xs[0]
    if (tag === 'var' || tag === 'U') {
      const n = xs[1]
      if (xs.length !== 2 || !Number.isSafeInteger(n) || n < 0 ||
          n >= Number.MAX_SAFE_INTEGER) throw Error('malformed index')
      return M['KernelTerm.Term'](tag, BigInt(n), [])
    }
    if (xs.length > 7) throw Error('malformed term')
    return M['KernelTerm.nary'](tag, xs.slice(1).map(decode))
  }
  function encode([, tag, index, children]) {
    if (tag === 'U' || tag === 'var') {
      if (index < 0n || index > BigInt(Number.MAX_SAFE_INTEGER)) throw Error('index overflow')
      return [tag, Number(index)]
    }
    return [tag, ...children.map(encode)]
  }
  function value([, v, problem]) {
    if (problem) throw Error(problem)
    return encode(v)
  }
  function job({term, type, mode = 'check', fuel = 300000}) {
    if (!Number.isSafeInteger(fuel) || fuel < 0 || fuel > 10000000)
      throw Error('invalid budget')
    const budget = BigInt(fuel), t = decode(term)
    if (mode === 'check')
      return {ok:true, value:value(M['Kernel.check'](t, decode(type), budget))}
    if (mode === 'infer' || mode === 'normalize')
      return {ok:true, value:value(M['Kernel.' + mode](t, budget))}
    if (mode !== 'identity') throw Error('unknown kernel command')
    // Validate closure before putting the function under a proof binder.
    value(M['Kernel.check'](t, decode(['pi', ['Bool'], ['Bool']]), budget))
    const proof = M['KernelReplay.identity_proof'](t)
    const claim = M['KernelReplay.identity_claim'](t)
    return {ok:true, value:value(M['Kernel.check'](proof, claim, budget)),
      declaration:{term:encode(proof), type:encode(claim)}}
  }
  function run(request) {
    try { return job(request) }
    catch (e) { return {ok:false, error:e instanceof RangeError ? 'term exceeds nesting limit' : e.message} }
  }
  return {run, decode, value}
}

// The pinned ABI prefix supplies runtime primitives. Include only the
// generated kernel definitions. There is no compiler or CLI dispatch.
function kernelWorker(boundary) {
  const marker = '\n// WAVELET-BEGIN\n'
  const source = fs.readFileSync(__filename, 'utf8')
  const head = source.indexOf(marker)
  if (head < 0) throw Error('missing runtime prefix')
  const lines = [source.slice(0, head)]
  for (const [name, fn] of Object.entries(M)) {
    if (/^Kernel(Term|Reduce|Replay)?\./.test(name)) {
      lines.push('M[' + JSON.stringify(name) + ']=' + fn.toString() + ';')
    }
  }
  lines.push('module.exports=(' + boundary.toString() + ')(M).run;',
    'if(require.main===module){',
    '  const input=new TextDecoder("utf-8",{fatal:true}).decode(fs.readFileSync(0));',
    '  const jobs=JSON.parse(input);',
    '  if(!Array.isArray(jobs))throw Error("expected an array of kernel jobs");',
    '  console.log(JSON.stringify(jobs.map(module.exports)));',
    '}', '')
  return lines.join('\n')
}

function kernelCommand(args, boundary, emit) {
  const usage = 'wvl kernelcheck [--infer | --normalize | --replay RECEIPT] FILE...\n' +
    'wvl kernelcheck --emit-js NEWFILE'
  if (args.length === 1 && ['-h','--help'].includes(args[0])) {
    console.log(usage)
    return 0
  }
  if (args[0] === '--emit-js' && args.length === 2 && !args[1].startsWith('-')) {
    fs.writeFileSync(args[1], emit(boundary), {flag:'wx'})
    return 0
  }
  let mode = 'check', receipt
  const files = []
  for (let i=0; i<args.length; i++) {
    const arg = args[i]
    if (arg === '--') { files.push(...args.slice(i+1)); break }
    if (!arg.startsWith('-')) { files.push(arg); continue }
    if (mode !== 'check' || receipt !== undefined) throw Error(usage)
    if (arg === '--replay' && args[i+1] && !args[i+1].startsWith('-')) receipt = args[++i]
    else if (arg === '--infer' || arg === '--normalize') mode = arg.slice(2)
    else throw Error(usage)
  }
  if (!files.length) throw Error(usage)
  const codec = boundary(M)
  const digest = x => require('node:crypto').createHash('sha256')
      .update(JSON.stringify(x)).digest('hex')
  function read(file) {
    const text = new TextDecoder('utf-8',{fatal:true}).decode(fs.readFileSync(file))
    // Reject ambiguous objects, including escaped duplicate keys. The
    // JSON parser separately enforces the full token and nesting grammar.
    const keys = []
    for (const [token] of text.matchAll(/"(?:[^"\\]|\\.)*"\s*:?|[{}]/gs)) {
      if (token === '{') keys.push(new Set())
      else if (token === '}') keys.pop()
      else if (token.endsWith(':') && keys.length) {
        const key = JSON.parse(token.slice(0,-1))
        const seen = keys.at(-1)
        if (seen.has(key)) throw Error(file + ': duplicate JSON key')
        seen.add(key)
      }
    }
    return JSON.parse(text, (k,v,ctx) => {
      if (typeof v === 'number' && ctx?.source && !/^\d+$/.test(ctx.source))
        throw Error(file + ': expected a natural index')
      return v
    })
  }
  function canonical(x) {
    return JSON.stringify(x, (_,v) => v && typeof v === 'object' && !Array.isArray(v)
      ? Object.fromEntries(Object.keys(v).sort().map(k => [k,v[k]])) : v)
  }
  const inputs = files.map(source => {
    const d = read(source)
    if (!d || Object.keys(d).sort().join(',') !== 'term,type')
      throw Error(source + ': expected exactly term and type')
    return d
  })
  const declarations = inputs.map(({term,type},i) =>
    ({source:files[i],term:digest(term),type:digest(type)}))
  const report = {schema:'wavelet.kernel.1',trust:'kernel-checked',declarations}
  const saved = receipt === undefined ? null : read(receipt)
  const prior = canonical(saved), fresh = canonical(report)
  for (const [i,d] of inputs.entries()) {
    try {
      if (receipt !== undefined) {
        const expected = saved?.declarations?.[i]
        codec.value(M['KernelReplay.replay'](codec.decode(d.term),codec.decode(d.type),
          saved?.trust,prior,fresh,declarations[i].term,declarations[i].type,
          expected?.term,expected?.type,300000n))
      } else {
        const checked = codec.run(d)
        if (!checked.ok) throw Error(checked.error)
        if (mode !== 'check') {
          const result = codec.run({term:d.term,mode})
          if (!result.ok) throw Error(result.error)
          declarations[i][mode] = result.value
        }
      }
    } catch (e) { throw Error(files[i] + ': ' + e.message) }
  }
  console.log(JSON.stringify(report,null,2))
  return 0
}

module.exports = function install(host) {
  const dispatch = 'function transport(args) {'
  const help = '  wvl doctor [--check] [--json]'
  if (host.split(dispatch).length !== 2 || host.split(help).length !== 2)
    throw Error('unexpected kernelcheck host frame')
  return host.replace(dispatch, () => dispatch + '\n' +
    "  if(args[0]==='kernelcheck')return ("+kernelCommand+")(args.slice(1),"+kernelBoundary+","+kernelWorker+");")
    .replace(help, '  wvl kernelcheck [--infer | --normalize | --replay RECEIPT] FILE...\\n'+
        '  wvl kernelcheck --emit-js NEWFILE\\n'+help)
}
