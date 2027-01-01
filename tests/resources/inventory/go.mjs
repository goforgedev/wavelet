import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {join} from 'node:path'
import {execFileSync} from 'node:child_process'

const [compiler,dir]=process.argv.slice(2)
const rows=readFileSync(new URL('surfaces.tsv',import.meta.url),'utf8').trim()
  .split('\n').map(line=>line.split('\t')).filter(([key])=>key.startsWith('go:'))
const modules=new Map(),packages=new Set(),native=[],wavelet=[]
for(const [path,group,member,signature] of rows) {
  assert.equal(group,'value')
  const [module,name]=member.split('.')
  const [,args,ret]=signature.match(/^\(([^)]*)\) -> (Int|Bool|Text|Char)$/)
  packages.add(path.slice(3))
  if(!modules.has(module))modules.set(module,[])
  modules.get(module).push(name)
  const values=args.split(',').map((type,i)=>{
    if(type==='Text')return ['"Bc&"','"c"','"d"'][i]
    if(type==='Bool')return 'true'
    if(type==='Int')return '2'
    assert.equal(type,'Char')
    return "'B'"
  })
  const go=path.split(/[/:]/).at(-1)
  native.push(go+'.'+name+'('+values.join(',')+')')
  const call=name+'('+values.join(',').replaceAll("'B'",'text_at("B",0)')+')'
  wavelet.push(ret==='Char'?'char_code('+call+')':call)
}
const imports=Array.from(packages,path=>'import "'+path+'"').join('\n')
const source='package main\nimport "os"\nimport "encoding/json"\n'+imports+
  '\nfunc main(){ e:=json.NewEncoder(os.Stdout)\n'+native.map(x=>'if err:=e.Encode('+x+');err!=nil{panic(err)}').join('\n')+'\n}\n'
const oracle=join(dir,'reference.go')
writeFileSync(oracle,source)
const expected=execFileSync('go',['run',oracle],{
  env:{...process.env,GOTOOLCHAIN:'local',GOWORK:'off',GOPROXY:'off'},encoding:'utf8'
}).trim().split('\n')
assert.equal(expected.length,wavelet.length)
const functions=wavelet.map((call,i)=>{
  const value=expected[i].startsWith('"')?JSON.stringify(JSON.parse(expected[i])):expected[i]
  return 'fn item'+i+'()->Bool { '+call+' == '+value+' }'
})
const path=join(dir,'all.rs.wvl')
function build(unicode,mutant) {
  const select=i=>rows[i][0]==='go:unicode'
  const selected=functions.filter((_,i)=>select(i)===unicode)
  const last=selected.at(-1)
  const lines=selected.map(line=>mutant&&line===last?line.replace(' == ',' != '):line)
  const calls=lines.map(line=>line.split(' ')[1].split('->')[0])
  const imports=Array.from(modules).filter(([name])=>(name==='GoUnicode')===unicode).map(([name,items])=>'import '+name+' ('+items.join(',')+')')
  const body='fn main()->Int { if '+calls.join(' && ')+' { '+lines.length+' }else{ -1 } }'
  writeFileSync(path,['module GoInventory',...imports,'export main',...lines,body].join('\n'))
  return execFileSync(compiler,['run','--target','go',path],{encoding:'utf8'}).trim()
}
assert.equal(Number(build(false,false))+Number(build(true,false)),rows.length)
assert.equal(build(true,true),'-1')
console.log('Compared',rows.length,'Go signatures in',packages.size,'packages with direct calls and rejected a changed result')
