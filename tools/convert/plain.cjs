// Upgrade only the discovery and conversion parts of the pinned host.
// The compiler determines suffixes, projection and syntax, including Java.
function plainViews(text) {
  function swap(anchor, replacement) {
    if (text.split(anchor).length !== 2)
      throw Error('unexpected conversion host at ' + anchor)
    text = text.replace(anchor, () => replacement)
  }
  swap(String.raw`/\.(py|rs|ml|logo|ex|lisp|law)\.wvl$/.test(item.name)`,
    "M['RunSources.sourcePath'](item.name)")
  swap("if(spec&&(M['LawCommand.sourceView'](target)||'canonical')!==to)",
    "if((spec?(M['LawCommand.sourceView'](target)||'canonical'):M['Formatter.dialect'](target))!==to)")
  const start = text.indexOf('function projectManifest(dir) {')
  const stop = text.indexOf('async function projectTransport(args){',start)
  if (start < 0 || stop < start) throw Error('missing project discovery')
  return text.slice(0,start) + require('./project.cjs').discovery() + text.slice(stop)
}
module.exports = plainViews
if (require.main === module) {
  const fs = require('node:fs')
  const [seed, out] = process.argv.slice(2)
  if (!out || process.argv.length !== 4) throw Error('expected SEED OUT')
  fs.writeFileSync(out, plainViews(fs.readFileSync(seed,'utf8')),
    {flag:'wx', mode:0o755})
}
