"""Run order and algebra examples with real bindings in every LawSpec syntax."""
from pathlib import Path
from shutil import which
from subprocess import run
from tempfile import TemporaryDirectory
import sys


def exercise(compiler, original, implementation, count, summary,
             break_adapter, expected_error):
    source = original.read_bytes()
    bindings = implementation.read_bytes()
    for view in 'canonical py rs ml ex lisp logo law java'.split():
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            adapter = root / implementation.name
            adapter.write_bytes(bindings)

            def command(*args, bad=False):
                process = run([compiler, 'spec', *args], cwd=root,
                              text=True, capture_output=True)
                result = process.stdout + process.stderr
                if process.returncode not in ((1, 2) if bad else (0,)):
                    raise AssertionError((view, result))
                return result

            command('convert', original, '--to', view, '-o', 'out')
            spec, = (root / 'out').glob('*.lawspec')
            shown = spec.read_bytes()
            assert max(map(len, shown.decode('utf-8').splitlines())) <= 80
            command('fmt', '--check', spec)
            command('convert', spec, '--to', 'py', '-o', 'back')
            assert (root / 'back' / original.name).read_bytes() == source
            args = ('test', spec, '--bindings', adapter, '--engine',
                    'standalone', '--seed', '42', '--count', count)
            success = command(*args)
            assert summary in success, success
            assert 'passed' in success, success
            invalid = break_adapter(bindings)
            assert invalid != bindings
            adapter.write_bytes(invalid)
            failure = command(*args, bad=True)
            assert expected_error in failure, failure
            assert spec.read_bytes() == shown
            print(view, summary, 'passed and detected a faulty adapter')
    assert original.read_bytes() == source


if __name__ == '__main__':
    compiler = Path(which(sys.argv[1])).absolute()
    repo = Path(__file__).resolve().parents[3]
    examples = repo / 'examples/lawspec'
    order = examples / 'ordering'
    exercise(compiler, order / 'domain_modeling.py.lawspec',
             order / 'domain.rs.wvl', '512',
             '11 laws, 4 quantified, 3 external functions',
             lambda b: b.replace(b'Data_UnitQuantity(q)',
                                 b'Data_UnitQuantity(1001)'),
             'requires failed')
    exercise(compiler, examples / 'algebra/algebra.py.lawspec',
             repo / 'tests/lawspec/algebra/integer.rs.wvl', '128',
             '42 laws, 19 quantified, 7 external functions',
             lambda b: b'minusExact(x, y)'.join(b.rsplit(b'plusExact(x, y)', 1)),
             'failed law subtraction has right division')
