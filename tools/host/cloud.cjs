// The project supplies pure Wavelet topology. This host owns only file,
// provider-template and local process/HTTP boundaries.
function inbox() {
  const queue = []
  process.on('disconnect', () => process.exit(0))
  process.on('message', ({id, bytes}) => {
    if (bytes !== null) queue.push(bytes)
    process.send({id, value:bytes === null ? queue.shift() : true})
  })
  process.send({id:0})
}

async function serve(topology, port, worker) {
  const http = require('node:http')
  const {spawn} = require('node:child_process')
  const {once} = require('node:events')
  const workers = new Map()
  const broker = http.createServer({requestTimeout:15000}, handle)
  let stopped = false, serial = 0
  function stop(err) {
    if (stopped) return
    stopped = true
    if (err) {
      console.error('Wavelet:',err.message)
      process.exitCode = 1
    }
    broker.close()
    broker.closeAllConnections()
    for (const {child, pending} of workers.values()) {
      for (const {reject} of pending.values()) reject(Error('stopped'))
      pending.clear()
      child.kill()
    }
  }
  async function start(name, topic) {
    const child = spawn(process.execPath,['-e','('+worker+')()'],{
      serialization:'advanced', stdio:['ignore','ignore','inherit','ipc'],
      env:{}
    })
    const pending = new Map()
    const w = {child, pending, topic, depth:0}
    workers.set(name,w)
    child.once('error',stop)
    child.once('exit',()=>stop(Error('subscription stopped: '+name)))
    child.on('message', ({id,value})=>{
      const call = pending.get(id)
      if (!call) return
      pending.delete(id)
      call.resolve(value)
    })
    await new Promise((resolve,reject)=>pending.set(0,{resolve,reject}))
  }
  function send(w, bytes) {
    const id=++serial
    return new Promise((resolve,reject)=>{
      w.pending.set(id,{resolve,reject})
      w.child.send({id,bytes},err=>{if(err)stop(err)})
    })
  }
  async function handle(req,res) {
    const end=(status,value)=>{res.writeHead(status);res.end(value)}
    try {
      if (req.headers.origin || req.headers.host!=='127.0.0.1:'+broker.address().port)
        return end(403)
      if (req.method==='GET' && req.url==='/health') return end(200,'ready')
      if (req.method!=='POST') return end(405)
      if (req.headers['content-type']!=='application/octet-stream') return end(415)
      const route=/^\/(topics|subscriptions)\/([a-z][a-z0-9]*)$/.exec(req.url)
      if (!route) return end(404)
      const [,kind,name]=route
      const parts=[]
      let size=0
      for await (const chunk of req) {
        size+=chunk.length
        if (size>65536) return end(413)
        parts.push(chunk)
      }
      if (kind==='subscriptions') {
        const w=workers.get(name)
        if (!w) return end(404)
        if (size) return end(400)
        if (!w.depth) return end(204)
        if (w.pending.size>=128) return end(429)
        w.depth--
        const value=await send(w,null)
        res.setHeader('Content-Type','application/octet-stream')
        return end(200,value)
      }
      if (!Object.hasOwn(topology.topics,name)) return end(404)
      const targets=[...workers.values()].filter(w=>w.topic===name)
      if (!targets.length) return end(409)
      // Reserve all destinations before handing bytes to any one worker.
      if (targets.some(w=>w.depth>=64 || w.pending.size>=128)) return end(429)
      const bytes=Buffer.concat(parts)
      for (const w of targets) w.depth++
      await Promise.all(targets.map(w=>send(w,bytes)))
      end(202)
    } catch (e) {
      if (req.aborted || stopped) return
      stop(e)
    }
  }
  for (const signal of ['SIGINT','SIGTERM']) process.once(signal,()=>stop())
  try {
    await Promise.all(Object.entries(topology.links).map(([k,v])=>start(k,v)))
    if (stopped) return 1
    broker.listen(port,'127.0.0.1')
    await once(broker,'listening')
    if (stopped) return 1
    console.log(JSON.stringify({url:'http://127.0.0.1:'+broker.address().port,
      ...topology, workers:Object.fromEntries([...workers].map(([k,w])=>[k,w.child.pid]))}))
    return 0
  } catch (err) {
    stop(err)
    return 1
  }
}

