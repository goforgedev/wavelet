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
insert("function hegelTransport(opts,job,invoke,unit=''){", read('native')+'\n'+read('clr')+'\n'+unaryHegel.toString()+'\n'+nativeLayout.toString()+'\n'+structuredSuite.toString()+'\n'+dispatchHegel.toString())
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
    if((target==='python'||target==='rust'||(!units&&!entry&&['java','go','clr'].includes(target)))&&opts[10].length){
      if(units||entry)throw Error('direct bindings require a standalone LawSpec unit');
      const [,source,error]=M['LawCommand.suiteInput'](file,decoder.decode(raw));
      if(error)throw Error(error);
      unit=source;
    }
    return hegelTransport(opts,job,invoke,unit);
  }`)
insert('    const src=path.join(dir,"model.rs.wvl");',`    if(target!=='js'||bindings.some(f=>!f.endsWith('.rs.wvl'))){
      const launch=dispatchHegel;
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

// Native Python and Rust share the compiler's checked native projection.
// The driver returns the single external name and a fully closed expression.
function unaryHegel({projection, unit, dir, code, laws, bindings, seed, count, put, emit, target}) {
  const fs = require('node:fs')
  const py = target === 'python'
  const api = py ? 'PythonHegel' : 'RustHegel'
  const fail = () => {
    throw Error('expected one comparison law on Int32 arguments, List Int32 or an Int32 record')
  }
  if (laws.length !== 1) fail()
  const draws = laws[0].types
  if (!draws.length || draws.length > 32) fail()
  const type = draws[0]
  const ints = draws.every(t => t === 'Int32')
  if (draws.length > 1 && !ints) fail()
  const simple = ints && draws.length === 1 && M['UnaryBridge.project'](code, py)
  const scalar = !!simple
  const parameters = ints && !scalar
  const result = projection || simple || (unit && (parameters
    ? M['UnaryBridge.parameters'](unit, code, py)
    : M['UnaryBridge.structured'](unit, code, py)))
  if (!result) fail()
  const [header, expression, value = '', , classes = ''] = result.split('\n')
  const [name, kind, ...fields] = header.trim().split(' ')
  if (!expression || bindings.length !== Number(!!name)) fail()
  if (parameters) {
    if (!name || kind !== 'Parameters' || fields.length !== draws.length) fail()
  } else if (!scalar) {
    if (!name || (kind === 'List_Int32' ? type !== kind || fields.length :
        kind !== 'Data_' + type || !fields.length)) fail()
  }
  const layout = nativeLayout(fields,value,target)
  let link = ''
  if (!py) fs.mkdirSync(require('node:path').join(dir, 'src'))
  if (name) {
    if (scalar && !M['UnaryBridge.signature'](unit, name)) fail()
    if (!scalar && kind !== 'List_Int32' && !value) fail()
    const {parts} = layout
    const types = classes.trim().split(' ').filter(Boolean)
    for (const id of [name,type,...parts,...types]) {
      if (!/^[A-Za-z_][A-Za-z_0-9]*$/.test(id)) fail()
      if (!py && ['_', 'self', 'Self', 'super', 'crate'].includes(id)) fail()
    }
    link = M['UnaryBridge.implementation'](name,parameters ? kind : type,layout.argument,py)
    if(py && value.startsWith('bindings.lawDraw_')) {
      link=link.replace('    value = ', '    handle = '+value+'\n'+
        '    if not isinstance(handle, bindings.'+type+'):\n'+
        '        error("wrong draw type")\n    value = ')
        .replace('('+value+')','(handle)')
    }
    put(py ? 'bindings.py' : 'src/bindings.rs', fs.readFileSync(bindings[0]))
  }
  const runner = emit(target, api + (scalar ? '.direct' : '.structured'))
    .replace('@WIDTH@', String(layout.width))
    .replace('@MAXIMUM@', String(layout.maximum))
    .replaceAll('@PAIRED@', py ? (layout.paired ? 'True' : 'False') : String(layout.paired))
    .replace('@BINDING@', link).replace('@EXPRESSION@', expression)
    .replace('"WVL_SEED", 42', '"WVL_SEED", ' + seed)
    .replace('"WVL_COUNT", 100', '"WVL_COUNT", ' + count)
  put(py ? 'runner.py' : 'src/main.rs', runner)
  put(py ? 'requirements.txt' : 'Cargo.toml', emit(target, api + '.manifest'))
  const meta = {laws,seed:Number(seed),count:Number(count)}
  if (!scalar) meta.fields = fields
  put('laws.json', JSON.stringify(meta,null,2)+'\n')
}

function nativeLayout(fields, value, target) {
  const tails = fields.filter(key => key.endsWith('[]')).length
  const width = fields.length - tails
  if (width > 32 || tails > 2 || fields.some((key,i) => key.endsWith('[]') !== (i>=width)))
    throw Error('invalid native draw layout')
  const parts = fields.flatMap((key,i) =>
    (i>=width ? key.slice(0,-2) : key).split('.'))
  const domain = 'Int32Fields/' + width + '+'.repeat(tails)
  const maximum = width + (tails === 2 ? 65 : tails || !width ? 32 : 0)
  let argument = value
  for (let i=0; i<tails; ++i) {
    const marker = '@LIST'+i+'@'
    if (argument.split(marker).length !== 2) throw Error('missing list projection')
    const part = tails === 1 ? 'single' : i === 0 ? 'first' : 'second'
    argument = argument.replace(marker,M['UnaryBridge.listArgument'](target,String(width),part))
  }
  if (argument.includes('@LIST')) throw Error('incomplete list projection')
  return {parts, width, maximum, domain, argument, paired:tails===2}
}

// The parent directory is private until every law has passed projection.
// Each project invokes the binding through its own native toolchain.
function structuredSuite(job) {
  const {unit, code, laws, target, dir, put, seed, count} = job
  const cache = new Map()
  const steps = ['#!/usr/bin/env bash','set -euo pipefail',
    'cd "$(dirname "$0")"','selected=${WVL_LAW:-}',
    'if [[ -z "$selected" && ( -n ${WVL_CASE:-} || -n ${WVL_REPLAY:-} ) ]]; then',
    '  echo "select WVL_LAW for replay" >&2; exit 2','fi','matched=no']
  for (const [i,law] of laws.entries()) {
    const key = 'lawCase'+(i+1)
    if (law.key !== key || law.types.length !== 1)
      throw Error('expected one structured input per law')
    const projection=M['UnaryBridge.structuredLaw'](unit,code,target,key)
    if(!projection) throw Error('unsupported native projection for '+key)
    const sub=require('node:path').join(dir,key)
    require('node:fs').mkdirSync(sub)
    const emit=(part,entry)=>{
      if(!cache.has(entry)) cache.set(entry,job.emit(part,entry))
      const template=cache.get(entry).replaceAll('lawCase1',key)
      // A shared Cargo target directory must not reuse another law's
      // executable when generation gives both sources the same timestamp.
      if (entry==='RustHegel.manifest')
        return template.replace('name = "wavelet-hegel"', 'name = "wavelet-hegel-case'+(i+1)+'"')
      return template
    }
    const write=(file,data,mode)=>put(key+'/'+file,
      file==='README.md'?data.replaceAll('lawCase1',key):data,mode)
    dispatchHegel({...job,projection,laws:[law],dir:sub,emit,put:write})
    const run=target==='python'?'"${PYTHON:-python3}" -B runner.py':
      target==='rust'?'cargo run --quiet':'bash test.sh'
    steps.push('if [[ -z "$selected" || "$selected" == '+key+' ]]; then',
      '  matched=yes','  echo "Checking '+key+'"',
      '  (cd '+key+'; export WVL_LAW='+key+'; '+run+')','fi')
  }
  steps.push('if [[ $matched == no ]]; then echo "unknown WVL_LAW" >&2; exit 2; fi')
  put('laws.json',JSON.stringify({laws,seed:Number(seed),count:Number(count)},null,2)+'\n')
  put('test.sh',steps.join('\n')+'\n',0o755)
  put('README.md','# Native structured properties\n\nRun `bash test.sh` for every law. '+
    'Use `WVL_LAW=lawCase2 bash test.sh` to select the second project. '+
    'Select one law for counterexample replay. Each directory is independently runnable.\n')
}

function dispatchHegel(job) {
  if (job.laws.length>1 && ['java','go','rust','python','clr'].includes(job.target)
      && job.laws.every(l=>l.types.length===1 &&
        !/^(Bool|Text|U?Int(8|16|32|64))$/.test(l.types[0]))) {
    return structuredSuite(job)
  }
  const one = job.laws.length === 1 && job.laws[0]
  const selected = one && one.types.length === 1 ? one.types[0] : ''
  const isList = selected.startsWith('List_Int32:seq~')
  if (isList || selected.startsWith('Int32:')) {
    const prefix = isList ? 'List_Int32:seq~' : 'Int32:'
    const strategy = selected.slice(prefix.length)
    const sites = isList ? {
      java: ['JavaHegel.direct','structured(tc, type)'],
      clr: ['ClrHegel.direct','tc.Draw(Generators.Arrays(Generators.Integers()), label)'],
      go: ['GoProperty.direct',"hegelStructured(ht,n,kind[len(kind)-1]=='+')"],
      python: ['PythonHegel.structured','tc.draw(cases)'],
      rust: ['RustHegel.structured','@DRAW@']
    } : {
      java: ['JavaHegel.direct','tc.draw(Generators.integers())','case "Int32" -> '],
      clr: ['ClrHegel.direct','tc.Draw(Generators.Integers(), label)'],
      go: ['GoProperty.direct','args[i] = hegelDraw(ht, kind)'],
      python: ['PythonHegel.direct','tc.draw(cases)'],
      rust: ['RustHegel.direct','tc.draw(generators::integers::<i32>())'],
      js: ['HegelHost.javascript','types.map(generator)'],
      ts: ['HegelHost.typescript','types.map(generator)']
    }
    if (!sites[job.target] || (isList && !job.unit) || job.bindings.length !== 1)
      throw Error('native strategy requires one supported law and binding')
    const [api,site,before=''] = sites[job.target]
    const generate = isList ? 'NativeDraws.sequence' : 'NativeDraws.scalar'
    const value = M[generate](job.target,strategy)
    let draw = value
    if (!isList && job.target==='go') draw = '_ = kind; args[i] = int64('+value+')'
    if (job.target==='js'||job.target==='ts') draw = '['+value+']'
    let used = false
    const replace = (part,entry) => {
      if (api !== entry) return job.emit(part,entry)
      const planned = isList && ['rust','python'].includes(part)
      const template = job.emit(part,planned ? entry.replace('.structured','.planned') : entry)
      if (used || !value || template.split(before+site).length !== 2)
        throw Error('unexpected native strategy template')
      used = true
      return template.replace(before+site, () => before+draw)
    }
    dispatchHegel({...job,emit:replace,laws:[{...one,types:[isList?'List_Int32':'Int32'],strategy}]})
    if (!used) throw Error('native strategy was not applied')
    return
  }
  if (job.laws.some(law=>law.types.some(t=>t.includes(':'))))
    throw Error('unsupported native draw plan')
  const {target,unit,code,laws,bindings,seed,count,emit,put}=job
  if(target==='clr'&&(!unit||laws.length!==1||laws[0].types.length!==1||
      /^(Bool|Text|U?Int(8|16|32|64))$/.test(laws[0].types[0])))return nativeClr(job)
  if(target==='python'||target==='rust')return unaryHegel(job)
  if(!['java','go','clr'].includes(target)||!unit||laws.length!==1||laws[0].types.length!==1)
    return nativeHegel(job)
  const type=laws[0].types[0]
  if(/^(Bool|Text|U?Int(8|16|32|64))$/.test(type))return nativeHegel(job)
  const projected=job.projection || M['UnaryBridge.structuredFor'](unit,code,target)
  if(!projected||bindings.length!==1)
    throw Error('expected one binding and one comparison on a List Int32 or Int32 record')
  const [header,expression,record,checks,classes]=projected.split('\n')
  const [name,kind,...fields]=header.trim().split(' ')
  const list=kind==='List_Int32'
  if(!expression||(list?type!==kind||fields.length:kind!=='Data_'+type||!fields.length))
    throw Error('invalid structured law projection')
  if(!list && (!record || !classes || (target!=='go' && !checks)))
    throw Error('incomplete native record layout')
  const {parts,width,maximum,domain,argument}=nativeLayout(fields,record,target)
  const types=classes.trim().split(' ').filter(Boolean)
  for(const id of [name,type,...parts,...types])
    if(!/^[A-Za-z_][A-Za-z_0-9]*$/.test(id))throw Error('invalid native name')
  const file=require('node:path').basename(bindings[0])
  const source=require('node:fs').readFileSync(bindings[0])
  put('laws.json',JSON.stringify({laws,fields,count:Number(count),seed:Number(seed)},null,2)+'\n')
  if(target==='clr'){
    if(!/^[A-Za-z_][A-Za-z_0-9]*\.cs$/.test(file))throw Error('invalid C# binding filename')
    if(count<=0||count>2147483647n)throw Error('invalid C# trial count')
    const value=list?'(int[])x.Clone()':argument
    put('Bindings.cs',source)
    put('NativeLaw.cs',emit('clr','ClrHegel.structured')
      .replace('@SEED@',seed).replace('@COUNT@',count)
      .replace('@DOMAIN@',list?kind:domain)
      .replace('@KIND@',list?'int[]':'global::@'+type)
      .replace('@CLASS@',file.slice(0,-3)).replace('@METHOD@',name)
      .replace('@VALUE@',value).replace('@VALIDATE@',checks)
      .replaceAll('@BINDINGS@',file.slice(0,-3))
      .replaceAll('@WIDTH@',String(width))
      .replaceAll('@MAXIMUM@',String(maximum))
      .replace('@EXPRESSION@',expression))
    put('HegelTest.csproj',emit('clr','ClrHegel.manifest'))
    put('Program.cs',emit('clr','ClrHegel.direct'))
    put('test.sh',emit('clr','ClrHegel.script'),0o755)
    put('README.md','# Direct .NET property\n\nRun `bash test.sh` with .NET 10.\n'+
      'Select WVL_LAW=lawCase1 with WVL_REPLAY set to a Hegel blob or WVL_CASE to a JSON array.\n')
    return
  }
  if(target==='go'){
    if(!/^[A-Za-z][A-Za-z_0-9]*\.go$/.test(file)||file.endsWith('_test.go'))
      throw Error('invalid Go binding filename')
    const value=list?'append([]int32{}, x...)':argument
    put('bindings.go',source)
    put('wavelet_laws.go',emit('go','GoProperty.structured')
      .replace('@SEED@',seed).replace('@COUNT@',count)
      .replace('@DOMAIN@',list?kind:domain)
      .replace('@CALL@',name+'('+value+')')
      .replace('@EXPRESSION@',expression))
    put('go.mod',emit('go','GoProperty.manifest'))
    put('go.sum',emit('go','GoProperty.sums'))
    put('wavelet_test.go',emit('go','GoProperty.direct'))
    put('test.sh',emit('native','NativeHegel.runGo'),0o755)
    put('README.md','# Direct Go property\n\nRun `bash test.sh` with Go 1.26.1+.\n'+
      'Use WVL_LAW=lawCase1 with WVL_REPLAY set to the reported JSON.\n')
    return
  }
  if(!/^[A-Za-z_][A-Za-z_0-9]*\.java$/.test(file))throw Error('invalid Java binding filename')
  const impl=file.slice(0,-5)
  const value=list?'java.util.Arrays.stream(x).boxed().toList()':argument
  const validate=list?'':checks
  put(file,source)
  put('NativeLaw.java',emit('java','JavaHegel.structured')
    .replace('@SEED@',seed).replace('@COUNT@',count)
    .replace('@DOMAIN@',list?kind:domain)
    .replace('@VALIDATE@',validate)
    .replace('@CALL@',impl+'.'+name+'('+value+')')
    .replaceAll('@BINDINGS@',impl)
    .replace('@EXPRESSION@',expression))
  put('NativeLawCheck.java',emit('java','JavaHegel.direct'))
  put('pom.xml',emit('java','JavaHegel.manifest'))
  put('test.sh',emit('native','NativeHegel.runJava'),0o755)
  put('README.md','# Direct Java property\n\nRun `bash test.sh` with JDK 22+ and Maven.\n'+
    'Use WVL_LAW=lawCase1 and either WVL_REPLAY or a compact WVL_CASE array.\n')
}
