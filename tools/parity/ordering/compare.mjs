import assert from 'node:assert/strict'
import { createInterface } from 'node:readline'
import { pathToFileURL } from 'node:url'
import { join } from 'node:path'

const load = name => import(pathToFileURL(join(process.argv[2],name+'.mjs')))
const [I,T,S] = await Promise.all(['int','words','text'].map(load))
const counts = {}
function check(op, actual, expected) {
  assert.deepEqual(actual,expected,op)
  counts[op] = (counts[op] ?? 0)+1
}
const width = (a,b) => BigInt(Array.from(a).length - Array.from(b).length)
let ix, tx
for await (const line of createInterface({input:process.stdin})) {
  const [kind,a,b,c,d,e] = JSON.parse(line)
  if (kind === 'cmp') {
    const result = S.compare(a,b)
    check('cmp.Compare',result,BigInt(c))
    check('cmp.Less',result < 0n,d)
  } else if (kind === 'ints') {
    const input = Object.freeze(a.map(BigInt))
    check('sort.IntsAreSorted',I.isSorted(input),b)
    const ordered = I.sorted(input)
    check('sort.Ints',ordered,c.map(BigInt))
    assert.deepEqual(input,a.map(BigInt))
    ix = I.index(ordered)
  } else if (kind === 'intQuery') {
    const x = BigInt(a)
    check('sort.SearchInts',I.lowerBound(ix,x),BigInt(b))
    const result = I.binarySearch(ix,x)
    check('sort.Find',[I.Search_position(result),I.Search_found(result)],
      [BigInt(c),d])
    check('sort.Search',I.upperBound(ix,x),BigInt(e))
  } else if (kind === 'text') {
    const input = Object.freeze([...a])
    check('sort.StringsAreSorted',T.isSorted(input),b)
    const ordered = T.sorted(input)
    check('sort.Strings',ordered,c)
    check('sort.SliceStable',T.sortedStableFunc(input,width),d)
    assert.deepEqual(input,a)
    tx = T.index(ordered)
  } else {
    assert.equal(kind,'textQuery')
    check('sort.SearchStrings',T.lowerBound(tx,a),BigInt(b))
  }
}
for (const [module,input] of [[I,[1n,0n]],[T,['b','a']]]) {
  assert.throws(() => module.index(input),/^Error: requires failed$/)
}
console.log(JSON.stringify(counts))
