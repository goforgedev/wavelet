"""Run the original standalone unit. Only temporary copies are formatted."""
from hashlib import sha256
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


PIN = '9e1b873af09ac14474b41c740286af4a9324929ed93f86e6194e5b28fba5cd40'


def main():
    wvl = Path(shutil.which(sys.argv[1])).resolve()
    original = Path(sys.argv[2]).read_bytes()
    assert sha256(original).hexdigest() == PIN
    source = original.decode()
    bindings = Path(__file__).with_name('formatter.rs.wvl').read_text()
    with tempfile.TemporaryDirectory() as tmp:
        spec = Path(tmp) / 'currying.lawspec'
        module = Path(tmp) / 'bindings.rs.wvl'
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
            assert '7 laws, 3 quantified, 4 external functions' in report, report
            assert 'passed' in report, report
            print(report.strip())
        export = ('--target', 'wavelet', '-o', out)
        invoke(source, 'generate', *export)
        code = ''.join(out.read_text().split())
        for fragment in ['=fn(Int,Text)->Text', 'v_render(v_port,v_suffix)',
                         'lawCase3(v_port:Int,v_suffix:Text)', 'bind_trim(v_arg0)']:
            assert fragment in code, fragment
        out.unlink()
        for before, after, expected in [
                ('plusExact(x, y)', 'x', 'four-argument'),
                ('text_concat(prefix, field)', 'text_concat(field, prefix)',
                 'heterogeneous'),
                ('strip(s, 0, text_len(s))', 's', 'trim runs')]:
            assert before in bindings
            module.write_text(bindings.replace(before, after, 1))
            result = invoke(source, 'test', *args, reject=True)
            assert 'failed law' in result and expected in result, result

        # Compare source-level types before Int32 and Int64 lower to Int.
        for before, after in [
                ('sumFour 1 2)', 'sumFour 1)'),
                ('sumFour 1 2)', 'sumFour 1 x)'),
                ('render port suffix', 'render suffix port'),
                ('render port suffix', 'render port'),
                ('render :: Int32', 'render :: Text'),
                ('referenceFormat :: Text -> Bool -> Int32',
                 'referenceFormat :: Text -> Bool -> Int64'),
                ('(format "port:" true)', '(format true "port:")'),
                ('(format "port:" true)', '(format "port:" true 1)'),
                ('(format "port:" true)', 'trim'),
                ('trim    :: Text -> Text', 'trim    :: Text -> Int32'),
                (' . trim)', ' . unknown)')]:
            assert before in source, before
            invoke(source.replace(before, after, 1), 'generate', *export,
                   reject=True)
            assert not out.exists()
        print('Three adapter mutants and eleven invalid applications rejected')


if __name__ == '__main__':
    main()
