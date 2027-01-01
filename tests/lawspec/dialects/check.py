"""Exercise the installed command boundary, including loss and failure cases."""
import concurrent.futures
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[3]
views = 'canonical py rs ml ex lisp logo law java'.split()
gold = root / 'examples/lawspec/views'
wvl = Path(shutil.which(sys.argv[1])).absolute()
alias = [Path(shutil.which(sys.argv[2])).absolute()] if len(sys.argv)>2 else None


def suffix(d):
    return ('' if d == 'canonical' else '.' + d) + '.lawspec'


def snapshot(folder):
    return {str(f.relative_to(folder)): f.read_bytes()
            for f in folder.rglob('*') if f.is_file()}


def call(*args, bad=False, cwd=None, cli=None):
    out = subprocess.run([*(cli or [wvl, 'spec']), *args],
                         text=True, capture_output=True, cwd=cwd or tmp)
    if out.returncode not in ((1, 2) if bad else (0,)):
        raise AssertionError((args, out.returncode, out.stdout, out.stderr))
    return out.stdout + out.stderr


def matrix(src):
    base = tmp / src
    shutil.copytree(gold / src, base)
    before = snapshot(base)
    assert len(before) >= 14
    assert all(not b.endswith(b"\n\n") for b in before.values())
    assert all(max(map(len, b.decode().splitlines())) <= 80 for b in before.values())
    for dst in views:
        path = tmp / (src + '-' + dst)
        call('convert', base, '--to', dst, '-o', path)
        got, expected = snapshot(path), snapshot(gold / dst)
        assert got == expected, (src, dst, {k for k in got.keys() | expected.keys()
                                           if got.get(k) != expected.get(k)})
    call('fmt', '--check', base)
    call('fmt', base)
    call('fmt', base)
    assert snapshot(base) == before, src
    ext = suffix(src)
    def unit(name):
        return base / (name + ext)
    call('check', unit('data'))
    call('test', unit('window'), '--count', '128', '--engine', 'standalone')
    call('test', unit('cuts'), '--count', '128', '--engine', 'standalone')
    call('test', unit('indicator'), '--count', '64', '--engine', 'standalone')
    source = unit('indicator').read_text()
    assert 'using direct' in source
    false = tmp / (src + '-indicator' + ext)
    false.write_text(source.replace('using direct', 'using inverted', 1))
    assert 'failed law Positive logic' in call(
        'test', false, '--engine', 'standalone', bad=True)
    call('test', unit('quantifiers'), '--count', '64', '--engine', 'standalone')
    source = unit('quantifiers').read_text()
    assert 'grade != Heavy' in source
    false = tmp / (src + '-quantifiers' + ext)
    false.write_text(source.replace('grade != Heavy', 'grade != Light'))
    assert 'failed law An empty subset' in call(
        'test', false, '--engine', 'standalone', bad=True)
    call('test', unit('choice'), '--count', '128', '--engine', 'standalone')
    choice = tmp / (src + '-choice' + ext)
    source = unit('choice').read_text()
    assert 'alternate != Brass' in source
    choice.write_text(source.replace('alternate != Brass', 'alternate != alternate'))
    assert 'failed law Each finish' in call(
        'test', choice, '--engine', 'standalone', bad=True)
    call('test', unit('phrases'), '--count', '128', '--engine', 'standalone')
    # Separate a phrase from a similarly spelled ordinary function. Both
    # compile, but replacing the call must break the non-ASCII law.
    source = unit('phrases').read_text()
    false = tmp / (src + '-false' + ext)
    false.write_text(source.replace('"|flip value| value', 'flipValue value'))
    assert 'failed law 反転' in call(
        'test', false, '--engine', 'standalone', bad=True)
    call('test', unit('headers'), '--count', '128', '--engine', 'standalone')
    call('test', unit('atlas'), '--count', '128', '--engine', 'standalone')
    call('test', unit('counter'), '--bindings', tmp / 'counter.rs.wvl',
         '--engine', 'standalone')
    call('test', unit('project/application'), '--units', base / 'project',
         '--engine', 'standalone')
    report = call('test', unit('parcels'), '--engine', 'standalone')
    assert '5 laws, 1 quantified' in report, report
    source = unit('parcels').read_text()
    changed = tmp / (src + '-parcels' + ext)
    changed.write_text(source.replace(r'\"ready\"', r'\"missing\"'))
    assert 'failed law tracking / description: ready for collection' in call(
        'test', changed, '--engine', 'standalone', bad=True)
    call('test', unit('short'), '--count', '128', '--engine', 'standalone')
    source = unit('short').read_text()
    changed = tmp / (src + '-short' + ext)
    assert 'size < 9' in source
    changed.write_text(source.replace('size < 9', 'size < 8', 1))
    assert 'failed law small' in call(
        'test', changed, '--engine', 'standalone', bad=True)
    call('test', unit('review'), '--count', '128', '--engine', 'standalone')
    assert 'failed law A label cannot prove a claim' in call(
        'test', unit('negative/label'), '--engine', 'standalone', bad=True)
    call('test', unit('ordered'), '--count', '12', '--engine', 'standalone')
    assert 'failed law Integers are smaller' in call(
        'test', unit('negative/threshold'), '--engine', 'standalone', bad=True)
    assert call('prove', unit('volume')).count('— proved') == 2
    call('generate', unit('rules'), '--module', 'LawRules', '-o', tmp / (src+'.rs.wvl'))
    assert (tmp / (src+'.rs.wvl')).read_bytes() == (
        root/'stdlib/lawspec/structured/rules.rs.wvl').read_bytes()
    assert snapshot(base) == before
    print(src, len(views), 'conversions, canonical bytes, execution, rejection, bindings, proofs')


