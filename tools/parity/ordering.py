"""Direct Go cmp and sort checks, separate from the slices corpus."""
import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

if __package__:
    from tools.parity import library
else:
    import library

root = library.root
output = root / 'docs/parity'
suite = Path('tools/parity/ordering')
table = output / 'ordering.tsv'
receipt = output / 'ordering.json'
version = 'go1.26.5'
reviewed = ['golang/go', 'c19862e5f8415b4f24b189d065ed739517c548ba']
files = {
    'int': ['stdlib/math/int_order.rs.wvl'],
    'text': ['stdlib/text/search.rs.wvl'],
    'words': [f'stdlib/text/{name}.rs.wvl'
              for name in ('order', 'list', 'parts', 'replace', 'search')],
}
names = {'int': 'IntOrder', 'words': 'TextOrder', 'text': 'TextSearch'}
# The reference is an operation, not a count of entire package contracts.
contracts = {
    'cmp.Compare': ('TextSearch.compare', 225,
                    'Scalar Text only. No invalid UTF-8 or float ordering.'),
    'cmp.Less': ('TextSearch.compare < 0', 225,
                 'Derived from the comparison sign on scalar Text.'),
    'sort.Find': ('IntOrder.binarySearch', 650,
                  'Ascending signed Int index only. No arbitrary comparator.'),
    'sort.Search': ('IntOrder.upperBound', 650,
                    'Ascending signed Int only, predicate xs[i] > target.'),
    'sort.SearchInts': ('IntOrder.lowerBound', 650,
                        'Checked ascending 64-bit index. First duplicate.'),
    'sort.SearchStrings': ('TextOrder.lowerBound', 1950,
                           'Checked ascending scalar Text index. First tie.'),
    'sort.IntsAreSorted': ('IntOrder.isSorted', 130,
                           'Signed Int vectors. Empty vectors accepted.'),
    'sort.StringsAreSorted': ('TextOrder.isSorted', 130,
                              'Scalar Text vectors. Empty vectors accepted.'),
    'sort.Ints': ('IntOrder.sorted', 130,
                  'Returns an immutable vector. Go sorts its input in place.'),
    'sort.Strings': ('TextOrder.sorted', 130,
                     'Returns a new value. Go sorts its input in place.'),
    'sort.SliceStable': ('TextOrder.sortedStableFunc', 130,
                         'Immutable Text result. Ties by scalar count only.'),
}
gaps = {
    'cmp.Or': 'First nonzero choice is outside the comparison profile.',
    **{f'sort.{name}': 'No float vector or NaN ordering in this profile.'
       for name in ('Float64s', 'Float64sAreSorted', 'SearchFloat64s')},
    **{f'sort.{name}': 'No sort.Interface adapter in this profile.'
       for name in ('IsSorted', 'Reverse', 'Sort', 'Stable')},
    **{f'sort.{name}': 'No reflected arbitrary-slice adapter in this profile.'
       for name in ('Slice', 'SliceIsSorted')},
}


def digest(data):
    return sha256(data).hexdigest()


def inputs():
    sources = {Path(s) for group in files.values() for s in group}
    sources.update((suite / 'oracle.go', suite / 'compare.mjs',
                    Path('tools/parity/ordering.py')))
    return {str(s): digest((root / s).read_bytes()) for s in sorted(sources)}


def render(result):
    pin = json.loads((library.ref / 'pins.json').read_text())['go']
    if pin != reviewed or result['go'] != pin or result['version'] != version:
        raise ValueError('review changed Go pin')
    if result['sources'] != inputs():
        raise ValueError('rerun changed ordering inputs')
    for key in ('compiler', 'corpus'):
        if not re.fullmatch('[0-9a-f]{64}', result[key]):
            raise ValueError('invalid digest for ' + key)
    if result['counts'] != {k: v[1] for k, v in contracts.items()}:
        raise ValueError('incomplete ordering measurements')
    if result['exports'] != sorted(contracts.keys() | gaps.keys()):
        raise ValueError('changed Go function inventory')
    packages = {r['name'] for r in library.read(library.ref/'inventory.tsv')
                if r['language'] == 'go' and r['kind'] == 'library'}
    rows = ['package\toperation\tdisposition\twavelet\ttarget\tchecks\tbounds']
    for name in result['exports']:
        pkg, method = name.split('.')
        if pkg not in packages:
            raise ValueError('missing pinned reference ' + pkg)
        if name in contracts:
            call, count, note = contracts[name]
            row = pkg, method, 'partial', call, 'web-js', str(count), note
        else:
            row = pkg, method, 'missing', '-', '-', '0', gaps[name]
        rows.append('\t'.join(row))
    return '\n'.join(rows) + '\n'


