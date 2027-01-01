"""Keep the CLI's production blocker list aligned with the release graph."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

repo = Path(__file__).resolve().parents[2]
wvl = Path(shutil.which(sys.argv[1])).resolve()
source = json.loads((repo/'docs/roadmap/frontier.json').read_text())
report = subprocess.run([sys.executable,'-B','tools/frontier.py','--release'],
                        cwd=repo, capture_output=True, text=True)
keys = sorted(row.split('\t')[0] for row in report.stdout.splitlines() if '\t' in row)
assert report.returncode == int(bool(keys)), report.stderr

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    kit = root/'compiler/driver/kit.rs.wvl'
    graph = root/'docs/roadmap/frontier.json'
    for path in (kit, graph):
        path.parent.mkdir(parents=True)
    kit.write_text('fn version() -> Text { "0.0.0" }\n')

    def refuse(nodes, op, why, version='1.0.0'):
        graph.write_text(json.dumps(nodes))
        p = subprocess.run([wvl,'release',op,version], cwd=root,
                           capture_output=True, text=True, timeout=10)
        assert p.returncode and why in p.stderr, (why,p)
        assert not (root/'.artifacts').exists()

    for op in ('check','build'):
        if keys:
            refuse(source, op, 'production qualification incomplete: '+', '.join(keys))
        # A complete minimal graph reaches the next check. Version mismatch
        # prevents the fixture from ever creating a real release.
        deps = ['language1','commonLibrary','cloud1','operational1']
        clean = [dict(key='prodEvidence',needs=deps,done=True)]
        clean += [dict(key=k,needs=[],done=True) for k in deps]
        refuse(clean, op, 'source is 0.0.0')
        refuse(clean + [clean[0]], op, 'duplicate release gate')
        refuse(clean + [dict(key='new',release='1.0',needs=[],done=False)],
               op, 'detached production gate')
        refuse(clean[:-1], op, 'invalid release dependency')
        refuse([dict(key='prodEvidence',needs=['prodEvidence'])], op,
               'invalid release dependency')
        refuse([], op, 'source is 0.0.0', '1.0.0-beta.1')
        refuse([], op, 'source is 0.0.0', '0.25.0')
print('Production release checks, open graph and development versions passed')