def documentation():
    source = (gold / 'canonical/parcels.lawspec').read_text()
    path = tmp / 'bad-parcels.lawspec'
    for old, new in [
            ('parcel = true', 'missing = true'),
            ('parcel = true', 'parcel = 7'),
            ('parcel = true', 'parcel = true parcel = true'),
            ('parcel = true', ''),
            ('```example `ready for collection`', '```example missing'),
            ('```"', '"'),
            ('expect true', 'expect 42'),
            ('expect true', 'expect true end example'),
            ('expect true', 'expect true end example end law end unit'),
            ('expect true', '')]:
        assert old in source
        path.write_text(source.replace(old, new, 1))
        call('check', path, bad=True)
    path.write_text(source.replace('expect true', 'expect false'))
    assert 'failed law total / description example 1' in call(
        'test', path, '--engine', 'standalone', bad=True)
    # A symbolic template checks its examples while reading the declaration.
    # Its documentation must not become a case of the next unrelated law.
    source = (gold / 'canonical/short.lawspec').read_text()
    end = source.index('end law', source.index('law inside'))
    path.write_text(source[:end] + '''  description:
    "```example
    size = 0
    expect size = 0
    ```"
  end description
''' + source[end:])
    assert '3 laws, 1 quantified' in call('test', path, '--engine', 'standalone')
    print('Validated description inputs, expectations and fence boundaries')


def legacy_members():
    source = '''unit example.queue
type Job is a record { label :: Text amount :: Int32 } end type
mailbox jobs of Job
mailbox alerts of events.Alert
mailbox notices of Unit
law "|Inside #S{title}| is
  definition:
    -- #S{comment} @S{comment}
    "#S{quoted}" in #S{"@S{quoted}", "#S{quoted}"} and
    #S{#S{}} = #S{#S{}}
  end definition
end law
end unit
'''
    path = tmp / 'queue.lawspec'
    path.write_text(source)
    for d in views:
        folder = tmp / ('queue-' + d)
        call('convert', path, '--to', d, '-o', folder)
        shown = folder / ('queue' + suffix(d))
        code = shown.read_text()
        for item in ('#S{title}', '#S{comment} @S{comment}', '"#S{quoted}"',
                     '"@S{quoted}"', 'mailbox jobs of Job',
                     'mailbox alerts of events.Alert', 'mailbox notices of Unit'):
            assert item in code, (d, item, code)
        sigil = '@' if d in ('py', 'ex') else '#'
        assert (sigil + 'S{' + sigil + 'S{}}') in code, (d, code)
        restored = tmp / ('restore-queue-' + d)
        call('convert', shown, '--to', 'canonical', '-o', restored)
        assert snapshot(restored) == snapshot(tmp / 'queue-canonical')
    assert path.read_text() == source
    for old, new in [
            ('mailbox jobs of Job', 'mailbox jobs of'),
            ('mailbox jobs of Job', 'mailbox 99 of Job'),
            ('mailbox jobs of Job', 'mailbox jobs of Job trailing'),
            ('mailbox jobs of Job', 'mailbox jobs of events.'),
            ('#S{#S{}}', '#S{#S{}'),
            ('#S{#S{}}', '# S{#S{}}'),
            ('#S{#S{}}', '@S{#S{}}')]:
        path.write_text(source.replace(old, new, 1))
        out = tmp / 'bad-queue'
        call('convert', path, '--to', 'py', '-o', out, bad=True)
        assert not out.exists()
    print('Set literal sigils, quoted text, comments and mailbox boundaries passed')


