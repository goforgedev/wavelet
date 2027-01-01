// Bind a fresh wvl up --emit directory offline. Keep main.tf.json intact.
import {parseArgs} from 'node:util'
import {readFileSync, readdirSync, writeFileSync, unlinkSync, lstatSync} from 'node:fs'
import {join} from 'node:path'

const names = ['target','environment','account','region','namespace','previous','max-resources']
const types = Object.fromEntries(names.map(key => [key,{type:'string'}]))
const encode = value => JSON.stringify(value,null,2)+'\n'
const plain = obj => obj !== null && typeof obj === 'object' && !Array.isArray(obj)
const validName = s => typeof s === 'string' && /^[a-z][a-z0-9]{0,19}$/.test(s)
const demand = (ok,msg) => { if (!ok) throw Error(msg) }
function read(file) {
  demand(lstatSync(file).isFile(),'expected a regular file')
  return readFileSync(file,'utf8')
}

function exported(dir, target) {
  const file = read(join(dir,'main.tf.json'))
  const {locals} = JSON.parse(file)
  const path = new URL('./host/cloud/'+target+'.tf.json',import.meta.url)
  const template = JSON.parse(readFileSync(path,'utf8'))
  demand(plain(locals) && file === encode({...template,locals}),
    'unexpected export, target or template revision')
  const {stack,topics,links} = locals
  demand(Object.keys(locals).sort().join() === 'links,stack,topics' &&
    validName(stack) && stack.length >= 3 && !stack.startsWith('goog'),
    'invalid stack')
  for (const table of [topics,links])
    demand(plain(table) && Object.keys(table).length > 0 &&
      Object.keys(table).length <= 16 && Object.keys(table).every(validName),
      'invalid topology')
  demand(Object.entries(topics).every(([name,id]) => name === id) &&
    Object.values(links).every(x => validName(x) && Object.hasOwn(topics,x)),
    'invalid topic or subscription')
  return {template,locals}
}

function review(dir, options) {
  const {target,account,environment,region,namespace} = options
  demand(['aws','gcp','azure'].includes(target),'expected target aws, gcp or azure')
  demand(environment && /^[a-z][a-z0-9]*$/.test(environment),'invalid environment')
  const {template,locals} = exported(dir,target)
  const prefix = locals.stack+'-'+environment
  const provider = Object.keys(template.provider)[0]
  const variables = {}
  const settings = {}
  const resource = {}
  let resources = 0
  for (const [kind,blocks] of Object.entries(template.resource)) {
    resource[kind] = {}
    for (const [label,block] of Object.entries(blocks)) {
      resource[kind][label] = {lifecycle:{prevent_destroy:true}}
      if (!block.for_each) resources++
      else {
        const keys = block.for_each === '${local.topics}' ? locals.topics :
          block.for_each === '${local.links}' ? locals.links : null
        demand(keys,'unknown resource fanout')
        resources += Object.keys(keys).length
      }
    }
  }
  const bound = options['max-resources']
  if (bound !== undefined) demand(/^\d+$/.test(bound) && resources <= BigInt(bound),
    'resource count exceeds approved maximum')
  const state = ['wavelet',target,account,prefix].join('-')
  if (target === 'aws') {
    demand(account && /^\d{12}$/.test(account),'invalid AWS account')
    demand(region && /^[a-z][a-z0-9-]+-\d+$/.test(region) && namespace === undefined,
      'expected AWS region only')
    demand(Object.keys(locals.links).every(k => prefix.length+1+k.length<=80),
      'scoped queue name too long')
    settings.allowed_account_ids = [account]
    settings.region = variables.region = region
  } else if (target === 'gcp') {
    demand(account && /^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(account),'invalid Google project')
    demand(region === undefined && namespace === undefined,'expected Google project only')
    demand(Object.keys({...locals.topics,...locals.links}).every(k => prefix.length+1+k.length<=255),
      'scoped Pub/Sub name too long')
    settings.project = variables.project_id = account
  } else {
    demand(account && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(account),
      'invalid Azure subscription')
    demand(region && /^[a-z][a-z0-9]*$/.test(region),'invalid Azure region')
    const ns = namespace+'-'+environment
    demand(namespace && /^[a-z][a-z0-9-]*$/.test(namespace) && !ns.includes('--') &&
      ns.length >= 6 && ns.length <= 50,'invalid scoped Service Bus namespace')
    settings.subscription_id = variables.subscription_id = account
    resource.azurerm_resource_group.stack.location = variables.region = region
    resource.azurerm_servicebus_namespace.stack.name = variables.namespace = ns
  }

  const scope = {target,account,environment,variables,resources,...locals}
  const override = {
    terraform:{backend:{local:{path:state+'.tfstate',workspace_dir:state+'.workspaces'}}},
    provider:{[provider]:settings},
    variable:Object.fromEntries(Object.entries(variables).map(([k,v])=>[k,{default:v}])),
    locals:{stack:prefix},
    resource
  }
  // OpenTofu forbids preconditions inside an override. Check variables
  // separately even though the actual destinations are fixed literals.
  const precondition = Object.keys(variables).map(k=>({
    condition:'${var.'+k+' == local.wavelet_scope.variables.'+k+'}',
    error_message:'Reviewed destination differs for '+k+'.'
  }))
  precondition.push({
    condition:'${local.links == local.wavelet_scope.links && local.topics == local.wavelet_scope.topics}',
    error_message:'Reviewed messaging topology changed.'
  })
  const guard = {locals:{wavelet_scope:scope},output:{wavelet_scope:{value:'${local.wavelet_scope}',precondition}}}
  return {scope, files:{'scope_override.tf.json':encode(override),'scope.tf.json':encode(guard)}}
}

function inspect(dir, options, check) {
  const {scope,files} = review(dir,options)
  const entries = readdirSync(dir)
  demand(!entries.some(n => /\.(?:tf|tofu)(?:\.json)?$/.test(n) &&
    n !== 'main.tf.json' && !Object.hasOwn(files,n)),'unexpected configuration')
  const existing = Object.keys(files).filter(n=>entries.includes(n))
  if (check || existing.length) {
    demand(existing.length === 2 &&
      Object.entries(files).every(([n,data])=>read(join(dir,n))===data),
      'missing or changed review')
  } else {
    demand(!entries.some(n=>n==='.terraform' || n.includes('.tfstate')),
      'scope a fresh export before initialization')
    const created = []
    try {
      for (const [name,data] of Object.entries(files)) {
        const file = join(dir,name)
        writeFileSync(file,data,{flag:'wx',mode:0o600})
        created.push(file)
      }
    } catch (e) {
      for (const path of created) unlinkSync(path)
      throw e
    }
  }
  return scope
}

try {
  const {values,positionals,tokens} = parseArgs({tokens:true,options:{...types,check:{type:'boolean'}},
    allowPositionals:true})
  const flags = tokens.filter(t=>t.kind==='option').map(t=>t.name)
  demand(flags.length===new Set(flags).size,'duplicate scope option')
  demand(positionals.length===1,'expected directory from wvl up --emit')
  const [dir] = positionals
  if (values.previous) {
    const before = inspect(values.previous,values,true)
    const after = exported(dir,values.target).locals
    demand(before.stack===after.stack,'stack replacement')
    for (const field of ['topics','links'])
      for (const [key,value] of Object.entries(before[field]))
        demand(after[field][key]===value,'removal or replacement of '+field+'.'+key)
  }
  console.log(JSON.stringify(inspect(dir,values,values.check)))
} catch (e) {
  console.error('Cloud scope: '+e.message)
  process.exitCode = 1
}
