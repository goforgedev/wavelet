"""Refuse incomplete, repeated and stale library evidence."""
from copy import deepcopy
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.parity import library, ordering


class OrderEvidence(unittest.TestCase):
    def test_published_rows(self):
        saved = ordering.check()
        self.assertEqual(sum(saved['counts'].values()), 5000)
        self.assertEqual(len(saved['exports']), 21)
        self.assertEqual(len(saved['counts']), 11)

    def test_stale_pin_and_inputs(self):
        changed = deepcopy(ordering.check())
        changed['go'][1] = 'stale'
        with self.assertRaisesRegex(ValueError, 'pin'):
            ordering.render(changed)
        stale = deepcopy(ordering.check())
        stale['sources'].pop('stdlib/math/int_order.rs.wvl')
        with self.assertRaisesRegex(ValueError, 'inputs'):
            ordering.render(stale)

    def test_missing_and_repeated_exports(self):
        for delta in [-1, 1]:
            changed = deepcopy(ordering.check())
            if delta == 1:
                changed['exports'].append('cmp.Compare')
            else:
                changed['exports'].remove('cmp.Or')
            with self.assertRaisesRegex(ValueError, 'inventory'):
                ordering.render(changed)

    def test_missing_or_unearned_comparisons(self):
        for name in ('sort.SearchInts', 'cmp.Or'):
            changed = deepcopy(ordering.check())
            changed['counts'][name] = 1
            with self.assertRaisesRegex(ValueError, 'measurements'):
                ordering.render(changed)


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

    def test_new_module(self):
        previous=deepcopy(self.report)
        previous['modules'].pop('Utf8Bytes')
        log='Utf8Bytes 7 Go comparisons passed\nUtf8Bytes js passed\n'
        done='Library focus Utf8Bytes verified\n'
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'log'
            for bad in [log,done,log+done+done,log+log+done,
                        log+done.replace('Utf8Bytes','ByteView')]:
                path.write_text(bad)
                with self.assertRaises(ValueError):
                    library.extend(previous,path,Path(__file__))
            path.write_text(log+done)
            added=library.extend(previous,path,Path(__file__))
            self.assertEqual(added['compiler'],previous['compiler'])
            self.assertEqual(added['modules']['Utf8Bytes']['comparisons'],7)
            self.assertIn('compiler',added['modules']['Utf8Bytes'])
            with self.assertRaises(ValueError):
                library.extend(added,path,Path(__file__))
            added['modules']['Utf8Bytes']['compiler']='stale'
            with self.assertRaisesRegex(ValueError,'digest'):
                library.render(added)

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
    # With no compiler argument, check the saved evidence only.
    if len(sys.argv) == 2 and not sys.argv[1].startswith('-'):
        ordering.replay(Path(sys.argv[1]))
    unittest.main(argv=[sys.argv[0]])