def model_views():
    source = '''unit example.work
handle Box
newBox :: Unit -> Box
push :: Box -> Unit
model counter :: shared Box by Integer is
  consistency eventual
  start newBox ~ 0
  push by ref.next when ref.open
  abstract ref.size
  invariant ref.live
end model
model tags of type shared Box behaves like SortedSet Int32 is
  start newBox
  insert as add
  checkTag as contains
end model
model pair :: shared Box by Pairing is
  start newBox by (Pairing record{ a = 0, b = -1 })
  push ~ bothUp
end model
law "|Always| is definition: true end definition end law
end unit
'''
    path = tmp / 'work.lawspec'
    path.write_text(source)
    for d in views:
        folder = tmp / ('model-' + d)
        call('convert', path, '--to', d, '-o', folder)
        shown = folder / ('work' + suffix(d))
        code = shown.read_text()
        for item in ('start newBox ~ 0', 'push by ref.next when ref.open',
                     'consistency eventual', 'abstract ref.size', 'insert as add',
                     'checkTag as contains', 'push ~ bothUp', 'b = -1'):
            assert item in code, (d, item, code)
        restored = tmp / ('restore-model-' + d)
        call('convert', shown, '--to', 'canonical', '-o', restored)
        assert snapshot(restored) == snapshot(tmp / 'model-canonical')
    assert path.read_text() == source
    for old, new in [
            ('counter ::', 'counter'),
            ('by Integer is', 'by is'),
            ('by Integer is', 'Integer is'),
            ('consistency eventual', 'consistency maybe'),
            ('consistency eventual', 'consistency eventual consistency causal'),
            ('push ~ bothUp', 'push ~ bothUp (junk)'),
            ('push ~ bothUp', 'push ~ bothUp ++'),
            ('counter ::', '[bad] counter ::'),
            ('start newBox ~ 0', 'start newBox ~'),
            ('start newBox ~ 0', 'start newBox'),
            ('start newBox ~ 0', 'start newBox ~ 0 start newBox ~ 1'),
            ('start newBox ~ 0', ''),
            ('push by ref.next when ref.open', ''),
            ('ref.next when', 'ref. when'),
            ('when ref.open', 'when'),
            ('invariant ref.live', 'invariant'),
            ('behaves like SortedSet Int32', 'behaves like SortedSet'),
            ('behaves like SortedSet Int32', 'behaves like KeyVal Int32'),
            ('behaves like SortedSet Int32', 'behaves like Integer'),
            ('insert as add', 'insert as offer'),
            ('insert as add', 'insert ~ add'),
            ('insert as add', 'insert as'),
            ('a = 0, b = -1', 'a = 0, b ='),
            ('end model', 'end type'),
            ('end model', '')]:
        assert old in source
        path.write_text(source.replace(old, new, 1))
        out = tmp / 'bad-model'
        call('convert', path, '--to', 'py', '-o', out, bad=True)
        assert not out.exists()
    # The same words still name plain adapter signatures.
    path.write_text('unit x model :: Unit -> Bool mailbox of type Unit -> Bool end unit')
    for d in views:
        call('convert', path, '--to', d, '--check')
    # No ignored declarations in a run of the trailing trivial law.
    for key, text in [('model', source), ('mailbox', source.replace(
            'handle Box', 'mailbox inbox of Unit\nhandle Box'))]:
        path.write_text(text)
        out = tmp / 'unsupported.rs.wvl'
        for args in [('check', path), ('test', path, '--engine', 'standalone'),
                     ('generate', path, '--target', 'wavelet', '-o', out)]:
            result = call(*args, bad=True)
            assert key + ' declarations currently support conversion only' in result, result
            assert not out.exists()
    print('Model commands and collection references preserved, execution refused')


