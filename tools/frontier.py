"""Check dependencies and report the next ready items from the release graph."""
import argparse
import csv
import json
import os
import subprocess
import sys
sys.dont_write_bytecode = True
from parity.features import validate
from pathlib import Path

root = Path(__file__).resolve().parents[1]
tasks = json.loads((root /
                   'docs/roadmap/frontier.json').read_text())
index = {t['key']: t for t in tasks}
if len(index) != len(tasks):
    raise ValueError('duplicate task')
checked = {k for k, t in index.items() if t['done']}
resolved = set()
while len(resolved) < len(tasks):
    batch = {k for k, t in index.items() if set(t['needs']) <= resolved}
    if batch <= resolved:
        raise ValueError(('missing or cyclic prerequisites', index.keys() - resolved))
    resolved.update(batch)
eligible = {k for k, t in index.items() if set(t['needs']) <= checked}
if checked - eligible:
    raise ValueError(('checked with unresolved dependencies', checked - eligible))
ready = eligible - checked
parser = argparse.ArgumentParser(description=__doc__)
group = parser.add_mutually_exclusive_group()
group.add_argument('--release', action='store_true',
                   help='list all unmet production dependencies and fail while 1.0 is blocked')
group.add_argument('--starts', action='store_true',
                   help='show independent checks and remaining exit dependencies')
group.add_argument('--start', nargs='+', metavar='KEY',
                   help='run entry checks without changing acceptance status')
parser.add_argument('--atlas', type=Path, help='private Atlas checkout')
parser.add_argument('--wvl', type=Path, help='compiler rebuilt from this tree')
args = parser.parse_args()


def atlas(key):
    return index[key]['group'] == 'Atlas' or key == 'mapLayers'


def scripts(key):
    return index[key].get('start', [])


for key in index:
    for path in scripts(key):
        if Path(path).suffix not in (".sh", ".py") or not (root / path).is_file():
            raise ValueError(('missing entry check', key, path))
def dependencies(key):
    found = set()
    todo = [key]
    while todo:
        name = todo.pop()
        if name not in found:
            found.add(name)
            todo.extend(index[name]['needs'])
    return found


def workloads():
    path = root / 'docs/roadmap/library.tsv'
    with path.open() as source:
        matrix = list(csv.DictReader(source, delimiter='\t'))
    if not matrix or len({row['workload'] for row in matrix}) != len(matrix):
        raise ValueError('missing or duplicate standard library workload')
    for row in matrix:
        point = (root / row['entry_evidence']).resolve()
        if (not row['workload'] or not row['remaining_acceptance'] or
                not point.is_file() or not point.is_relative_to(root / 'tests')):
            raise ValueError(('invalid workload evidence', row))
    return matrix


release = dependencies('prodEvidence')
required = {t['key'] for t in tasks if t.get('release') == '1.0'}
if required - release:
    raise ValueError(('detached 1.0 requirements', sorted(required - release)))
matrix = workloads()
print(validate(), flush=True)
print(len(checked), 'checked,', len(ready), 'ready,', len(index) - len(eligible), 'waiting')
if args.release:
    pending = release - checked
    print(len(matrix), 'library workloads,', len(pending), 'open 1.0 gates')
    for key in sorted(pending):
        missing = sorted(set(index[key]['needs']) - checked)
        print(key, index[key]['title'], ','.join(missing) or 'ready', sep='\t')
    sys.exit(int(bool(pending)))
elif args.starts:
    for key in sorted(index.keys() - checked):
        pending = sorted(set(index[key]['needs']) - checked)
        steps = ['atlas'] if atlas(key) else scripts(key)
        print(key, ','.join(steps) or '-', ','.join(pending) or '-', sep='\t')
elif args.start:
    keys = list(dict.fromkeys(args.start))
    for key in keys:
        if key not in index or not (atlas(key) or scripts(key)):
            parser.error(f'{key} has no independent entry check')
    private = [key for key in keys if atlas(key)]
    public = [key for key in keys if not atlas(key)]
    if private and not (args.atlas and
                        (args.atlas / 'wavelet/parity/audit/start.mjs').is_file()):
        parser.error('supply --atlas with an Atlas checkout containing the entry runner')
    if public and not (args.wvl and args.wvl.is_file() and os.access(args.wvl, os.X_OK)):
        parser.error('supply --wvl with a rebuilt compiler executable')
    results = {}
    if private:
        results['Atlas'] = subprocess.run(
            ['node', 'wavelet/parity/audit/start.mjs', *private],
            cwd=args.atlas).returncode
    for key in public:
        for path in scripts(key):
            if path not in results:
                print('Running', path, flush=True)
                runner = [sys.executable, '-B'] if path.endswith('.py') else ['bash']
                results[path] = subprocess.run(
                    [*runner, path, args.wvl.resolve()], cwd=root,
                    env=dict(os.environ, WVL_STDLIB=str(root / 'stdlib'))).returncode
        passed = all(results[s] == 0 for s in scripts(key))
        print('PASS' if passed else 'FAIL', 'entry', key, flush=True)
    sys.exit(int(any(results.values())))
else:
    for key in sorted(ready):
        print(key, index[key]['title'], sep='\t')
