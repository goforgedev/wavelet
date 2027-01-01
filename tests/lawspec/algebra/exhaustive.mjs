// Compare the generated public Wavelet law cases to independent Boolean
// interpretations of the equations in standalone src/LawSpec/Prelude.hs.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { cpSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const wvl = process.argv[2];
const here = import.meta.dirname;
const dir = mkdtempSync(join(tmpdir(), 'law-tables-'));
const equations = [];
const add = (law, args, check) => equations.push({ law, args, check });
const both = (name, combined, args, left, right) => {
  add('left ' + name, args, left);
  add('right ' + name, args, right);
  add(combined, args, (...values) => left(...values) && right(...values));
};

// Input masks enumerate truth tables in (FF, FT, TF, TT) order.
const truth = mask => [1, 2, 4, 8].map(bit => !!(mask & bit));
function binary(mask) {
  const [ff, ft, tf, tt] = truth(mask);
  return (x, y) => x ? (y ? tt : tf) : (y ? ft : ff);
}
let f, g, h, inv;
add('commutative', 'f', (x, y) => f(x, y) === f(y, x));
add('associative', 'f', (x, y, z) => f(f(x, y), z) === f(x, f(y, z)));
add('idempotent operation', 'f', x => f(x, x) === x);
for (const e of [false, true]) {
  both('identity', 'identity', 'f ' + e,
    x => f(e, x) === x, x => f(x, e) === x);
  both('absorbing element', 'absorbing element', 'f ' + e,
    x => f(e, x) === e, x => f(x, e) === e);
  both('inverse element', 'invertible', 'f inv ' + e,
    x => f(inv(x), x) === e, x => f(x, inv(x)) === e);
}
both('distributive', 'distributive', 'f g',
  (x, y, z) => f(x, g(y, z)) === g(f(x, y), f(x, z)),
  (x, y, z) => f(g(x, y), z) === g(f(x, z), f(y, z)));
const left = (x, y) => f(x, g(x, y)) === y && g(x, f(x, y)) === y;
const right = (x, y) => f(h(x, y), y) === x && h(f(x, y), y) === x;
add('left division', 'f g', left);
add('right division', 'f h', right);
add('divisible', 'f g h', (x, y) => left(x, y) && right(x, y));

const source = [
  'unit demo.tables',
  'f :: Bool -> Bool -> Bool',
  'g :: Bool -> Bool -> Bool',
  'h :: Bool -> Bool -> Bool',
  'inv :: Bool -> Bool',
  ...equations.map(({law, args}, i) => [
    'law "|check ' + i + '| is', '  definition:',
    '    apply law "|' + law + '| ' + args, '  end definition', 'end law'
  ].join('\n')),
  'end unit', ''
].join('\n');

try {
  const tables = join(dir, 'node_modules/truth-tables');
  mkdirSync(tables, {recursive: true});
  cpSync(join(here, 'tables.mjs'), join(tables, 'api.mjs'));
  cpSync(join(here, 'truth.rs.wvl'), join(dir, 'truth.rs.wvl'));
  writeFileSync(join(dir, 'laws.lawspec'), source);
  const run = (...args) => execFileSync(wvl, args, {cwd: dir, stdio: 'inherit'});
  run('spec', 'generate', 'laws.lawspec', '--target', 'wavelet',
      '--module', 'Truth', '-o', 'laws.rs.wvl');
  run('web', 'Truth', 'laws.rs.wvl', 'truth.rs.wvl', '-o', 'compiled.mjs');
  const {set} = await import(pathToFileURL(join(tables, 'api.mjs')));
  const model = await import(pathToFileURL(join(dir, 'compiled.mjs')));
  const pass = model.LawHolds()[0], fail = model.LawFails()[0];
  assert.notEqual(pass, fail);
  let total = 0;
  for (const [i, {law, args, check}] of equations.entries()) {
    const fn = model['lawCase' + (i + 1)];
    // The combined laws accept the same input arity as their left variant.
    const arity = check.length || equations[i - 2].check.length;
    assert.equal(fn.length, arity);
    const seen = new Set();
    for (let a = 0; a < 16; a++)
    for (let b = 0; b < (args.includes('g') ? 16 : 1); b++)
    for (let c = 0; c < (args.includes('h') ? 16 : 1); c++)
    for (let d = 0; d < (args.includes('inv') ? 4 : 1); d++) {
      set(a, b, c, d);
      f = binary(a); g = binary(b); h = binary(c);
      inv = x => truth(d)[Number(x)];
      for (let mask = 0; mask < 2 ** arity; mask++) {
        const values = truth(mask).slice(0, arity);
        const expected = check(...values) ? pass : fail;
        const actual = fn(...values)[0];
        assert.equal(actual, expected, JSON.stringify({law, args, a, b, c, d, values}));
        seen.add(actual);
        total++;
      }
    }
    assert.equal(seen.size, 2, law);
  }
  assert.equal(equations.length, 27);
  assert.equal(total, 25952);
  console.log(equations.length, 'Boolean law instances,', total, 'verdicts verified');
} finally {
  rmSync(dir, {recursive: true, force: true});
}
