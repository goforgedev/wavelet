import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync,writeFileSync} from 'node:fs'
import {join} from 'node:path'

const [compiler,work]=process.argv.slice(2)
const records=readFileSync(new URL('surfaces.tsv',import.meta.url),'utf8').trim()
  .split('\n').map(row=>row.split('\t')).filter(([provider])=>provider.startsWith('wavelet:'))
const names=records.map(row=>row[2])
assert.equal(names.length,new Set(names).size)
const seen=new Set()
const cases=[
  ['browser','BrowserAuthority','Absent and retired handles passed'],
  ['storage','StorageChecks','Storage passed'],
  ['assets','AssetChecks','Asset checks passed.'],
  ['packed','PackedChecks','Packed checks passed.'],
  ['dom','DOMChecks','DOM checks passed'],
  ['history','HistoryCheck','Address checks passed'],
  ['gl','TriangleCheck','Pixel and texture checks passed.','examples/browser/triangle.rs.wvl'],
  ['gl_textures','TextureChecks','Texture checks passed']
]

function observe(names) {
  const report=document.createElement('span')
  report.style.cssText='position:fixed;left:-4096px;pointer-events:none'
  document.body.prepend(report)
  let hits=0n
  for(const [i,key] of names.entries()) {
    if(typeof M[key]!=='function')continue
    const bit=1n<<BigInt(i)
    M[key]=new Proxy(M[key],{apply(fn,self,args){
      const result=Reflect.apply(fn,self,args)
      if(!(hits&bit)){
        hits|=bit
        report.textContent='WVL['+hits.toString(16)+']'
      }
      return result
    }})
  }
}
for(const [name,entry,pass,...more] of cases) {
  const output=join(work,name+'.html')
  execFileSync(compiler,['page',entry,(name==='browser'?'tests/resources/inventory/':'tests/browser/')+name+'.rs.wvl',...more,'-o',output])
  const html=readFileSync(output,'utf8')
  const src=html.match(/data:text\/javascript;base64,([^"]+)/)[1]
  const code=Buffer.from(src,'base64').toString()
  const marker='function $boot(){'
  assert.equal(code.split(marker).length,2)
  const instrumented=code.replace(marker,()=>marker+'('+observe+')('+JSON.stringify(names)+');')
  writeFileSync(output,html.replace(src,Buffer.from(instrumented).toString('base64')))
  const json=execFileSync(compiler,['test-page',output,'--offline','--expect',pass],{encoding:'utf8'})
  const result=JSON.parse(json)
  assert.equal(result.ok,true)
  const bits=BigInt('0x'+result.text.match(/WVL\[([0-9a-f]+)\]/)[1])
  for(const [i,key] of names.entries())if(bits&(1n<<BigInt(i)))seen.add(key)
  console.log(name,seen.size)
}
const observed=names.filter(name=>seen.has(name))
assert.deepEqual(observed,names,'Expected runtime calls to every standard browser foreign member')
console.log('Browser runtime returned from',observed.length,'of',names.length,'foreign members')
