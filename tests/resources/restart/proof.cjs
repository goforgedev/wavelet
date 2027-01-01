// Symbolically execute only the generated scalar definitions. Treat each
// recursive call as an induction step with explicit proof obligations.
const assert = require('node:assert/strict')
const {spawnSync} = require('node:child_process')
const {readFileSync} = require('node:fs')
const {parse} = require('acorn')

const top = '9223372036854775807'
const range = x => '(<= (- 9223372036854775808) ' + x + ' ' + top + ')'
const ops = new Map(Object.entries({'===':'=', '>':'>', '>=':'>=', '<=':'<=',
  '<':'<', '&&':'and', '||':'or', '+':'+', '-':'-', '/':'div'}))
const term = (op,...values) => '(' + [op,...values].join(' ') + ')'
const and = (...args) => term('and', ...args)
const eq = (a,b) => term('=',a,b)
const defs = new Map()
function nameOf(e) {
  assert(e.type === 'MemberExpression' && e.computed && e.object.name === 'M')
  const [,key] = /^(?:ReceiptSearch|ReceiptWindow|Outbox|RequestIdentity|OutboxAdmission)\.(\w+)$/.exec(e.property.value)
  return key
}
const trees = process.argv.slice(2).map(file => parse(readFileSync(file, 'utf8'),
  {ecmaVersion:2022, sourceType:'module'}))
const contracts = new Set(['search','completedThrough','windowEnd'])
for (const {expression:e} of trees.flatMap(tree => tree.body)) {
  if (e?.type !== 'AssignmentExpression' || e.left.object?.name !== 'M') continue
  const k = nameOf(e.left)
  const fn = e.right
  assert(!defs.has(k) && e.operator === '=' &&
    fn.type === 'ArrowFunctionExpression' && !fn.async)
  defs.set(k, fn)
}
assert.equal(defs.size, 16)
let checks, calls, reads, root
function requireOn(path, predicate) {
  checks.push(term('=>', path, predicate))
}
function invoke(key,args,path='true',depth=0) {
  const fn = defs.get(key)
  assert(fn && depth < 8 && args.length === fn.params.length)
  const env = new Map(fn.params.map((p,i) => {
    assert.equal(p.type,'Identifier')
    return [p.name,args[i]]
  }))
  const code = fn.body.body
  let guards = 0
  for (const stmt of code.slice(0,-1)) {
    if (stmt.type === 'IfStatement') {
      assert(!stmt.alternate && stmt.consequent.type === 'ThrowStatement')
      requireOn(path, term('not', visit(stmt.test,path)))
      ++guards
    } else {
      assert(stmt.type === 'VariableDeclaration' && stmt.kind === 'const' &&
        stmt.declarations.length === 1)
      const {id, init} = stmt.declarations[0]
      assert(id.type === 'Identifier' && !env.has(id.name))
      env.set(id.name,visit(init,path))
    }
  }
  assert.equal(guards, Number(contracts.has(key)))
  assert.equal(code.at(-1).type, 'ReturnStatement')
  return visit(code.at(-1).argument,path)

  function visit(node,when) {
    const sub = (n,cond=when) => visit(n,cond)
    if (node.type === 'Identifier') {
      assert(env.has(node.name))
      return env.get(node.name)
    }
    if (node.type === 'Literal') {
      assert(['boolean','bigint'].includes(typeof node.value))
      return String(node.value)
    }
    if (node.type === 'UnaryExpression' && node.operator === '!') {
      return term('not',sub(node.argument))
    }
    if (node.type === 'ConditionalExpression') {
      const a = sub(node.test)
      return term('ite',a,sub(node.consequent,and(when,a)),
        sub(node.alternate,and(when,term('not',a))))
    }
    if (['BinaryExpression','LogicalExpression'].includes(node.type)) {
      const op = ops.get(node.operator)
      assert(op)
      const x = sub(node.left)
      const y = sub(node.right,op === 'and' ? and(when,x) :
        op === 'or' ? and(when,term('not',x)) : when)
      if (op === 'div') requireOn(when,and(term('>=',x,'0'),term('>',y,'0')))
      return term(op,x,y)
    }
    // The only textual constants in this fragment are lowercase statuses.
    if (node.type === 'CallExpression' && node.callee.type === 'MemberExpression') {
      const {object, property, computed} = node.callee
      assert(!computed && object.type === 'Identifier' && object.name === 'String')
      assert(property.type === 'Identifier' && property.name === 'fromCodePoint')
      const codes = node.arguments.map(a => {
        assert(a.type === 'Literal' && Number.isInteger(a.value))
        assert(a.value >= 97 && a.value <= 122)
        return a.value
      })
      return JSON.stringify(String.fromCodePoint(...codes))
    }
    assert(node.type === 'CallExpression' && node.callee.type === 'Identifier')
    const args = node.arguments
    if (node.callee.name === 'BigInt') {
      assert(args.length === 1 && args[0].type === 'Literal' &&
        typeof args[0].value === 'string' && /^\d+$/.test(args[0].value))
      return args[0].value
    }
    if (node.callee.name === 'word') {
      assert.equal(args.length,1)
      const x = sub(args[0])
      requireOn(when,range(x))
      return x
    }
    assert(node.callee.name === 'applyWavelet' && args.length === 2 &&
      args[1].type === 'ArrayExpression')
    const values = args[1].elements.map(x => sub(x))
    if (args[0].type === 'Identifier') {
      assert.equal(sub(args[0]),'callback')
      assert.equal(values.length,2)
      const [origin,end] = values
      reads.push(when)
      requireOn(when,and(eq(origin,'base'),term('<','lo',end),term('<=',end,'hi')))
      // A complete prefix has one match per ID. Beyond the first gap,
      // any smaller nonnegative count is possible.
      const width = term('-',end,origin)
      return term('ite',term('<=',end,'last'),width,
        term('ite',term('<','short',width),'short',term('-',width,'1')))
    }
    const callee = nameOf(args[0])
    if (callee !== 'search') return invoke(callee,values,when,depth+1)
    const [base,low,high,callback] = values
    assert(values.length === 4 && callback === 'callback')
    calls.push(when)
    requireOn(when,and(eq(base,'base'),term('<=','base',low,'last',high,top)))
    if (root === 'search') {
      requireOn(when,and(term('<=','lo',low),term('<=',high,'hi'),
        term('<=',term('*','2',term('-',high,low)),'(- hi lo)')))
    } else {
      requireOn(when,and(eq(low,'base'),eq(high,limit)))
    }
    return 'last'
  }
}

