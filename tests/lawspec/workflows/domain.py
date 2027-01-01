"""Run the original standalone ordering unit. Never edit the input checkout."""
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def main():
    wvl = Path(shutil.which(sys.argv[1])).absolute()
    fixture = Path(__file__).resolve().parents[3] / 'examples/lawspec/ordering'
    original = Path(sys.argv[2]).read_bytes()
    # examples/specs/domain_modeling.lawspec at 7f8df8192dd8368255819eddd1c7530644c8160b
    assert hashlib.sha256(original).hexdigest() == '04310f5fa6fe3e1de6a407426ae171589aa0bf7319caa903382c7bf3f4750ed7'
    good = (fixture / 'domain.rs.wvl').read_text()
    with tempfile.TemporaryDirectory() as work:
        temp = Path(work)
        spec = temp / 'domain_modeling.lawspec'
        adapter = temp / 'domain.rs.wvl'

        def invoke(source=original, bindings=good, flags=(), failure=None):
            # Every invocation starts with a fresh byte-identical copy. The
            # CLI's normal formatter may update its own scratch input.
            spec.write_bytes(source)
            adapter.write_text(bindings)
            r = subprocess.run([wvl, 'spec', 'test', spec, '--engine', 'standalone',
                                '--bindings', adapter, '--count', '512', '--seed',
                                '42', *flags], text=True, capture_output=True, cwd=temp)
            log = r.stdout + r.stderr
            if failure:
                assert r.returncode in (1, 2) and failure in log, log
            else:
                assert r.returncode == 0 and '11 laws, 4 quantified, 3 external functions' in log, log
                print(log.splitlines()[-1])

        invoke()
        if '--browser' in sys.argv:
            invoke(flags=('--target', 'browser'))
        # Forge values in the adapter after validation. The model must
        # reject both a bad intermediate state and a bad final result.
        for old, new in [('Data_OrderId(id)', 'Data_OrderId("")'),
                         ('Data_UnitQuantity(q)', 'Data_UnitQuantity(1001)'),
                         ('Data_ValidatedOrder_id(x)', 'Data_OrderId("")')]:
            assert old in good
            invoke(bindings=good.replace(old, new), failure='requires failed')
        invoke(bindings=good.replace('List_Int32_get(Data_NonEmptyList_value(x), 0)',
                                    '0'), failure='failed law')
        for old, new, message in [
                ('q = UnitQuantity 1000', 'q = UnitQuantity 0', 'requires failed'),
                ('q = UnitQuantity 1000', 'q = UnitQuantity 1001', 'requires failed'),
                ('q = UnitQuantity 1000', 'q = OrderId "not a quantity"', 'expected'),
                ('xs :: NonEmptyList Int32', 'xs :: NonEmptyList Bool', 'expected Int32'),
                ('xs :: NonEmptyList Int32', 'xs :: NonEmptyList', 'expected Int32')]:
            assert old.encode() in original
            invoke(original.replace(old.encode(), new.encode()), failure=message)
        misuse = b"""unit sample.guard
wrapper NonEmptyList (a :: Type) is List a where prelude.length value > 0 end wrapper
function total (x :: NonEmptyList Int32) -> Int32 is 1 end function
law "|Empty| is definition: total (NonEmptyList []) = 1 end definition end law
end unit
"""
        spec.write_bytes(misuse)
        r = subprocess.run([wvl, 'spec', 'test', spec, '--engine', 'standalone'],
                           text=True, capture_output=True, cwd=temp)
        assert r.returncode != 0 and 'requires failed' in r.stderr, (r.stdout, r.stderr)
        assert Path(sys.argv[2]).read_bytes() == original
        print('Wrapper constructors, adapter boundaries and list specialization passed')


if __name__ == '__main__':
    main()
