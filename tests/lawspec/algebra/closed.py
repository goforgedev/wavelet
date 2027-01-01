"""Check closed binary laws, generated inputs, and rejected lookalikes."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def main():
    wvl = Path(shutil.which(sys.argv[1])).resolve()
    with tempfile.TemporaryDirectory() as tmp:
        source = Path(__file__).with_suffix('.lawspec').read_text()
        spec = Path(tmp) / 'closed.lawspec'
        generated = Path(tmp) / 'sample.rs.wvl'

        def invoke(text, mode, *args, reject=False):
            spec.write_text(text)
            p = subprocess.run([wvl, 'spec', mode, spec, *args], cwd=tmp,
                               capture_output=True, text=True)
            result = p.stdout + p.stderr
            assert p.returncode in ((1, 2) if reject else (0,)), result
            return result

        args = ('--engine', 'standalone', '--count', '256')
        report = invoke(source, 'test', *args)
        assert '4 laws, 3 quantified' in report and 'passed' in report, report
        if '--browser' in sys.argv:
            assert 'passed' in invoke(source, 'test', *args, '--target', 'browser')
        export = ('--target', 'wavelet', '-o', generated)
        invoke(source, 'generate', *export)
        flat = ''.join(generated.read_text().split())
        for needle in ['lawCase1(v_x:Int,v_y:Int)',
                       'lawCase2(v_x:Int,v_y:Int,v_z:Int)',
                       'lawCase3()', 'lawCase4(v_x:Int)']:
            assert needle in flat, needle
        generated.unlink()
        for before, after in [
                ('a < b', 'a = a'),
                ('smaller x (smaller y z) = 2', 'smaller x (smaller y z) = 9')]:
            assert before in source
            bad = source.replace(before, after)
            assert 'failed law' in invoke(bad, 'test', *args, reject=True)
        for before, after in [
                ('commutative| smaller', 'commutative| missing'),
                ('commutative| smaller', 'commutative| smaller smaller'),
                ('commutative| smaller', 'commutative| unary'),
                ('commutative| smaller', 'commutative| mixed'),
                ('associative| smaller', 'associative| wrong')]:
            bad = source.replace(before, after).replace(
                'law "|order|', '''unary :: Int32 -> Int32
mixed :: Int32 -> Bool -> Int32
wrong :: Int32 -> Int32 -> Bool
law "|order|''')
            invoke(bad, 'generate', *export, reject=True)
            assert not generated.exists()
        print('Closed laws, generated input arities and rejection controls passed')


if __name__ == '__main__':
    main()