def templates():
    source = (gold / 'canonical/short.lawspec').read_text()
    path = tmp / 'bad-template.lawspec'
    for old, new in [
            ('apply law inside 8', 'apply law missing 8'),
            ('apply law inside 8', 'apply law inside true'),
            ('apply law idempotent false', 'apply law idempotent'),
            ('idempotent value = value', 'apply law idempotent value'),
            ('law inside (limit', 'law idempotent (limit'),
            ('expect size < 9', 'expect size < 8')]:
        assert old in source
        path.write_text(source.replace(old, new, 1))
        log = call('test', path, '--engine', 'standalone', bad=True)
        if old.startswith('expect'):
            assert 'failed law small / edge' in log, log
    print('Rejected wrong template types, arity, recursion and false example')


def metadata():
    source = (gold / 'canonical/review.lawspec').read_text()
    path = tmp / 'bad-review.lawspec'
    for old, new in [
            ('id: "ORDER-004"', 'id: one id: two'),
            ('owner: Sales.Inventory', 'owner: first owner: second'),
            ('id: "ORDER-004"', 'id: "one" end id'),
            ('id: "ORDER-004"', 'id:: "one"'),
            ('id: "ORDER-004"', 'id:'),
            ('owner: Sales.Inventory', 'owner: first second'),
            ('rationale:', 'rationale: "x" end rationale rationale:'),
            ('references:', 'references: "x" end references references:'),
            ('"Availability"', 'ref function eligible description'),
            ('end definition', 'end definition id: tooLate')]:
        assert old in source
        path.write_text(source.replace(old, new, 1))
        out = tmp / 'bad-conversion'
        call('convert', path, '--to', 'py', '-o', out, bad=True)
        assert not out.exists()
        call('check', path, bad=True)
    print('Rejected malformed, duplicate, misplaced and unsupported metadata')


def witnesses():
    source = (gold / 'canonical/choice.lawspec').read_text()
    path = tmp / 'mutation.lawspec'
    for old, new, error in [
            ('choice = selected', 'choice != selected', 'failed law An excluded'),
            ('where false', 'where true', 'failed law An empty'),
            ('a and not b', 'a and b', 'failed law Both'),
            ('a of type Bool', 'a of type Integer', 'witness needs'),
            ('| Zinc', '| Zinc of type Bool', 'witness needs'),
            ('b of type Bool', 'a of type Bool', 'unsupported expression b'),
            ('where false', 'where 0', 'expected Bool'),
            ('such that', 'such', 'unmatched'),
            ('| Zinc', '| | Zinc', 'expected an identifier'),
            ('| Brass', '| Brass |', 'expected an identifier')]:
        assert old in source
        path.write_text(source.replace(old, new, 1))
        diagnostic = call('test', path, '--engine', 'standalone', bad=True)
        assert error in diagnostic, (old, new, diagnostic)
    print('Finite witnesses, absence, nested binders and rejection controls passed')


def abilities():
    source = (gold / 'canonical/indicator.lawspec').read_text()
    path = tmp / 'ability.lawspec'
    path.write_text(source)
    generated = tmp / 'indicator.rs.wvl'
    call('generate', path, '--target', 'wavelet', '-o', generated)
    output = generated.read_text()
    assert 'fn lawCase3(' in output
    assert 'spec_lit' not in output and 'spec_lamp' not in output
    for old, new, message in [
            ('uses Indicator', 'uses Other', 'expected Indicator'),
            ('using direct', 'using missing', 'select a declared handler'),
            ('handler inverted', 'handler direct', 'distinct handlers'),
            ('operation lit x', 'operation code x', 'duplicate handler operation'),
            ('operation lit x', 'operation typo x', 'unknown or duplicate'),
            ('lit of type Bool -> Bool', 'lit of type Bool -> Int32',
             'expected Int32'),
            ('operation lit x is\n    x\n  end operation', '',
             'missing an operation')]:
        assert old in source
        path.write_text(source.replace(old, new, 1))
        assert message in call('check', path, bad=True)
        output = tmp / 'invalid-ability'
        call('convert', path, '--to', 'py', '-o', output, bad=True)
        assert not output.exists()
    print('Missing, duplicate, ill-typed and unbound handler operations rejected')


