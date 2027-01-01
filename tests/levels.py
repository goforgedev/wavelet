"""A passing sibling cannot promote an unfinished prerequisite."""
import json
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root/'tools'))
from levels import levels


def node(name, needs='', done=False):
    return dict(key=name, needs=needs.split(), done=done, evidence='test')


original = [node('a'), node('b'), node('c','b'), node('d','a c'), node('e','d')]
current = [node('a',done=True), *original[1:]]
assert levels(original,current,3)==[
    [('a','checked','-'), ('b','ready','-')],
    [('c','blocked','b')], [('d','blocked','c')]]
assert levels(original,current,1)==[levels(original,current,3)[0]]
for broken in [original[:-1], original+[original[0]],
               [*original[:-1],node('e','z')], [*original[:-1],node('e')],
               [dict(current[0],evidence=''),*original[1:]],
               [*original[:-1],node('e','d',True)]]:
    try:
        levels(original,broken,3)
    except ValueError:
        continue
    raise AssertionError(broken)
actual=json.loads((root/'docs/roadmap/frontier.json').read_text())
assert levels(actual,actual,1)[0]==[
    (k,'ready','-') for k in sorted(n['key'] for n in actual if not n['done']
    and set(n['needs']) <= {t['key'] for t in actual if t['done']})]
print('Frozen membership, joins, failed prerequisites and evidence checks passed')