async function up(args, entry, templates, serve, worker) {
  const path=require('node:path'), os=require('node:os')
  const usage='wvl up --local [DIR] [--port PORT] [--check]\n'+
    'wvl up --env local|aws|gcp|azure [DIR] [--check | --emit DIR]\n'+
    'Cloud environments export OpenTofu JSON only. No cloud apply.'
  if (args.length===1 && ['--help','-h'].includes(args[0])) {
    console.log(usage)
    return 0
  }
  const fail=()=>{throw Error(usage)}
  let env, dir, dest, port, check=false
  const take=()=>{if(!args[0]||args[0].startsWith('-'))fail();return args.shift()}
  while(args.length) {
    const a=args.shift()
    if (a==='--env' && !env) env=take()
    else if (a==='--local' && !env) env='local'
    else if (a==='--port' && port===undefined) port=take()
    else if ((a==='--emit'||a==='-o') && !dest) dest=take()
    else if (a==='--check' && !check) check=true
    else if (!a.startsWith('-') && !dir) dir=a
    else fail()
  }
  if (!env || !(env==='local'||Object.hasOwn(templates,env))) fail()
  if (check && (port || dest)) fail()
  if (env==='local' ? dest : port||(!dest&&!check)) fail()
  if (port && (!/^\d{1,5}$/.test(port)|| Number(port)>65535)) fail()
  const root=path.resolve(dir||'.')
  const found=fs.readdirSync(root).filter(f=>/^infra\.(rs|py|ml|ex|logo|lisp|law)\.wvl$/.test(f))
  if (found.length!==1) throw Error('expected one infra.FORM.wvl in '+root)
  const source=path.join(root,found[0])
  if (!fs.lstatSync(source).isFile()) throw Error('expected regular infrastructure file')
  if (dest && fs.existsSync(dest)) throw Error('output already exists: '+dest)
  if (!check && formatTransport(['--',source],false,true)!==0)
    throw Error('infrastructure formatting failed')
  const temp=fs.mkdtempSync(path.join(os.tmpdir(),'wavelet-up-'))
  let lines
  try {
    const files=[path.join(libraryPath(),'cloud/stack.rs.wvl'),source]
      .map(f=>{const to=path.join(temp,path.basename(f));fs.copyFileSync(f,to);return to})
    const bridge=path.join(temp,'entry.rs.wvl')
    fs.writeFileSync(bridge,entry)
    const result=require('node:child_process').spawnSync(process.execPath,
      ['--stack-size=4000',__filename,'exec','CloudEntry.main',...files,bridge],
      {cwd:temp,encoding:'utf8',timeout:30000,maxBuffer:65536,
       env:{WVL_STDLIB:path.resolve(libraryPath()),WVL_REFERENCE:path.join(temp,'disabled')}})
    if (result.error || result.status!==0)
      throw result.error||Error(result.stderr.trim()||'failed to build topology')
    lines=result.stdout.trimEnd().split('\n')
  } finally {fs.rmSync(temp,{recursive:true,force:true})}
  const [schema,stack,...extra]=lines.shift().split('\t')
  const valid=s=>typeof s==='string'&&/^[a-z][a-z0-9]{0,19}$/.test(s)
  if (schema!=='wavelet.cloud.1' || !valid(stack) || extra.length)
    throw Error(schema.startsWith('error:')?schema:'invalid infrastructure schema')
  const topics=Object.create(null), links=Object.create(null)
  for (const row of lines) {
    const [kind,name,source,...extra]=row.split('\t')
    if (!valid(name)||extra.length)throw Error('invalid resource name')
    if (kind==='topic' && !source && !topics[name]) topics[name]=name
    else if (kind==='subscription' && topics[source] && !links[name]) links[name]=source
    else throw Error('invalid infrastructure edge')
  }
  for (const table of [topics,links])
    if (!Object.keys(table).length || Object.keys(table).length>16) fail()
  const plan={stack,topics,links}
  if (check) {console.log(JSON.stringify({env,...plan}));return 0}
  if (env==='local') return serve(plan,Number(port||0),worker)
  const config={...templates[env],locals:plan}
  const out=path.resolve(dest)
  fs.mkdirSync(out,{mode:0o700})
  try {
    fs.writeFileSync(path.join(out,'main.tf.json'),JSON.stringify(config,null,2)+'\n',
      {flag:'wx',mode:0o600})
  } catch (e) { try {fs.rmdirSync(out)} catch {} throw e }
  console.log('Exported '+env+' to '+out+' (no resources deployed)')
  return 0
}

module.exports=function install(host) {
  const fs=require('node:fs')
  const entry=fs.readFileSync(__dirname+'/cloud/entry.rs.wvl','utf8')
  const templates=Object.fromEntries(['aws','gcp','azure'].map(env=>
    [env,require('./cloud/'+env+'.tf.json')]))
  const dispatch='function transport(args) {'
  const help='  wvl doctor [--check] [--json]'
  if (host.split(dispatch).length!==2 || host.split(help).length!==2)
    throw Error('unexpected infrastructure host frame')
  return host.replace(dispatch,()=>dispatch+"\n  if(args[0]==='up')return ("+
    up+")(args.slice(1),"+JSON.stringify(entry)+","+JSON.stringify(templates)+","+serve+","+inbox+");")
    .replace(help,'  wvl up --local | --env ENV [DIR] [--check | --emit DIR]\\n'+help)
}
