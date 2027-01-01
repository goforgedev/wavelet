"""Exercise actual LawSpec workflow bindings and first-error propagation."""
from pathlib import Path
from tempfile import TemporaryDirectory
import shutil
import subprocess
import sys


def main():
    wvl = Path(shutil.which(sys.argv[1])).absolute()
    fixtures = Path(__file__).resolve().parent
    with TemporaryDirectory() as directory:
        tmp = Path(directory)

        def call(*args, reject=False):
            result = subprocess.run([wvl, 'spec', *args], cwd=tmp,
                                    text=True, capture_output=True)
            log = result.stdout + result.stderr
            assert result.returncode in ((1, 2) if reject else (0,)), (args, log)
            return log

        order = tmp / 'order.lawspec'
        bindings = tmp / 'order.rs.wvl'
        shutil.copyfile(fixtures / order.name, order)
        source = (fixtures / bindings.name).read_text()
        bindings.write_text(source)
        report = call('check', order)
        assert '10 laws, 2 quantified, 2 external functions' in report, report
        rows = call('emit', order, '--view', 'inventory').splitlines()[1:]
        assert [row.split('\t')[2] for row in rows] == ['validateOrder', 'priceOrder']
        generated = tmp / 'model.rs.wvl'
        call('generate', order, '--target', 'wavelet', '-o', generated)
        code = generated.read_text()
        assert 'fn spec_placeOrder(' in code and 'bind_placeOrder' not in code
        args = ('test', order, '--bindings', bindings, '--engine', 'standalone')
        assert 'passed' in call(*args, '--seed', '314', '--count', '512')
        if '--browser' in sys.argv:
            assert 'passed' in call(*args, '--target', 'browser', '--count', '64')
        for old, replacement, expected in [
                ('if id == ""', 'if id == "never"', 'requires failed'),
                ('Tag_InvalidOrderId()', 'Tag_InvalidQuantity()',
                 'validation errors keep their identity'),
                ('if total > 20000', 'if total >= 20000', 'failed law')]:
            assert old in source
            bindings.write_text(source.replace(old, replacement))
            log = call(*args, '--count', '32', reject=True)
            assert expected in log, log

        broken_record = tmp / 'record.lawspec'
        for fields in ['id = id, id = quantity', 'id = id', 'id = id, quantity = id']:
            broken_record.write_text(order.read_text().replace(
                'id = id, quantity = quantity', fields, 1))
            call('check', broken_record, reject=True)
        print('Sequential ordering laws, record binders and three mutants passed')
        flow = '''unit sample.process
workflow settle :: Int32 -> Either Text Int32 is
  initial :: Int32 -> Either Text Int32
  then finish :: Int32 -> Int32
end workflow
law "|right lifts| is definition: settle 2 = Right 42 end definition end law
law "|stop| is definition: prelude.isLeft (settle 0) end definition end law
law "|exact| is definition: settle 0 = Left "first" end definition end law
end unit
'''
        scalar = tmp / 'scalar.lawspec'
        scalar.write_text(flow)
        skeleton = call('emit', scalar, '--view', 'bindings')
        bindings.write_text(skeleton + '''
fn implement_bind_initial(n: Int) -> Either_4_Text_Int32 {
    if n == 0 { Left_Either_4_Text_Int32("first") }
    else { Right_Either_4_Text_Int32(n) }
}
fn implement_bind_finish(n: Int) -> Int requires {n != 0} { n + 40 }
''')
        assert 'passed' in call('test', scalar, '--bindings', bindings,
                                '--engine', 'standalone')
        generated.unlink()
        for old, new, expected in [
                ('finish :: Int32', 'finish :: Bool', 'wrong workflow input'),
                ('finish :: Int32 -> Int32', 'finish :: Int32 -> Bool',
                 'wrong final workflow result'),
                ('initial :: Int32 -> Either Text', 'initial :: Int32 -> Either Bool',
                 'incompatible workflow error'),
                ('finish :: Int32', 'initial :: Int32', 'duplicate workflow step'),
                ('initial :: Int32', 'settle :: Int32', 'duplicate workflow step'),
                ('then finish', 'retry fixed 10ms 3\n  then finish', 'unsupported workflow'),
                ('then finish', 'all then finish end all combine f\n  then finish',
                 'unsupported workflow'),
                ('prelude.isLeft (settle 0)', 'prelude.isLeft 0', 'requires Either')]:
            assert old in flow
            broken = flow.replace(old, new)
            scalar.write_text(broken)
            for command in [('check', scalar),
                            ('generate', scalar, '--target', 'wavelet', '-o', generated)]:
                log = call(*command, reject=True)
                assert expected in log and not generated.exists(), (new, log)
        # An effectful workflow cannot be called by a total model.
        scalar.write_text(flow.replace('end workflow', 'end workflow\n' +
            'function hide (n :: Int32) -> Either Text Int32 is settle n end function'))
        assert 'settle' in call('check', scalar, reject=True)
        print('Pure suffix lift and rejected stage, error, policy and type mismatches passed')


if __name__ == '__main__':
    main()
