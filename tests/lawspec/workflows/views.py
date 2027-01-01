"""Run the same wrapped order workflow in every LawSpec syntax."""
from pathlib import Path
from shutil import which
from subprocess import run
from tempfile import TemporaryDirectory
import sys


def main():
    compiler = Path(which(sys.argv[1])).absolute()
    fixture = Path(__file__).resolve().parents[3] / 'examples/lawspec/ordering'
    original = fixture / 'domain_modeling.py.lawspec'
    source = original.read_bytes()
    bindings = (fixture / 'domain.rs.wvl').read_bytes()
    for view in 'canonical py rs ml ex lisp logo law'.split():
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            adapter = root / 'domain.rs.wvl'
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
                    'standalone', '--seed', '42', '--count', '512')
            success = command(*args)
            assert '11 laws, 4 quantified, 3 external functions' in success, success
            assert 'passed' in success, success
            invalid = bindings.replace(b'Data_UnitQuantity(q)', b'Data_UnitQuantity(1001)')
            assert invalid != bindings
            adapter.write_bytes(invalid)
            failure = command(*args, bad=True)
            assert 'requires failed' in failure, failure
            assert spec.read_bytes() == shown
            print(view, '11 laws passed, forged quantity rejected')
    assert original.read_bytes() == source


if __name__ == '__main__':
    main()