def java_methods():
    src = tmp / 'comparisons.java.lawspec'
    program = '''// Static method and a quoted // inside the law name.
class tests.predicates {
  static boolean above(final int left, int right) {
    return left > right && !(left == right);
  }

  law "Unequal // ordered numbers" {
    check {
      forall (x :: Int32, y :: Int32) {
        above x y == (x > y)
      }
    }
  }
}
'''
    src.write_text(program)
    restored = tmp / 'methods'
    call('convert', src, '--from', 'java', '--to', 'canonical', '-o', restored)
    plain = restored / 'comparisons.lawspec'
    assert 'function above (left :: Int32) (right of type Int32) -> Bool is' in plain.read_text()
    assert '"|Unequal // ordered numbers|' in plain.read_text()
    call('test', src, '--engine', 'standalone', '--count', '64')
    false = tmp / 'wrong.java.lawspec'
    false.write_text(program.replace('left > right', 'left < right'))
    assert 'failed law Unequal // ordered numbers' in call(
        'test', false, '--engine', 'standalone', '--count', '64', bad=True)
    before = snapshot(restored)
    out = tmp / 'bad-java'
    for old, new in [
            ('static boolean above', 'static above'),
            ('int left, int right', 'int left int right'),
            ('int right)', 'int right,)'),
            ('int left, int right', 'int left, int'),
            ('int left, int right', 'int left, ,int right'),
            ('!(left == right);', '!(left == right)'),
            ('return left > right && !(left == right);', 'return ;'),
            ('!(left == right);', '!(left == right);\n    return false;'),
            ('class tests.predicates {', 'class tests.predicates'),
            ('class tests.predicates {', 'mod tests.predicates {')]:
        assert old in program
        bad = tmp / 'broken.java.lawspec'
        bad.write_text(program.replace(old, new))
        call('convert', bad, '--to', 'canonical', '-o', out, bad=True)
        assert not out.exists()
    assert before == snapshot(restored)
    print('Java methods, executable counterexample and malformed signatures passed')


def tree():
    folder = tmp / 'mixed'
    folder.mkdir()
    for d in views:
        part = folder / d / 'nested'
        part.mkdir(parents=True)
        src = gold / d / ('commented' + suffix(d))
        shutil.copyfile(src, part / src.name)
    (folder / 'skip.py.wvl').write_text('invalid Wavelet')
    original = snapshot(folder)
    args = ['convert', '--to', 'py', '--check']
    plan = call(*args, cwd=folder)
    assert plan.count(' -> ') == len(views)
    assert plan == call(*args, cwd=folder, cli=alias)
    assert snapshot(folder) == original
    call('convert', '--to', 'py', cwd=folder, cli=alias)
    assert len(snapshot(folder/'lawspec-py')) == len(views)
    call('convert', '--from', 'py', '--to', 'ml', cwd=folder)
    assert len(snapshot(folder/'lawspec-ml')) == 1
    call('convert', '--to', 'py', cwd=folder, bad=True)
    shutil.copyfile(gold/'rs/commented.rs.lawspec',
                    folder/'py/nested/commented.rs.lawspec')
    for flags in (['--check'], []):
        assert 'collision' in call('convert','--to','rs',*flags,cwd=folder,bad=True)
        assert not (folder/'lawspec-rs').exists()
    (folder/'py/nested/commented.rs.lawspec').unlink()
    for content in [b'unit broken\nlaw "|Oops| is\n', b'\xff\xfe']:
        (folder/'zzz.lawspec').write_bytes(content)
        before = snapshot(folder)
        call('convert', '--to', 'rs', cwd=folder, bad=True)
        assert before == snapshot(folder)
    (folder/'zzz.lawspec').write_text('//@ generate-source\n')
    before = snapshot(folder)
    for flags in (['--check'], []):
        msg = call('convert', '--to', 'rs', *flags, cwd=folder, bad=True)
        assert 'zzz.lawspec' in msg and '1:1: expected a named unit' in msg, msg
        assert before == snapshot(folder)
    call('convert','skip.py.wvl','--to','rs',cwd=folder,bad=True)
    print('Mixed tree, no writes during checks, collision and invalid input passed')


with tempfile.TemporaryDirectory() as work:
    tmp = Path(work)
    shutil.copyfile(root/'tests/lawspec/units/counter.rs.wvl', tmp/'counter.rs.wvl')
    if alias is None:
        (tmp/'lawspec').symlink_to(wvl)
        alias = [tmp/'lawspec']
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as jobs:
        list(jobs.map(matrix, views))
    java_methods()
    tree()
    legacy_members()
    model_views()
    from legacy import check as legacy_check
    legacy_check(call, snapshot, tmp, views, suffix)
    documentation()
    templates()
    metadata()
    witnesses()
    abilities()
    print(f'{len(views)**2} LawSpec pairs passed')
