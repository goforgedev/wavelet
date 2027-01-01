"""Exercise the exact standalone algebra unit and reject bad law operands."""
from hashlib import sha256
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


PIN = '7ea6efb5c02fc8367402cafd106ba72a87f1ddfaf18760489fd6c902fb32b88f'


def main():
    wvl = Path(shutil.which(sys.argv[1])).resolve()
    original = Path(sys.argv[2]).read_bytes()
    assert sha256(original).hexdigest() == PIN
    source = original.decode()
    bindings = Path(__file__).with_name('integer.rs.wvl').read_text()
    with tempfile.TemporaryDirectory() as tmp:
        spec = Path(tmp) / 'algebra.lawspec'
        module = Path(tmp) / 'integer.rs.wvl'
        out = Path(tmp) / 'sample.rs.wvl'

        def invoke(text, mode, *args, reject=False):
            spec.write_text(text)
            p = subprocess.run([wvl, 'spec', mode, spec, *args], cwd=tmp,
                               capture_output=True, text=True)
            result = p.stdout + p.stderr
            assert p.returncode in ((1, 2) if reject else (0,)), result
            return result

        args = ('--engine', 'standalone', '--count', '128', '--bindings', module)
        module.write_text(bindings)
        for target in (['js', 'browser'] if '--browser' in sys.argv else ['js']):
            report = invoke(source, 'test', *args, '--target', target)
            assert '42 laws, 19 quantified, 7 external functions' in report, report
            assert 'passed' in report, report
            print(report.strip())
        for before, after in [
                ('plusExact(x, y)', 'minusExact(x, y)'),
                ('timesExact(x, y)', 'plusExact(x, y)')]:
            assert before in bindings
            module.write_text(bindings.replace(before, after, 1))
            result = invoke(source, 'test', *args, reject=True)
            assert 'failed law' in result, result
        module.write_text('minusExact(x, y)'.join(
            bindings.rsplit('plusExact(x, y)', 1)))
        result = invoke(source, 'test', *args, reject=True)
        assert 'failed law subtraction has right division' in result, result
        for before, after in [
                ('identity| add 0', 'identity| add true'),
                ('identity| add 0', 'identity| add'),
                ('absorbing element| multiply 0', 'absorbing element| multiply x'),
                ('distributive| multiply add', 'distributive| multiply negateValue'),
                ('invertible| add negateValue', 'invertible| add multiply'),
                ('divisible| subtractValue divideLeft divideRight',
                 'divisible| subtractValue divideLeft'),
                ('divisible| subtractValue divideLeft divideRight',
                 'divisible| subtractValue divideLeft negateValue')]:
            assert before in source
            invoke(source.replace(before, after), 'generate', '--target',
                   'wavelet', '-o', out, reject=True)
            assert not out.exists()
        print('Three faulty adapters and seven invalid applications rejected')


if __name__ == '__main__':
    main()
