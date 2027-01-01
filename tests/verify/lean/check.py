"""Reconstruct closed declarations only after checking their Wavelet receipts."""
from copy import deepcopy
from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from translate import SOURCES, translate, lower

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
WVL = sys.argv[1]
NAMES = [*SOURCES.values(), 'byCases', 'count', 'countIndex', 'appendCount',
         'transferCount']
MODULES = ['Indexed', 'Issued', 'Uses']


def command(*args, reject=None):
    p = subprocess.run(args, text=True, capture_output=True, timeout=60)
    output = p.stdout + p.stderr
    if reject is None:
        if p.returncode:
            raise RuntimeError(output)
    elif p.returncode <= 0 or reject not in output:
        raise RuntimeError(f'wrong rejection for {args}: {output}')
    return p.stdout


def nanoda(file, reject=None):
    config = {'export_file_path': file, 'num_threads': 1, 'nat_extension': True,
              'pp_to_stdout': True, 'pp_declars': [], 'print_success_message': True,
              'permitted_axioms': [], 'unpermitted_axiom_hard_error': True}
    Path('nanoda.json').write_text(json.dumps(config))
    return command('nanoda_bin', 'nanoda.json', reject=reject)


def snapshot():
    files = ['receipt.json', *SOURCES, 'proofs.jsonl']
    files += [m + ext for m in MODULES for ext in ['.lean', '.olean']]
    return {file: sha256(Path(file).read_bytes()).hexdigest() for file in files}


def verify(snapshot_before):
    if snapshot_before != snapshot():
        raise ValueError('stale dependency or output')
    receipt = json.loads(Path('receipt.json').read_text())
    if translate(receipt) != Path('Issued.lean').read_text():
        raise ValueError('declarations changed')
    command(WVL, 'kernelcheck', *SOURCES, '--replay', 'receipt.json')
    replay = command('leanchecker', '-v', *MODULES)
    for name in MODULES:
        assert f'replaying {name}' in replay, replay
    result = command('leanchecker', '--from-export', 'proofs.jsonl')
    assert 'accepts the solution' in result, result
    result = nanoda('proofs.jsonl')
    assert 'declarations with no errors' in result, result
    print(result.strip())


def export_mutant():
    records = [json.loads(line) for line in Path('proofs.jsonl').read_text().splitlines()]
    idx = next(r['in'] for r in records if r.get('str') == {'pre': 0, 'str': 'wInvolution'})
    term = next(r['thm'] for r in records if r.get('thm', {}).get('name') == idx)
    # Retain the claim and all imports, substitute the universe for its proof.
    term['value'] = next(r['ie'] for r in records if r.get('sort') == 1)
    Path('mutant.jsonl').write_text(''.join(
        json.dumps(r, separators=(',', ':')) + '\n' for r in records))
    command('leanchecker', '--from-export', 'mutant.jsonl',
            reject="declaration type mismatch, 'wInvolution'")
    nanoda('mutant.jsonl', reject='self.def_eq')


def negatives(receipt, pins):
    for source, reason in [
        ('def bad : Type 0 := Type 0', 'Type mismatch'),
        ('theorem bad : true = false := rfl', 'Type mismatch'),
        ('def bad (n : Nat) : Nat := bad n', 'fail to show termination')]:
        Path('Invalid.lean').write_text(source + '\n')
        command('lean', 'Invalid.lean', reject=reason)

    for wrong in [
        {'term': ['U', 0], 'type': ['U', 0]},
        {'term': ['refl', ['Bool'], ['true']],
         'type': ['Eq', ['Bool'], ['true'], ['false']]}]:
        Path('bad.json').write_text(json.dumps(wrong))
        out = command(WVL, 'kernelcheck', 'bad.json', reject='Wavelet:')
        assert not out

    # A different valid term at the same path is still a stale receipt.
    f = Path('examples/kernel/involution.json')
    saved = f.read_bytes()
    declaration = json.loads(saved)
    declaration['term'] = ['app', ['lam', declaration['type'], ['var', 0]], declaration['term']]
    f.write_text(json.dumps(declaration))
    command(WVL, 'kernelcheck', *SOURCES)
    command(WVL, 'kernelcheck', *SOURCES, '--replay', 'receipt.json', reject='Wavelet:')
    f.write_bytes(saved)
    changed = deepcopy(receipt)
    changed['declarations'][0]['term'] = '0' * 64
    for operation, message in [
            (lambda: translate(changed), 'receipt mismatch'),
            (lambda: lower(['mu', ['Bool']]), 'unsupported term')]:
        try:
            operation()
        except ValueError as error:
            assert message in str(error)
        else:
            raise RuntimeError('unsafe translation')

    # Old object files must not cover a change to an imported declaration.
    for path in ['Indexed.lean', 'Indexed.olean', 'Issued.lean']:
        file = Path(path)
        original = file.read_bytes()
        file.write_bytes(original + b'\n')
        try:
            verify(pins)
        except ValueError as exc:
            assert 'stale dependency' in str(exc)
        else:
            raise RuntimeError(f'accepted altered {file}')
        file.write_bytes(original)
    export_mutant()
    Path('Assumed.lean').write_text(
        'axiom invented : True\ntheorem manual : True := invented\n')
    command('lean', '-o', 'Assumed.olean', 'Assumed.lean')
    Path('assumed.jsonl').write_text(command('leanexport', 'Assumed', '--', 'manual'))
    nanoda('assumed.jsonl', reject='unpermitted axiom "invented"')


def main():
    if not __debug__:
        raise RuntimeError('Python assertions must be enabled')
    for path in SOURCES:
        Path(path).parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(ROOT / path, path)
    for module in ['Indexed', 'Uses']:
        shutil.copyfile(HERE / (module + '.lean'), module + '.lean')
    command(WVL, 'kernelcheck', *list(SOURCES)[:2], '--replay',
            ROOT / 'tests/host/kernel/archive.json')
    receipt = command(WVL, 'kernelcheck', *SOURCES)
    Path('receipt.json').write_text(receipt)
    Path('Issued.lean').write_text(translate(json.loads(receipt)))
    reviewed = json.loads((HERE / 'inputs.json').read_text())
    fixed = [*SOURCES, 'Indexed.lean', 'Uses.lean',
             'Issued.lean']
    current = {name: sha256(Path(name).read_bytes()).hexdigest() for name in fixed}
    if current != reviewed:
        raise ValueError(f'unreviewed inputs: {current}')
    checks = ''
    for module in MODULES:
        checks += command('lean', '-DwarningAsError=true', '-o', module + '.olean',
                          module + '.lean')
    for name in NAMES:
        assert f"'{name}' does not depend on any axioms" in checks, checks
    Path('proofs.jsonl').write_text(command('leanexport', 'Uses', '--', *NAMES))
    pins = snapshot()
    verify(pins)
    negatives(json.loads(receipt), pins)
    assert snapshot() == pins
    print('Wavelet receipt, Lean terms, independent Nanoda and rejection controls passed')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        os.chdir(tmp)
        os.environ.update(LEAN_PATH=tmp, WVL_REFERENCE=tmp + '/missing')
        main()
