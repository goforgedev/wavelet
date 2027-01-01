// PATH and package discovery only. Do not execute another CLI to identify it.
module.exports = function doctor(args) {
  const path = require('node:path')
  const usage = 'wvl doctor [--check] [--json]'
  if (args.length === 1 && ['-h','--help'].includes(args[0])) {
    console.log(usage)
    return 0
  }
  if (new Set(args).size !== args.length ||
      args.some(a => !['--json','--check'].includes(a))) throw Error(usage)
  const active = fs.realpathSync(__filename)
  const version = M['WaveletKit.version']()
  const dirs = (process.env.PATH ?? '').split(path.delimiter)
  function identity(bin, file) {
    const real = fs.realpathSync(file)
    const dir = path.dirname(real)
    let name = '', tag = '', compiler = bin === 'wvl' ? real : ''
    // npm installations have the entry in the package root or in bin/.
    for (const root of [dir, path.dirname(dir)]) {
      try {
        const data = JSON.parse(fs.readFileSync(path.join(root,'package.json'),'utf8'))
        const entry = typeof data.bin === 'string' ? data.bin : data.bin?.[bin]
        if (typeof entry !== 'string' || fs.realpathSync(path.resolve(root,entry)) !== real) continue
        name = typeof data.name === 'string' ? data.name : ''
        tag = typeof data.version === 'string' ? data.version : ''
        if (name === '@goforgedev/lawspec' && bin === 'lawspec') {
          const resolve = require('node:module').createRequire(real).resolve
          compiler = fs.realpathSync(resolve('@goforgedev/wavelet/wvl.cjs'))
        }
        break
      } catch {}
    }
    const status = M['WaveletKit.installation'](bin,name,tag,compiler===active)
    return {file,real,name,version:tag,compiler,status}
  }
  function locate(bin) {
    const rows = []
    for (const dir of new Set(dirs)) {
      const file = path.resolve(dir,bin)
      try {
        fs.accessSync(file,fs.constants.X_OK)
        if (!fs.statSync(file).isFile()) continue
      } catch { continue }
      rows.push(identity(bin,file))
    }
    return rows
  }
  const commands = {wvl:locate('wvl'),lawspec:locate('lawspec')}
  const ok = Object.values(commands).every(entries => entries[0]?.status === 'active')
  const reference = process.env.WVL_REFERENCE || null
  const report = {active,version,node:process.version,commands,ok,reference}
  if (args.includes('--json')) console.log(JSON.stringify(report))
  else {
    console.log('Wavelet',version,active)
    if (reference) console.log('WVL_REFERENCE',reference)
    for (const [bin,entries] of Object.entries(commands)) {
      if (!entries.length) console.log(bin,'missing on PATH')
      entries.forEach(({file,name,version,status},i) =>
        console.log(bin,i?'later':'first',file,name,version,status))
    }
  }
  return args.includes('--check') && !ok ? 1 : 0
}
