// Release engineering only. Development kits can continue to bootstrap
// while qualification is open. No Python or cloud access is required.
function qualify(graph) {
  const nodes=new Map(graph.map(t=>[t.key,t]))
  if(nodes.size!==graph.length)throw Error('duplicate release gate')
  const seen=new Set(), visiting=new Set(), pending=[]
  function visit(key) {
    if(seen.has(key))return
    const node=nodes.get(key)
    if(!node || !Array.isArray(node.needs) || visiting.has(key))
      throw Error('invalid release dependency: '+key)
    visiting.add(key)
    for(const dep of node.needs)visit(dep)
    visiting.delete(key)
    seen.add(key)
    if(node.done!==true)pending.push(key)
  }
  visit('prodEvidence')
  const required=graph.filter(t=>t.release==='1.0').map(t=>t.key)
  for(const key of ['language1','commonLibrary','cloud1','operational1',...required])
    if(!seen.has(key))throw Error('detached production gate: '+key)
  if(pending.length)throw Error('production qualification incomplete: '+pending.sort().join(', '))
}

module.exports = function install(host) {
  const anchor = "  if(v!==from)throw Error('source is '"
  if(host.split(anchor).length!==2)throw Error('unexpected release frame')
  return host.replace(anchor,()=>`  if(!v.startsWith('0.')&&!v.includes('-'))
    (${qualify})(JSON.parse(fs.readFileSync(path.join(root,'docs/roadmap/frontier.json'),'utf8')));
`+anchor)
}