const vars = ['base','id','size','prior','count','lo','hi','last','short',
  'stream','amount','remote','key','payload','generation','active','head','balance']
const limit = '(ite (> (+ base size) ' + top + ') ' + top + ' (+ base size))'
const header = ['(set-logic QF_SLIA)','(declare-const response String)','(set-option :timeout 5000)',
  ...vars.map(v => '(declare-const '+v+' Int)\n(assert '+range(v)+')')].join('\n')
const hits = conditions => conditions.length === 0 ? '0' :
  term('+',...conditions.map(p => term('ite',p,'1','0')))
function prove(label,key,inputs,premise,claim,expectedCalls=0,expectedReads=0) {
  checks = []; calls = []; reads = []; root = key
  const actual = invoke(key,inputs)
  const required = claim(actual)
  const all = and(...checks,required,eq(hits(calls),expectedCalls),
    eq(hits(reads),expectedReads))
  const query = header+'\n(assert '+premise+')\n(check-sat)\n' +
    '(assert (not '+all+'))\n(check-sat)\n'
  const {status,stdout,stderr,error} = spawnSync('z3',['-in','-smt2'],
    {input:query,encoding:'utf8',timeout:7500})
  assert(!error && status === 0 && !stderr, String(error ?? stderr)+stdout)
  if (stdout.trim() === 'sat\nsat') throw Error('counterexample: '+label)
  assert.equal(stdout.trim(),'sat\nunsat',label+' inconsistent or unknown')
  console.log('verified '+label)
}
const good = '(and (>= base 0) (>= size 0))'
const inside = '(and (>= base 0) (< base id) (<= id (+ base size)))'
prove('positive matching generation','currentGeneration',['prior','base'],'true',
  x => eq(x,'(and (> base 0) (= prior base))'))
prove('safe receipt window','inWindow',['base','size','id'],'true',x => eq(x,inside))
prove('exact prefix retirement','canPrune',['prior','base','size','id','count'],
  'true',x => eq(x,and(inside,'(= prior base)','(= count (- id base))')))
prove('saturating receipt limit','windowEnd',['base','size'],good,x => eq(x,limit))
prove('search starts at the entire bounded window','completedThrough',
  ['base','size','callback'],and(good,term('<=','base','last',limit)),x => eq(x,'last'),1)
for (const [label,path,steps] of [
  ['search singleton','(= lo hi)',0],
  ['search advances on a complete count','(and (< lo hi) (<= (- hi (div (- hi lo) 2)) last))',1],
  ['search retreats on a gap','(and (< lo hi) (> (- hi (div (- hi lo) 2)) last))',1]
]) {
  prove(label,'search',['base','lo','hi','callback'],
    and('(<= 0 base lo last hi)','(>= short 0)',path),x => eq(x,'last'),steps,steps)
}
const valid = '(and (<= 0 base last) (>= size 0) (<= last (+ base size)))'
prove('retired IDs stay excluded','inWindow',['last','size','id'],
  and(valid,'(<= id last)'),x => term('not',x))
prove('pending IDs remain in range','inWindow',['last','size','id'],
  and(valid,inside,'(> id last)'),x => x)

