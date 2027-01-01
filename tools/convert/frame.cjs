// Patch only the beta.11 bootstrap frame, never the generated compiler.
// Every anchor is unique. Fail closed on a different host revision.
const fs = require('node:fs'), path = require('node:path')
const [, , dir, output] = process.argv
const read = name => fs.readFileSync(path.join(dir, name), 'utf8')
let text = read('base')
function swap(before, after) {
  const at = text.indexOf(before)
  if (at < 0 || text.lastIndexOf(before) !== at)
    throw Error('unexpected bootstrap frame at ' + before.slice(0, 70))
  text = text.slice(0, at) + after + text.slice(at + before.length)
}
function insert(anchor, code) { swap(anchor, code + '\n' + anchor) }
const start = text.indexOf("  if(args[0]==='convert'){")
const end = text.indexOf('  if(args[0]==="release")', start)
if (start < 0 || end < start) throw Error('missing conversion transport')
swap(text.slice(start, end), read('convert'))
swap("function hegelTransport(opts,job,invoke){", "function hegelTransport(opts,job,invoke,unit=''){")
insert("function hegelTransport(opts,job,invoke,unit=''){", read('native')+'\n'+read('clr')+'\n'+unaryHegel.toString())
insert("  const opts=M['LawCommand.plan'](args);", `
  let engine;
  const index=args.indexOf('--engine');
  if(index!==-1){
    engine=args[index+1];
    if(args[0]!=='test'||!['standalone','hegel'].includes(engine))
      throw Error('expected test --engine hegel|standalone');
    args=args.slice();
    args.splice(index,2);
    if(engine==='hegel')args[0]='hegel';
  }`)
swap('  if(!units)formatModels([file,...opts[10]]);',`
  const directJS=verb==='hegel'&&target==='js'&&opts[10].some(
    name=>name.endsWith('.js')||name.endsWith('.mjs'));
  if(directJS&&!out)throw Error('JavaScript bindings require -o DIR');
  const native=verb==='hegel'&&(target!=='js'||directJS);
  const ext={java:'.java',go:'.go',clr:'.cs',rust:'.rs',python:'.py',ts:'.ts'};
  for(const f of opts[10]){
    if(directJS?(!f.endsWith('.js')&&!f.endsWith('.mjs')):!f.endsWith(native?ext[target]:'.rs.wvl'))throw Error('wrong binding type for '+target);
    if(!fs.lstatSync(f).isFile())throw Error('expected a regular binding: '+f);
  }
  const models=native?[]:opts[10];
  if(!units)formatModels([file,...models]);`)
swap('formatModels([...files,...opts[10]]);','formatModels([...files,...models]);')
// Prefer an installed Hegel for representable units. Never retry a failed
// property, a health check, or a replay on another engine.
swap('  let job;\n  if(units){',`  const prepare=(selected)=>{
    if(!units)return M['LawCommand.prepare'](selected,entry?read():decoder.decode(raw));`)
swap("job=M['LawCommand.loadUnits'](opts,", "return M['LawCommand.loadUnits'](selected,")
swap("  }else job=M['LawCommand.prepare'](opts,entry?read():decoder.decode(raw));",`
  };
  const job=prepare(opts);
  if(verb==='test'&&!entry&&!engine&&target==='js'&&!job[2]&&!args.includes('--target')){
    let installed=false;
    try{require.resolve('@hegeldev/hegel',{paths:[process.cwd()]});installed=true}
    catch(e){if(e.code!=='MODULE_NOT_FOUND')throw e}
    if(installed){
      const hg=M['LawCommand.plan'](['hegel',...args.slice(1)]);
      if(hg[8])throw Error(hg[8]);
      const candidate=prepare(hg);
      if(!candidate[2])
        return hegelTransport(hg,candidate,invoke);
      console.error('Standalone sampler selected for a non-Hegel domain');
    }
  }`)
swap('if(!bad&&verb==="hegel")return hegelTransport(opts,job,invoke);',`if(!bad&&verb==="hegel"){
    let unit='';
    if((target==='python'||target==='rust')&&opts[10].length){
      if(units||entry)throw Error('direct unary bindings require a standalone LawSpec unit');
      const [,source,error]=M['LawCommand.suiteInput'](file,decoder.decode(raw));
      if(error)throw Error(error);
      unit=source;
    }
    return hegelTransport(opts,job,invoke,unit);
  }`)
insert('    const src=path.join(dir,"model.rs.wvl");',`    if(target!=='js'||bindings.some(f=>!f.endsWith('.rs.wvl'))){
      const launch=target==='clr'?nativeClr:
        ['rust','python'].includes(target)?unaryHegel:nativeHegel;
      launch({unit,dir,code,laws,bindings,seed,count,invoke,put,emit,target});
      if(fs.lstatSync(out,{throwIfNoEntry:false}))throw Error('output exists');
      fs.renameSync(dir,out);
      console.log("Hegel "+target+" project "+out);
      return 0
    }`)
swap("const [,out,error]=view?M['Formatter.format'](input,view):M['LawFormat.checkedFormat'](input);",`const [,out,error]=!view?M['LawFormat.checkedFormat'](input):
        spec&&meta.name.endsWith('.lawspec')?M['LawCommand.formatSpec'](input,view):
        M['Formatter.format'](input,view);`)
