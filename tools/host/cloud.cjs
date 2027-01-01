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

async function serve(topology, port, worker, directory, ttl, state, openStore, reviewed) {
  const create=reviewed?.before===null
  let store=state&&!create?openStore(state,topology,reviewed):null
  const {randomBytes,timingSafeEqual}=require('node:crypto')
  const path=require('node:path')
  const grants=new Map()
  let bindings
  const content=['','application/octet-stream','application/json']
  const max=65536
  const encoded=4*Math.ceil(max/3)
  let owned=false, expires=0
  function renew() {
    expires=ttl?performance.now()+ttl*1000:Infinity
  }
  function allowed(key, value) {
    if(!directory)return true
    const token=grants.get(key)
    if(!token||performance.now()>=expires)return false
    const supplied=Buffer.from(value||'')
    const expected=Buffer.from('Bearer '+token)
    return supplied.length===expected.length&&timingSafeEqual(supplied,expected)
  }
  function rotate() {
    if(stopped)return
    try {
      // Install each complete file before admitting further broker traffic.
      // A partial rotation retires the whole broker and every active grant.
      for(const name of grants.keys()) {
        const token=randomBytes(32).toString('hex')
        const file=path.join(directory,name)
        const current=fs.lstatSync(file)
        if(!current.isFile()||current.size!==64||
           fs.readFileSync(file,'utf8')!==grants.get(name))
          throw Error('refusing to replace a changed grant file')
        const next=file+'.'+randomBytes(12).toString('hex')
        fs.writeFileSync(next,token,{mode:0o600,flag:'wx'})
        try { fs.renameSync(next,file) }
        catch(err) { fs.unlinkSync(next); throw err }
        grants.set(name,token)
      }
      renew()
    } catch(err) { stop(err) }
  }
  function describe(base) {
    if (directory) {
      fs.mkdirSync(directory,{mode:0o700})
      owned=true
    }
    const paths={}
    const message=[
      {},
      {type:'string',format:'binary',maxLength:max},
      {type:'string',contentEncoding:'base64',maxLength:encoded}
    ]
    for(const [collection,items] of [['topics',topology.topics],
                                     ['subscriptions',topology.links]]) {
      const publish=collection==='topics'
      for(const name of Object.keys(items)) {
        const key=collection+'-'+name
        const op=publish?'publish':'receive'
        const token=directory?randomBytes(32).toString('hex'):null
        if (directory) {
          fs.writeFileSync(path.join(directory,key),token,{mode:0o600,flag:'wx'})
          grants.set(key,token)
        }
        for(const v of [1,2]) {
          const media={[content[v]]:{schema:message[v]}}
          const responses={
            403:{description:'Denied'},429:{description:'Busy'},
            415:{description:'Unexpected content type'}
          }
          if(publish)responses[202]={description:'Accepted'}
          else {
            responses[200]={description:'Oldest message',content:media}
            responses[204]={description:'Empty'}
          }
          const post={operationId:op+'_'+name+'_v'+v,responses,
            'x-wavelet-topic':items[name], 'x-wavelet-grant':directory?key:null}
          if(publish)post.requestBody={required:true,content:media}
          if(publish&&store) {
            post.parameters=[{name:'Idempotency-Key',in:'header',
              schema:{type:'string',pattern:'^[A-Za-z0-9._-]{1,128}$'}}]
            responses[409]={description:'Key conflict or no subscribers'}
          }
          paths['/v'+v+'/'+collection+'/'+name]={post}
        }
      }
    }
    const api={openapi:'3.1.0',info:{title:topology.stack,version:'2.0.0'},
      servers:[{url:base}],paths,'x-wavelet-max-bytes':max}
    if(directory){
      api.components={securitySchemes:{grant:{type:'http',scheme:'bearer'}}}
      api.security=[{grant:[]}]
    }
    bindings=JSON.stringify(api)
    renew()
    if(directory)process.on('SIGHUP',rotate)
  }
  function cleanup() {
    if(!owned)return
    owned=false
    process.off('SIGHUP',rotate)
    for(const [name,token] of grants) {
      const file=path.join(directory,name)
      try {
        const current=fs.lstatSync(file)
        if(current.isFile()&&current.size===64&&fs.readFileSync(file,'utf8')===token)
          fs.unlinkSync(file)
      } catch {}
    }
    grants.clear()
    try {fs.rmdirSync(directory)} catch {}
  }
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
    cleanup()
    if(store)store.close()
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
    const w = {child, name, pending, topic, depth:0}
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
    if(store)for(const bytes of store.restore(name)) {
      await send(w,bytes)
      w.depth++
    }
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
      if (req.method==='GET' && req.url==='/bindings') {
        res.setHeader('Content-Type','application/json')
        return end(200,bindings)
      }
      if (req.method!=='POST') return end(405)
      const route=/^\/(?:v([12])\/)?(topics|subscriptions)\/([a-z][a-z0-9]*)$/.exec(req.url)
      if (!route) return end(404)
      const [,version,kind,name]=route
      const v=Number(version||1)
      const key=kind+'-'+name
      if(!allowed(key,req.headers.authorization))return end(403)
      const receive=kind==='subscriptions'
      const request=req.headers['idempotency-key']
      if(request!==undefined&&(receive||!store||!/^[A-Za-z0-9._-]{1,128}$/.test(request)))
        return end(400)
      const type=req.headers['content-type']
      if((!receive||type)&&type!==content[v])return end(415)
      const parts=[]
      let size=0
      for await (const chunk of req) {
        size+=chunk.length
        if (size>(v===1?max:encoded+2)) return end(413)
        parts.push(chunk)
      }
      // A caller may finish uploading after expiration or a rotation.
      if(!allowed(key,req.headers.authorization))return end(403)
      if (receive) {
        const w=workers.get(name)
        if (!w) return end(404)
        if (size) return end(400)
        if (!w.depth) return end(204)
        if (w.pending.size>=128) return end(429)
        if(store)store.remove(name)
        w.depth--
        const value=await send(w,null)
        res.setHeader('Content-Type',content[v])
        return end(200,v===1?value:JSON.stringify(value.toString('base64')))
      }
      if (!Object.hasOwn(topology.topics,name)) return end(404)
      const targets=[...workers.values()].filter(w=>w.topic===name)
      if (!targets.length) return end(409)
      let bytes=Buffer.concat(parts)
      if(v===2) {
        // Only a canonical JSON string with padded base64, including "".
        const json=bytes.toString('utf8')
        bytes=Buffer.from(json.slice(1,-1),'base64')
        if(JSON.stringify(bytes.toString('base64'))!==json)return end(400)
        if(bytes.length>max)return end(413)
      }
      // Reserve all destinations before handing bytes to any one worker.
      const full=targets.some(w=>w.depth>=64 || w.pending.size>=128)
      if(store) {
        const result=store.publish(name,targets,bytes,request,full)
        if(result)return end(result)
      } else if(full)return end(429)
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
    const url='http://127.0.0.1:'+broker.address().port
    describe(url)
    // A reviewed creation starts empty. Avoid creating any state until
    // worker launch, port binding and grant creation have all succeeded.
    if(create)store=openStore(state,topology,reviewed)
    if(store)store.activate()
    console.log(JSON.stringify({url,
      ...topology, workers:Object.fromEntries([...workers].map(([k,w])=>[k,w.child.pid]))}))
    return 0
  } catch (err) {
    console.error('Wavelet:',err.message)
    stop(err)
    return 1
  }
}

