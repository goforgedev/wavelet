"""Optional comparison with the separately archived Wavelet 0.23 checker."""
import json
from pathlib import Path
import subprocess
import sys

compiler = Path(sys.argv[1]).resolve()
reference = Path(sys.argv[2]).resolve()
sys.path.insert(0, str(reference))
from wavelet import declarations, kernel

inputs = sorted(p.relative_to(reference) for name in (
    'examples/kernel', 'examples/collections', 'examples/laws/closed'
) for p in (reference / name).glob('*.json'))
if len(inputs) != 7:
    raise ValueError('expected seven archived declarations')
for mode in ('infer', 'normalize'):
    report = json.loads(subprocess.check_output(
        [compiler, 'kernelcheck', '--' + mode, *inputs], cwd=reference))
    if report['trust'] != 'kernel-checked':
        raise ValueError(report['trust'])
    if len(inputs) != len(report['declarations']):
        raise ValueError('incomplete kernel report')
    for path, entry in zip(inputs, report['declarations']):
        term, claim = declarations.read_declaration(reference / path)
        kernel.check(term, claim)
        expected = json.loads(json.dumps(getattr(kernel, mode)(term)))
        if str(path) != entry['source'] or entry[mode] != expected:
            raise ValueError(f'{mode} disagreement for {path}')
    print(f'{len(inputs)} independent {mode} comparisons passed')