swap('if(!entry)return M["Formatter.logical"](new TextDecoder(\'utf8\',{fatal:true}).decode(raw));',`if(!entry){
      const input=new TextDecoder('utf8',{fatal:true}).decode(raw);
      const [,body,error]=M['LawCommand.suiteInput'](file,input);
      if(error)throw Error(file+': '+error);
      return body;
    }`)
insert("      fs.writeFileSync(file,text.replace(pattern,s=>s.replace(from,v)));",`      const companion=path.join(root,'tools/npm/lawspec/package.json');
      const pkg=fs.readFileSync(companion,'utf8'), meta=JSON.parse(pkg);
      if(meta.version!==from||meta.dependencies['@goforgedev/wavelet']!==from)
        throw Error('LawSpec and Wavelet versions differ');
      fs.writeFileSync(companion,pkg.replaceAll(from,v));`)
swap("const inventory=()=>JSON.stringify({version:v,tag,commit,files:[[archive,'kit'],[tgz,'npm']]",`const companion='goforgedev-lawspec-'+v+'.tgz';
    const inventory=()=>JSON.stringify({version:v,tag,commit,files:[[archive,'kit'],[tgz,'npm'],[companion,'npm-law']]`)
swap("checksums(dir,[archive,tgz,'manifest.json'])","checksums(dir,[archive,tgz,companion,'manifest.json'])")
insert("      write(manifest,inventory());write(sums,digest());",`      const law=path.join(src,'tools/npm/lawspec');
      const meta=JSON.parse(fs.readFileSync(path.join(law,'package.json'),'utf8'));
      if(meta.version!==v||meta.dependencies['@goforgedev/wavelet']!==v)
        throw Error('LawSpec must pin the matching compiler');
      const [packed]=JSON.parse(run(law,'npm','pack','--offline','--json',
        '--ignore-scripts','--pack-destination',dir));
      if(packed.filename!==companion)throw Error('unexpected companion name');`)
swap("'--no-audit','--no-fund',npm);","'--no-audit','--no-fund',npm,path.join(dir,companion));")
insert("    same(seed,installed);",`    const lp=path.join(prefix,'bin','lawspec');
    if(run(clean,lp,'--version')!=='LawSpec '+v)throw Error('wrong LawSpec version');
    for(const name of ['wavelet','lawspec']){
      const meta=JSON.parse(fs.readFileSync(path.join(prefix,'lib/node_modules/@goforgedev',name,'package.json')));
      if(meta.repository.url!=='git+https://github.com/goforgedev/wavelet.git'||
         meta.name!=='@goforgedev/'+name||meta.version!==v)throw Error('package mismatch: '+name);
    }
    run(clean,lp,'convert',path.join(source,'compiler/lawspec/rules.lawspec'),
      '--to','py','-o',path.join(clean,'py'));
    run(clean,lp,'check',path.join(clean,'py/rules.py.lawspec'));`)
fs.writeFileSync(output, text, {flag:'wx',mode:0o755})

// Native Python and Rust share the compiler's checked unary projection.
// The driver returns the single external name and a fully closed expression.
function unaryHegel({unit, dir, code, laws, bindings, seed, count, put, emit, target}) {
  const fs = require('node:fs')
  const py = target === 'python'
  const api = py ? 'PythonHegel' : 'RustHegel'
  const fail = () => {
    throw Error('expected one comparison law on Int32, List Int32 or a flat Int32 record')
  }
  if (laws.length !== 1 || laws[0].types.length !== 1) fail()
  const type = laws[0].types[0]
  const scalar = type === 'Int32'
  const result = scalar ? M['UnaryBridge.project'](code, py) :
    unit && M['UnaryBridge.structured'](unit, code, py)
  if (!result) fail()
  const [header, expression] = result.split('\n')
  const [name, kind, ...fields] = header.trim().split(' ')
  if (!expression || bindings.length !== Number(!!name)) fail()
  if (!scalar) {
    if (!name || (kind === 'List_Int32' ? type !== kind || fields.length :
        kind !== 'Data_' + type || !fields.length)) fail()
  }
  let link = ''
  if (!py) fs.mkdirSync(require('node:path').join(dir, 'src'))
  if (name) {
    if (scalar && !M['UnaryBridge.signature'](unit, name)) fail()
    for (const id of [name,type,...fields]) {
      if (!/^[A-Za-z_][A-Za-z_0-9]*$/.test(id)) fail()
      if (!py && ['_', 'self', 'Self', 'super', 'crate'].includes(id)) fail()
    }
    link = M['UnaryBridge.implementation'](name,type,fields,py)
    put(py ? 'bindings.py' : 'src/bindings.rs', fs.readFileSync(bindings[0]))
  }
  const runner = emit(target, api + (scalar ? '.direct' : '.structured'))
    .replace('@WIDTH@', String(fields.length))
    .replace('@BINDING@', link).replace('@EXPRESSION@', expression)
    .replace('"WVL_SEED", 42', '"WVL_SEED", ' + seed)
    .replace('"WVL_COUNT", 100', '"WVL_COUNT", ' + count)
  put(py ? 'runner.py' : 'src/main.rs', runner)
  put(py ? 'requirements.txt' : 'Cargo.toml', emit(target, api + '.manifest'))
  const meta = {laws,seed:Number(seed),count:Number(count)}
  if (!scalar) meta.fields = fields
  put('laws.json', JSON.stringify(meta,null,2)+'\n')
}
