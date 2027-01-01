// The local plan is data. Execute only the topology recomputed from source.
// A comparison under the store's exclusive lock closes the preview/open gap.
module.exports = function review(topology, state, preview, apply, port, grants, ttl) {
  const {DatabaseSync}=require('node:sqlite')
  const path=require('node:path')
  const canonical=p=>path.join(fs.realpathSync(path.dirname(p)),path.basename(p))
  const encode=data=>JSON.stringify(data,null,2)+'\n'
  const names=Object.keys(topology.topics).sort()
  const links=Object.entries(topology.links).sort()
  const target=[topology.stack,names,links]
  const fingerprint=JSON.stringify(target)
  const describe=([stack,topics,subscriptions])=>({
    stack,topics,subscriptions:Object.fromEntries(subscriptions)
  })
  let before=null, last=null
  if(fs.existsSync(state)) {
    const file=path.join(state,'queues.sqlite')
    if(!fs.lstatSync(state).isDirectory() || !fs.lstatSync(file).isFile())
      throw Error('expected a local queue state directory')
    const db=new DatabaseSync(file,{readOnly:true})
    try {
      db.exec('PRAGMA trusted_schema=OFF')
      const rows=db.prepare('SELECT * FROM stack LIMIT 2').all()
      if(rows.length!==1 || rows[0].schema_version!==1)
        throw Error('unrecognized queue state')
      before=rows[0].topology
      if(db.prepare("SELECT 1 FROM sqlite_master WHERE type='table' AND name='reviewed_plan'").get())
        last=db.prepare('SELECT body FROM reviewed_plan WHERE id=1').get()?.body
    } finally { db.close() }
  }
  function plan(previous) {
    if(previous!==null) {
      const {stack,topics,subscriptions}=previous
      if(stack!==topology.stack || !Array.isArray(topics) ||
         topics.some(t=>!names.includes(t)) ||
         Object.entries(subscriptions).some(([k,v])=>topology.links[k]!==v))
        throw Error('local plans refuse deletion, replacement or redirection')
    }
    return {format:'wavelet.local.plan.1',env:'local',state:canonical(state),
      port,grants:grants?canonical(grants):null,ttl,
      before:previous,after:describe(target)}
  }
  const previous=before===null?null:describe(JSON.parse(before))
  const current=plan(previous)
  if(preview) {
    if(canonical(preview)===current.state || canonical(preview)===current.grants)
      throw Error('plan collides with deployment path')
    fs.writeFileSync(preview,encode(current),{flag:'wx',mode:0o600})
    return
  }
  const stat=fs.lstatSync(apply)
  if(!stat.isFile() || stat.size>65536)throw Error('expected regular local plan')
  const raw=fs.readFileSync(apply,'utf8')
  // Permit repeating an already applied addition. Every target setting
  // must still match. Only the old, pre-addition inventory may differ.
  const replay=before===fingerprint && raw===last && raw!==encode(current)
  const expected=replay?plan(JSON.parse(raw).before):current
  if(raw!==encode(expected))throw Error('local plan drift: review a new plan')
  return {before,raw,replay}
}
