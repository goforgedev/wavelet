"""Refuse incomplete, repeated and stale library evidence."""
from copy import deepcopy
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.parity import library


class Evidence(unittest.TestCase):
    report = json.loads((library.ref/'library-run.json').read_text())

    def test_stale(self):
        stale = deepcopy(self.report)
        stale['pins']['go'][1] = 'stale'
        with self.assertRaisesRegex(ValueError,'pin'):
            library.render(stale)

    def test_missing_module(self):
        partial = deepcopy(self.report)
        partial['modules'].popitem()
        with self.assertRaisesRegex(ValueError,'inventory'):
            library.render(partial)

    def test_incomplete(self):
        modules = self.report['modules']
        summary = f'Library group all verified {len(modules)} modules'
        lines = [f'{name} 1 Go comparisons passed\n{name} js passed'
                 for name in modules]
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/'log'
            for bad in (lines, [summary]+lines[1:], [summary,summary]+lines,
                        [summary,lines[0].splitlines()[1]]+lines):
                path.write_text('\n'.join(bad)+'\n')
                with self.assertRaises(ValueError):
                    library.observe(path,Path(__file__))
            path.write_text('\n'.join([summary]+lines))
            self.assertEqual(set(library.observe(path,Path(__file__))['modules']),
                             set(modules))


if __name__ == '__main__':
    unittest.main(argv=[sys.argv[0]])