// The prior amount comes from the unique row for (stream, id). The
// effect and new receipt share the destination's write transaction.
const eligible = '(and (> stream 0) (<= 0 base) (< base id) (> amount 0))'
const op = ['stream','id','amount','base','prior']
prove('apply only to an absent key','mayApply',op,'true',
  x => eq(x,and(eligible,'(= prior 0)')))
prove('replay requires the same amount','mayReplay',op,'true',
  x => eq(x,and(eligible,'(= prior amount)')))
prove('match the stream key and amount','matchesReceipt',
  ['stream','id','amount','remote','key','payload'],'true',
  x => eq(x,'(and (> stream 0) (> id 0) (> amount 0) (= remote stream) (= key id) (= payload amount))'))
prove('a committed effect cannot apply again','mayApply',op,
  and(eligible,'(= prior amount)'),x => term('not',x))
prove('a retired effect cannot apply after deletion','mayApply',op,
  '(and (> stream 0) (<= 0 base) (<= 1 id base) (> amount 0) (= prior 0))',
  x => term('not',x))
prove('a conflicting retry cannot apply or replay','mayApply',op,
  and(eligible,'(> prior 0)','(distinct prior amount)'),
  x => and(term('not',x),term('not',invoke('mayReplay',op))))

// These obligations concern the compiled scalar decisions. They assume a
// consistent snapshot, a unique row per token and atomic publication.
const fresh = and('(> key 0)','(> stream 0)','(> amount 0)','(>= head 0)',
  '(= prior 0)','(= remote 0)','(= payload 0)',term('<','head',top))
const same = '(and (> key 0) (> stream 0) (> amount 0) (= remote stream) (= payload amount) (<= 1 prior head))'
const lookup = ['key','stream','amount','head','remote','payload','prior']
prove('producer decision','resolveRequest',lookup,'true',
  x => eq(x,term('ite',fresh,'(+ head 1)',term('ite',same,'prior','0'))))
prove('producer retry after allocation retains the sequence','resolveRequest',
  lookup, fresh, x => and(term('>',x,'head'),
    eq(x,invoke('resolveRequest',['key','stream','amount',x,'stream','amount',x]))))
prove('producer refuses a changed token payload','resolveRequest',lookup,
  '(and (> prior 0) (or (distinct remote stream) (distinct payload amount)))',
  x => eq(x,'0'))

const admission = ['generation','active','stream','id','amount','base','head','prior']
const debiting = [...admission,'balance']
const funded = '(and (> generation 0) (= generation active) (> stream 0) (<= 0 base head) (= id (+ head 1)) (= prior 0) (<= 1 amount balance))'
const existing = '(and (> generation 0) (= generation active) (> stream 0) (< base id) (<= id head) (>= base 0) (> amount 0) (= prior amount))'
prove('admission equivalence','mayAdmit',debiting,'true',x => eq(x,funded))
prove('retry equivalence','mayResume',admission,'true',x => eq(x,existing))
prove('debit preserves a representable nonnegative balance','mayAdmit',
  debiting, funded, x => and(x,range('(- balance amount)'),
    '(<= 0 (- balance amount))','(< (- balance amount) balance)'))
const afterDebit = ['generation','active','stream','id','amount','base','id','amount']
prove('after debit the same request can only resume','mayAdmit',debiting,
  funded,x => and(x,invoke('mayResume',afterDebit),
    term('not',invoke('mayAdmit',[...afterDebit,'(- balance amount)']))))
prove('retirement cannot resurrect a debit','mayAdmit',debiting,
  '(and (>= base 0) (<= 1 id base head))',
  x => and(term('not',x),term('not',invoke('mayResume',admission))))

// Prefixes are immutable lower bounds on acknowledged reservations.
// Assume the producer's message is authentic for the claimed stream.
prove('next unsent is the immediate successor','nextUnsent',
  ['base','head'],'true',x =>
    eq(x,'(ite (<= 0 base (- head 1)) (+ base 1) 0)'))
prove('checkpoint requires an exact admission','canRecordAdmission',
  ['base','head','id','amount','prior','response'],'true',x =>
    eq(x, and('(<= 0 base)','(= id (+ base 1))','(<= id head)',
      '(= amount prior)','(> amount 0)',
      '(or (= response "admitted") (= response "existing"))')))
const cleanup = ['stream','last','remote','base']
prove('producer bounds cleanup','mayRelease',cleanup,'true',x =>
  eq(x,'(and (> stream 0) (= stream remote) (<= 1 last base))'))
prove('unconfirmed jobs survive cleanup','mayRelease',cleanup,
  '(and (<= 0 base) (< base id))',x => term('=>',x,'(< last id)'))
prove('a stale prefix cannot collect more rows','mayRelease',cleanup,
  '(<= 0 base head)',x => term('=>',x,
    invoke('mayRelease',['stream','last','remote','head'])))