async function up(args, entry, templates, serve, worker, openStore, review) {
  const path=require('node:path'), os=require('node:os')
  const usage='wvl up --local [DIR] [--port PORT] [--state DIR [--plan NEW_FILE | --apply FILE]] [--grants NEW_DIR [--grant-ttl SECONDS]] [--check]\n'+
    'wvl up --env local|aws|gcp|azure [DIR] [--check | --emit DIR]\n'+
    'Cloud environments export OpenTofu JSON only. No cloud apply.'
  if (args.length===1 && ['--help','-h'].includes(args[0])) {
    console.log(usage)
    return 0
  }
  const fail=()=>{throw Error(usage)}
  let env, dir, dest, port, grants, ttl, state, preview, apply, check=false
  const take=()=>{if(!args[0]||args[0].startsWith('-'))fail();return args.shift()}
  while(args.length) {
    const a=args.shift()
    if (a==='--env' && !env) env=take()
    else if (a==='--local' && !env) env='local'
    else if (a==='--plan' && !preview) preview=path.resolve(take())
    else if (a==='--apply' && !apply) apply=path.resolve(take())
    else if (a==='--state' && !state) state=path.resolve(take())
    else if (a==='--grant-ttl' && !ttl) ttl=take()
    else if (a==='--grants' && !grants) grants=path.resolve(take())
    else if (a==='--port' && port===undefined) port=take()
    else if ((a==='--emit'||a==='-o') && !dest) dest=take()
    else if (a==='--check' && !check) check=true
    else if (!a.startsWith('-') && !dir) dir=a
    else fail()
  }
  if (!env || !(env==='local'||Object.hasOwn(templates,env))) fail()
  if ((preview||apply)&&(!state||(preview&&apply))) fail()
  if (state&&(env!=='local'||check||state===grants)) fail()
  if (ttl && (!grants||!/^[1-9]\d{0,4}$/.test(ttl)||Number(ttl)>86400)) fail()
  if (grants && (env!=='local'||check)) fail()
  if (grants && fs.existsSync(grants)) throw Error('grant directory already exists')
  if (check && (port || dest)) fail()
  if (env==='local' ? dest : port||(!dest&&!check)) fail()
  if (port && (!/^\d{1,5}$/.test(port)|| Number(port)>65535)) fail()
  const root=path.resolve(dir||'.')
  const found=fs.readdirSync(root).filter(f=>/^infra(?:\.(?:rs|py|ml|ex|logo|lisp|law|java))?\.wvl$/.test(f))
  if (found.length!==1) throw Error('expected one infra.wvl or infra.FORM.wvl in '+root)
  const source=path.join(root,found[0])
  if (!fs.lstatSync(source).isFile()) throw Error('expected regular infrastructure file')
  if (dest && fs.existsSync(dest)) throw Error('output already exists: '+dest)
  if (!check && !preview && formatTransport(['--',source],false,true)!==0)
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
  if (env==='local') {
    const reviewed=(preview||apply)?review(plan,state,preview,apply,
      Number(port||0),grants,Number(ttl||0)):null
    if(preview) {
      console.log('Wrote local plan to '+preview+' (no resources deployed)')
      return 0
    }
    return serve(plan,Number(port||0),worker,grants,Number(ttl||0),state,openStore,reviewed)
  }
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
  const store=require("./cloud/state.cjs")
  const review=require("./cloud/review.cjs")
  const templates=Object.fromEntries(['aws','gcp','azure'].map(env=>
    [env,require('./cloud/'+env+'.tf.json')]))
  const dispatch='function transport(args) {'
  const help='  wvl doctor [--check] [--json]'
  if (host.split(dispatch).length!==2 || host.split(help).length!==2)
    throw Error('unexpected infrastructure host frame')
  return host.replace(dispatch,()=>dispatch+"\n  if(args[0]==='up')return ("+
    up+")(args.slice(1),"+JSON.stringify(entry)+","+JSON.stringify(templates)+","+serve+","+inbox+","+store+","+review+");")
    .replace(help,'  wvl up --local | --env ENV [DIR] [--check | --emit DIR]\\n'+help)
}
