"""Exercise grouped LawSpec lets using a packaged or rebuilt wvl executable."""
from difflib import unified_diff
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


here = Path(__file__).resolve().parent
views = 'canonical py rs ml ex lisp logo law java'.split()
flags = ['--engine', 'standalone', '--seed', '42', '--count', '24']


def equal_text(path, expected):
    actual = path.read_text()
    if actual != expected:
        raise AssertionError(''.join(unified_diff(
            expected.splitlines(True), actual.splitlines(True),
            fromfile='canonical', tofile=str(path))))


def round_trip(run, source, tmp):
    # Each subdirectory has a separate destination for the same unit name.
    # Convert all nine results back in one call and compare exact spelling.
    out = tmp / 'views'
    out.mkdir()
    for view in views:
        run('convert', source, '--to', view, '-o', out / view)
        suffix = '' if view == 'canonical' else '.' + view
        path = out / view / (source.stem + suffix + '.lawspec')
        if not path.is_file() or any(len(line) > 80 for line in
                                     path.read_text().splitlines()):
            raise AssertionError(path)
    run('fmt', '--check', out)
    restored = tmp / 'back'
    run('convert', out, '--to', 'canonical', '-o', restored)
    for view in views:
        equal_text(restored / view / source.name, source.read_text())
    return out / 'java' / (source.stem + '.java.lawspec')


def check(wvl, tmp):
    calls = 0

    def run(*args, bad=False, contains=''):
        nonlocal calls
        calls += 1
        proc = subprocess.run([wvl, 'spec', *args], cwd=tmp,
                              capture_output=True, text=True)
        log = proc.stdout + proc.stderr
        if proc.returncode != int(bad) or contains not in log:
            raise AssertionError((args, proc.returncode, log))
        return log

    def test(file):
        log = run('test', file, *flags, contains='js seed=42 count=24 passed')
        if '2 laws, 1 quantified, 0 external functions' not in log:
            raise AssertionError(log)

    nested = tmp / 'nested.lawspec'
    grouped = tmp / 'grouped.lawspec'
    shutil.copyfile(here / 'nested.input', nested)
    shutil.copyfile(here / 'grouped.lawspec', grouped)
    expected = grouped.read_text()

    # Execute each authored layout before applying any formatting.
    test(nested)
    test(grouped)
    run('fmt', nested)
    equal_text(nested, expected)
    run('fmt', '--check', nested, grouped)
    test(round_trip(run, grouped, tmp))

    def mutate(label, old, new):
        if expected.count(old) != 1:
            raise AssertionError((label, old))
        path = tmp / (label + '.lawspec')
        path.write_text(expected.replace(old, new))
        return path

    # A comparison in a binding's value uses the target expression
    # operator. Keep the assignment and both comments unchanged.
    conditions = tmp / 'conditions.lawspec'
    scope = tmp / 'scope.lawspec'
    for fixture in [conditions, scope]:
        shutil.copyfile(here / fixture.name, fixture)
        before = fixture.read_bytes()
        run('test', fixture, *flags, contains='count=24 passed')
        assert before == fixture.read_bytes()
    run('convert', conditions, '--to', 'java', '-o', tmp / 'java-binding')
    java = tmp / 'java-binding/conditions.java.lawspec'
    assert 'ok = a == 5' in java.read_text()
    run('convert', java, '--to', 'canonical', '-o', tmp / 'conditions-back')
    equal_text(tmp / 'conditions-back/conditions.lawspec', conditions.read_text())

    # Check the scope and type diagnostics, in addition to syntax failures.
    for name, old, new, reason in [
        ('forward', 'a = n + 1', 'a = old + 1', 'unknown name'),
        ('leak', 'shift 4 = 12', 'old = 5', 'unknown name'),
        ('sibling', 'end let\n    end for all',
         'end let and saved\n    end for all', 'unknown name'),
        ('self', 'a = n + 1', 'a = a + 1', 'unknown name'),
        ('type', 'a = a + 2', 'a = true', 'incompatible operands'),
        ('empty',
         '    a = n + 1\n    old = a\n    a = a + 2\n', '', 'Wavelet:'),
        ('missing-equals', 'old = a', 'old a', 'Wavelet:'),
        ('missing-value', 'old = a', 'old =', 'Wavelet:'),
        ('missing-in', '  in\n    a + old', '    a + old', 'Wavelet:'),
        ('missing-end', '  end let\nend function', 'end function', 'Wavelet:'),
    ]:
        run('check', mutate(name, old, new), bad=True, contains=reason)

    # A changed RHS must compile, execute and identify the first false law.
    changed = mutate('false', 'a = a + 2', 'a = a + 3')
    law = 'A binding reads its predecessor before shadowing it'
    run('test', changed, *flags, bad=True, contains='failed law ' + law)
    print(f'Grouped lets passed in {len(views)} views with {calls} CLI calls')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as folder:
        check(Path(shutil.which(sys.argv[1])).absolute(), Path(folder))
