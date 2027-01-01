"""Check dependencies and report the next ready items from the release graph."""
import json
import sys
sys.dont_write_bytecode = True
from parity.features import validate
from pathlib import Path

tasks = json.loads((Path(__file__).resolve().parents[1] /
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
print(validate())
print(len(checked), 'checked,', len(ready), 'ready,', len(index) - len(eligible), 'waiting')
for key in sorted(ready):
    print(key, index[key]['title'], sep='\t')
