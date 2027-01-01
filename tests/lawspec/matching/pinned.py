"""Verify the pinned standalone matching examples and make each fail."""
from hashlib import sha256
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


PIN = '1be21b5d6b901a8131f230f1ac1d6aaf3518b1ef256b22641b02907e2e648550'


def main():
    wvl = Path(shutil.which(sys.argv[1])).resolve()
    original = Path(sys.argv[2]).read_bytes()
    assert sha256(original).hexdigest() == PIN
    source = original.decode()
    with tempfile.TemporaryDirectory() as tmp:
        spec = Path(tmp) / 'matching.lawspec'
        out = Path(tmp) / 'sample.rs.wvl'

        def invoke(text, mode, *args, reject=False):
            spec.write_text(text)
            p = subprocess.run([wvl, 'spec', mode, spec, *args], cwd=tmp,
                               capture_output=True, text=True)
            result = p.stdout + p.stderr
            assert p.returncode in ((1, 2) if reject else (0,)), result
            return result

        args = ('--engine', 'standalone', '--count', '256')
        for target in (['js', 'browser'] if '--browser' in sys.argv else ['js']):
            report = invoke(source, 'test', *args, '--target', target)
            assert '4 laws, 4 quantified' in report and 'passed' in report, report
            print(report.strip())
        for before, after, name in [
                ('Cons head tail then Cons head tail',
                 'Cons head tail then tail', 'list patterns'),
                ('Absent then Absent', 'Absent then Present Absent', 'nested Maybe'),
                ('Left items then Left items',
                 'Left items then Right Absent', 'Either patterns'),
                ('Absent then 0', 'Absent then 1', 'matching can provide')]:
            assert before in source
            result = invoke(source.replace(before, after, 1), 'test', *args, reject=True)
            assert 'failed law ' + name in result, result
        for before, after, problem in [
                ('head tail then', 'head head then', 'duplicate list binding'),
                ('when Right optional then Right optional', '', 'incomplete case'),
                ('Present inner then', 'Absent then', 'duplicate case constructor'),
                (':: Int8)', ':: Bool)', 'type annotation'),
                (':: Int8)', ':: UInt8)', 'expected UInt8'),
                ('Absent then 0', 'Absent then 128', 'literal outside Int8'),
                ('when Nil then []', 'when Nil then [true]', 'expected Int8'),
                ('Right optional then Right optional',
                 'Right optional then Left optional', 'expected List_Int8')]:
            assert before in source
            result = invoke(source.replace(before, after, 1), 'generate',
                            '--target', 'wavelet', '-o', out, reject=True)
            assert problem in result and not out.exists(), result
        print('Four altered laws falsified and eight malformed matches rejected')


if __name__ == '__main__':
    main()
