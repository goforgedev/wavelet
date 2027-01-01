// Bootstrap host file discovery. Keep source syntax handling in the compiler.
function projectManifest(dir) {
  const path = require('node:path')
  const candidates = fs.readdirSync(dir, {withFileTypes: true})
    .filter(item => viewFile(item) && (item.name === 'wavelet.wvl'
      || (item.name.split('.')[0] === 'wavelet' && item.name.split('.').length === 3)))
    .map(item => item.name).sort()
  if (candidates.length !== 1)
    throw Error(dir + ': expected one wavelet.FORM.wvl or wavelet.wvl manifest, found ' +
      (candidates.join(', ') || 'none') + '. Pass a manifest file explicitly.')
  return path.join(dir, candidates[0])
}

function projectSources(cwd, pattern, file, standard) {
  const glob = name => fs.globSync(name, {cwd}).sort()
  const matches = glob(pattern)
  // Respect every successful pattern, including deliberately mixed projects.
  // Only retry a missing, recognized local Wavelet pattern. @std remains
  // anchored to the installed library. Data and LawSpec paths stay literal.
  if (matches.length || standard || !pattern.endsWith('.wvl')) return matches
  const dialect = M['Formatter.dialect']
  const src = dialect(pattern), dest = dialect(file)
  if (src === dest || (src !== 'canonical' && !pattern.endsWith('.' + src + '.wvl'))) return matches
  return glob(M['ViewConversion.outputName'](pattern, src, dest))
}

module.exports = function projectFrame(text) {
  function swap(anchor, replacement) {
    if (text.split(anchor).length !== 2)
      throw Error('unexpected beta.12 project frame at ' + anchor)
    text = text.replace(anchor, () => replacement)
  }
  const entry = 'async function projectTransport(args){'
  swap(entry, [projectManifest, projectSources, entry].join('\n'))
  swap("if(fs.statSync(file).isDirectory())file=path.join(file,'wavelet.rs.wvl');",
    'if(fs.statSync(file).isDirectory())file=projectManifest(file);')
  swap('const found=fs.globSync(glob,{cwd}).sort();',
    'const found=projectSources(cwd,glob,file,isLib);')
  swap("!f.endsWith(native?ext[target]:'.rs.wvl')",
    "(native?!f.endsWith(ext[target]):!M['LawCommand.bindingSource'](f))")
  swap("bindings.some(f=>!f.endsWith('.rs.wvl'))",
    "bindings.some(f=>!M['LawCommand.bindingSource'](f))")
  swap("M['RunSources.command'](args,read,sourceFiles)",
    "M['RunSources.command'](args,header,allViews)")
  swap('const files=names.map(read);','const files=names.map(selected);')
  return text
}

module.exports.discovery = () => [projectManifest, projectSources, ''].join('\n')