def verify(compiler):
    env = dict(os.environ, GOWORK='off', GOPROXY='off', GOTOOLCHAIN='local',
               WVL_STDLIB=str(root/'stdlib'), WVL_REFERENCE='/disabled')
    def run(*args):
        return subprocess.check_output(args, env=env, cwd=root)

    installed = run('go', 'env', 'GOVERSION').decode().strip()
    if installed != version:
        raise ValueError('expected ' + version + ', got ' + installed)
    exports = []
    for pkg in ('cmp', 'sort'):
        docs = run('go', 'doc', '-all', pkg).decode()
        exports.extend(pkg+'.'+n for n in re.findall(
            r'^func ([A-Z]\w*)', docs, re.M))
    compiler = compiler.resolve()
    before = inputs()
    corpus = run('go', 'run', suite/'oracle.go')
    binary = digest(compiler.read_bytes())
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        for name, sources in files.items():
            run(compiler, 'web', names[name], *sources,
                '-o', base/(name+'.mjs'))
        command = ['node', suite/'compare.mjs', base]
        counts = json.loads(subprocess.check_output(
            command, input=corpus, env=env, cwd=root))
        # Returning an upper bound for equal elements breaks SearchInts.
        original = (root / files['int'][0]).read_text()
        changed = original.replace('past && Ints_get(xs, mid) == target',
                                   'Ints_get(xs, mid) == target')
        if changed == original:
            raise ValueError('integer mutation did not apply')
        mutant = base/'mutant.rs.wvl'
        mutant.write_text(changed)
        (base/'int.mjs').rename(base/'good.mjs')
        run(compiler, 'web', 'IntOrder', mutant, '-o', base/'int.mjs')
        failure = subprocess.run(command, input=corpus, capture_output=True,
                                 env=env, cwd=root)
        marker = b'AssertionError [ERR_ASSERTION]: sort.SearchInts'
        if not failure.returncode or marker not in failure.stderr:
            raise ValueError('wrong or undetected lower bound mutation')
    if before != inputs() or binary != digest(compiler.read_bytes()):
        raise ValueError('inputs changed during verification')
    return dict(go=json.loads((library.ref/'pins.json').read_text())['go'],
                version=installed, exports=sorted(exports), counts=counts,
                compiler=binary, corpus=digest(corpus), sources=before)


def check():
    saved = json.loads(receipt.read_text())
    if table.read_text() != render(saved):
        raise ValueError('stale ordering disposition table')
    return saved


def replay(compiler):
    saved = check()
    actual = verify(compiler)
    render(actual)
    if actual['corpus'] != saved['corpus']:
        raise ValueError('changed Go corpus')
    print('Verified', sum(actual['counts'].values()), 'Go comparisons')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--wvl', type=Path)
    parser.add_argument('--record', action='store_true')
    args = parser.parse_args()
    if args.record and not args.wvl:
        parser.error('--record requires a rebuilt --wvl')
    if args.record:
        result = verify(args.wvl)
        table.write_text(render(result))
        content = json.dumps(result, sort_keys=True, indent=2)
        receipt.write_text(content+'\n')
        print('Recorded', sum(result['counts'].values()), 'Go comparisons')
    elif args.wvl:
        replay(args.wvl)
    else:
        check()
        print('Saved cmp and sort evidence is consistent')


if __name__ == '__main__':
    main()
