#!/usr/bin/env bash
# Upgrade the previous npm bootstrap host once. Domain eligibility now
# belongs to the typed Wavelet frontend instead of a host regex.
set -euo pipefail
seed=$(command -v "${1:?pass the published beta.12 compiler}")
out=${2:?pass an unused output file}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
node tools/host/bootstrap.cjs stage-beta12 "$seed" "$tmp/seed"
"$tmp/seed" rebuild \
    compiler/kernel/{term,reduce,infer,replay,boolean,vector}.rs.wvl \
    compiler/kernel/{views,boolean_views,vector_views,command}.rs.wvl \
    stdlib/encoding/json_write.rs.wvl compiler/driver/arguments.rs.wvl \
    stdlib/compiler/java.rs.wvl compiler/driver/native_laws.rs.wvl \
    compiler/verify/affine.rs.wvl compiler/kernel/affine.rs.wvl \
    compiler/driver/scalars.rs.wvl compiler/driver/deduce.rs.wvl \
    stdlib/lawspec/structured/harness.rs.wvl compiler/driver/draws.rs.wvl \
    compiler/browser/checked.rs.wvl \
    stdlib/lawspec/structured/abilities.rs.wvl stdlib/lawspec/legacy.rs.wvl \
    -o "$tmp/base"
"$tmp/base" run tools/targets/transport.rs.wvl > "$tmp/targets"
node - "$tmp/base" "$tmp/first" "$tmp/targets" <<'JS'
const fs = require('node:fs')
const text = fs.readFileSync(process.argv[2], 'utf8')
const anchor = String.raw`      if(!candidate[2]&&candidate[1].trim().split(/[,\s]+/).every(
        t=>!t||/^(List_)*(Bool|Text|Int64|U?Int(8|16|32))$/.test(t)))`
const pieces = text.split(anchor)
if (pieces.length !== 2) throw Error('expected the beta.12 Hegel transport')
const previous = pieces.join('      if(!candidate[2])')
const start = previous.indexOf("  if(args[0]==='targets'&&args[1]==='check'){")
const stop = previous.indexOf("  if(args[0]==='run'){",start)
if (start < 0 || stop < 0) throw Error('expected the target transport')
const targets = fs.readFileSync(process.argv[4], 'utf8').trimEnd()
const host = previous.slice(0,start) + targets + '\n\n' + previous.slice(stop)
const frame = fs.readFileSync('tools/convert/frame.cjs','utf8')
const begin = 'function unaryHegel('
const end = 'function hegelTransport('
const index = host.indexOf(begin)
const last = host.indexOf(end, index)
if (index < 0 || last < 0 || frame.split(begin).length !== 2)
    throw Error('expected the direct Hegel transport')
const direct = frame.slice(frame.indexOf(begin)).trimEnd()
let updated = host.slice(0,index) + direct + '\n' + host.slice(last)
function port(prefix, suffix) {
  const a=updated.indexOf(prefix), b=frame.indexOf(prefix)
  const z=updated.indexOf(suffix,a), y=frame.indexOf(suffix,b)
  if(a<0||b<0||z<0||y<0||a!==updated.lastIndexOf(prefix)||b!==frame.lastIndexOf(prefix))
    throw Error('unexpected beta.12 frame at '+prefix)
  updated=updated.slice(0,a)+frame.slice(b,y)+updated.slice(z)
}
port('      const launch=', '      launch({unit,dir,code')
port("    if((target==='python'||target==='rust'", '      if(units||entry)throw')
const bundler="child.spawnSync(tool,flags,{input:bytes,encoding:'utf8',maxBuffer:67108864})"
if(updated.split(bundler).length!==2)throw Error('unexpected bundle command')
updated=updated.replace(bundler,'browserBundle(tool,flags,bytes,files)')
const lint = '  wvl lint FILES...'
if(updated.split(lint).length!==2)throw Error('unexpected beta.12 help')
updated=updated.replace(lint,'  wvl check|effects [--entry Module.main] FILE... | DIR\\n'+lint)
updated=require("./tools/convert/project.cjs")(updated)
const dispatch="  if(args[0]==='project')return projectTransport(args.slice(1));"
if(updated.split(dispatch).length!==2)throw Error('unexpected host dispatch')
const doctor=require('./tools/host/doctor.cjs')
updated=updated.replace(dispatch,()=>`  if(args[0]==='doctor')return (${doctor})(args.slice(1));
${dispatch}`)
updated=updated.replace(lint,'  wvl doctor [--check] [--json]\\n'+lint)
updated=updated.replace(lint,'  wvl verify --entry Module.function [--vector Alias] [--against FILE] FILE\\n'+lint)
updated=require('./tools/host/reference.cjs')(updated)
updated=require('./tools/host/harness.cjs')(updated)
updated=require("./tools/host/selfhost.cjs")(updated)
updated=require("./tools/host/kernelcheck.cjs")(updated)
updated=require('./tools/host/cloud.cjs')(updated)
updated=require('./tools/host/qualification.cjs')(updated)
updated=updated.replace('wvl web MODULE|bundle FILES... -o FILE',
  'wvl web MODULE|bundle [--checked] FILES... -o FILE')
updated=updated.replace('wvl spec graph|check|test|prove|emit|generate|build|suite|fmt FILE ...',
  'wvl spec convert|fmt|check|test|hegel|prove|generate|emit|graph|build|suite ...')
updated=updated.replace(lint, '  wvl build --target TARGET [--entry Module.main] FILE... | DIR -o FILE\\n'+lint)
updated=updated.replace('All source reads and artifact writes use H8 grants.',
    'The Node transport has direct host filesystem access.')
updated=require('./tools/convert/plain.cjs')(updated)
updated=require('./tools/host/loading.cjs')(updated)
fs.writeFileSync(process.argv[3], updated,
    {flag:'wx', mode:0o755})
JS
# The old compiler does not generate Vec concatenation for its internal
# aliases. Compare both stages built with the new frontend.
"$tmp/first" rebuild -o "$tmp/current"
"$tmp/current" rebuild -o "$tmp/again"
cmp "$tmp/current" "$tmp/again"
node tools/host/bootstrap.cjs inspect "$tmp/again" >/dev/null
(set -C; cat "$tmp/current" > "$out")
chmod +x "$out"
