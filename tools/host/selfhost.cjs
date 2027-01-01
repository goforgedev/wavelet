// The compiler supplies its own source manifest. Keep the filesystem,
// child processes and verification of independently observed bytes here.
function selfhost(args, paths) {
  const fs = require('node:fs')
  const path = require('node:path')
  const os = require('node:os')
  const child = require('node:child_process')
  const hash = b => require('node:crypto').createHash('sha256').update(b).digest('hex')
  const usage = 'wvl selfhost (--self-check | --archive DIR) [--stages 1|2|3]'
  let stages, out, check = false
  if (args.length === 1 && ['-h','--help'].includes(args[0])) {
    console.log(usage)
    return 0
  }
  for(let i=0; i<args.length; i++) {
    const arg = args[i]
    if (arg === '--stages' && !stages && /^[123]$/.test(args[i+1]))
      stages = Number(args[++i])
    else if (arg === '--archive' && !out && args[i+1] && !args[i+1].startsWith('-'))
      out = path.resolve(args[++i])
    else if (arg === '--self-check' && !check) check = true
    else throw Error(usage)
  }
  if (check === Boolean(out)) throw Error(usage)
  stages ??= 3
  const exists = p => fs.lstatSync(p,{throwIfNoEntry:false})
  if (out && exists(out)) throw Error('archive already exists')
  const root = fs.realpathSync(exists('compiler/driver/kit.rs.wvl')
    ? process.cwd() : path.join(__dirname,'source'))
  const dir = fs.mkdtempSync(path.join(out ? path.dirname(out) : os.tmpdir(),'.wvl-rebuild-'))
  let keep = false
  try {
    const files = Object.create(null)
    function put(name,bytes,mode=0o644) {
      const file=path.join(dir,name)
      fs.mkdirSync(path.dirname(file),{recursive:true})
      fs.writeFileSync(file,bytes,{mode,flag:'wx'})
      files[name]=hash(bytes)
    }
    for(const name of new Set(paths)) {
      if(!/^(compiler|stdlib)\/(?:[A-Za-z0-9_-]+\/)*[A-Za-z0-9_.-]+\.wvl$/.test(name))
        throw Error('unexpected bootstrap input '+name)
      const file=path.join(root,name)
      if(!fs.lstatSync(file).isFile() || fs.realpathSync(file)!==file)
        throw Error('expected a regular bootstrap source '+name)
      put(name,fs.readFileSync(file))
    }
    put('seed.cjs',fs.readFileSync(__filename),0o755)
    const n=parseInt(files['seed.cjs'].slice(0,6),16)
    put('challenge.rs.wvl','module Challenge\nexport main\nfn twice(x:Int)->Int{x+x}\n'+
      'fn main()->Int{twice('+n+')+1}\n')
    const env={LANG:'C',TZ:'UTC',PATH:'',HOME:dir,WVL_STDLIB:path.join(dir,'stdlib')}
    function run(compiler,...params) {
      const r=child.spawnSync(process.execPath,['--stack-size=4000',compiler,...params],
        {cwd:dir,env,encoding:'utf8',maxBuffer:16777216})
      if(r.error)throw r.error
      if(r.status!==0)throw Error(r.stderr||'stage failed')
      return r.stdout
    }
    let previous='seed.cjs'
    const outputs=[]
    for(let stage=1;stage<=stages;stage++){
      const file='stage'+stage+'.cjs'
      run(previous,'rebuild','-o',file)
      const digest=hash(fs.readFileSync(path.join(dir,file)))
      if(outputs.length && digest!==outputs[0].digest)throw Error('compiler stages differ')
      const observed=run(file,'run','--entry','Challenge.main','challenge.rs.wvl')
      if(observed!==String(n*2+1)+'\n')throw Error('challenge failed')
      outputs.push({file,digest,answer:observed.trim()})
      previous=file
    }
    // Rebuild auto-formats staged sources. Record exactly the files kept.
    for(const name of Object.keys(files))files[name]=hash(fs.readFileSync(path.join(dir,name)))
    const report=JSON.stringify({schema:'wavelet.selfhost.1',node:process.version,
      seed:files['seed.cjs'],files,outputs,repeated:stages>1},null,2)+'\n'
    if(out){
      fs.writeFileSync(path.join(dir,'report.json'),report,{flag:'wx'})
      if(exists(out))throw Error('archive already exists')
      fs.renameSync(dir,out)
      keep=true
    }
    process.stdout.write(report)
    return 0
  }finally{
    if(!keep)fs.rmSync(dir,{recursive:true,force:true})
  }
}

module.exports = function install(host) {
  const anchor = "  if(args[0]==='check'||args[0]==='effects'){"
  const usage = '  wvl doctor [--check] [--json]'
  if(host.split(anchor).length!==2 || host.split(usage).length!==2)
    throw Error('unexpected selfhost frame')
  return host.replace(anchor, () =>
    "  if(args[0]==='selfhost')return ("+selfhost+")(args.slice(1),M['WaveletKit.bootstrap']());\n"+
    "  if(args[0]==='typecheck'){\n"+
    "    if(args.slice(1).some(x=>x.startsWith('-')&&!['-h','--help','--entry'].includes(x)))throw Error('expected typecheck [--entry Module.main] FILE... | DIR');\n"+
    "    args=['check',...args.slice(1)];\n  }\n"+anchor)
    .replace(usage,'  wvl selfhost (--self-check | --archive DIR) [--stages 1|2|3]\\n'+
      '  wvl typecheck [--entry Module.main] FILE... | DIR\\n'+usage)
}
