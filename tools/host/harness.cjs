// The host opens only an explicitly named input alongside the selected
// specification. Wavelet validates the strategy and binds each input.
module.exports = source => {
  function swap(before, after) {
    if (source.split(before).length !== 2)
      throw Error('unexpected harness anchor ' + before)
    source = source.replace(before, () => after)
  }
  const opts = "  const opts=M['LawCommand.plan'](args);"
  swap(opts, `  let harness='';
  const hIndex=args.indexOf('--harness');
  if(hIndex!==-1){
    harness=args[hIndex+1];
    if(!harness?.endsWith('.lawspec')||hIndex!==args.lastIndexOf('--harness'))
      throw Error('expected --harness FILE.lawspec once');
    args=args.slice();
    args.splice(hIndex,2);
  }
${opts}`)
  swap('  if(!units)formatModels([file,...models]);',
    `  if(harness){
    const direct=native&&opts[10].length===1&&
      ['java','go','clr','python','rust','js','ts'].includes(target);
    if(!['test','hegel','check'].includes(verb)||units||
       !file.endsWith('.lawspec')||(!direct&&(native||!['js','browser'].includes(target))))
      throw Error('harness requires one LawSpec unit with check, test or supported Hegel bindings');
    if(!fs.lstatSync(harness).isFile())throw Error('expected a regular harness file');
  }
  if(!units)formatModels([file,...models,...(harness?[harness]:[])]);`)
  swap('  const prepare=(selected)=>{',
    `  const selectedHarness=harness?decoder.decode(fs.readFileSync(harness)):'';
  const prepare=(selected)=>{
    if(harness)return M['LawCommand.prepareHarness'](
      selected,decoder.decode(raw),harness,selectedHarness);`)
  swap("!view?M['LawFormat.checkedFormat'](input):",
    "!view?M['LawCommand.canonicalLayout'](input):")
  return source
}
