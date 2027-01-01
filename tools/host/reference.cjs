// Replace the beta.12 host's implicit lookup of an installed 0.23 binary.
// A reference executable is a distinct program, outside the beta checks.
module.exports = function reference(host) {
  const run = host.indexOf("  if(args[0]==='run'){")
  const begin = host.indexOf("    if(args.length===2&&['-h','--help'].includes(args[1])){",run)
  const after = host.indexOf("    args=expandRunDirectory(args);",begin)
  const dispatch = host.indexOf("    const legacy=process.env.WVL_REFERENCE||path.join(",after)
  const usage = host.indexOf("      console.log('Wavelet '+M['WaveletKit.version']",dispatch)
  const help = host.indexOf('      if(fs.existsSync(legacy))',usage)
  const call = "    const run=child.spawnSync(legacy,args,{stdio:'inherit'});"
  const spawn = host.indexOf(call,help)
  if ([run,begin,after,dispatch,usage,help,spawn].some(i => i<0) ||
      !host.slice(begin,after).includes('reference-0.23.0') ||
      !host.slice(dispatch,usage).includes('reference-0.23.0'))
    throw Error('unexpected beta.12 reference dispatch')
  return host.slice(0,begin) + host.slice(after,dispatch) + `
    const legacy=process.env.WVL_REFERENCE;
    if(!args.length||['--help','-h','help'].includes(args[0])){
` + host.slice(usage,help) + `      if(legacy&&fs.existsSync(legacy))console.log('WVL_REFERENCE configured for separate reference commands.');
      return 0;
    }
    if(!legacy||!fs.existsSync(legacy)){
      if(flat?.[2])throw Error(flat[2]);
      throw Error('unsupported command or profile. Run wvl --help for beta commands or set WVL_REFERENCE to an absolute reference executable.');
    }
    if(!path.isAbsolute(legacy)||!fs.statSync(legacy).isFile()||
       fs.realpathSync(legacy)===fs.realpathSync(__filename))
      throw Error('WVL_REFERENCE must name a different executable by absolute path');
    console.error('Wavelet: using separate reference toolchain from WVL_REFERENCE');
    const env={...process.env};
    delete env.WVL_REFERENCE;
    const run=child.spawnSync(legacy,args,{stdio:'inherit',env});
` + host.slice(spawn+call.length)
}
