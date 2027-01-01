#!/usr/bin/env python3
"""Acceptance for lambdaCore. Run with python3 -B and a rebuilt compiler."""
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import terms

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
TARGETS = 'js ts go beam jvm clr wasm arm64-macos x86_64-linux'.split()


def run(*args, reject=None):
    p = subprocess.run(args, cwd=ROOT, text=True, capture_output=True, timeout=90)
    if reject is None:
        ok = p.returncode == 0
    else:
        ok = p.returncode > 0 and reject in p.stderr
    if not ok:
        raise RuntimeError(f'{args!r} exited {p.returncode}\n{p.stdout}\n{p.stderr}')
    return p.stdout.strip()


def change(text, before, after):
    assert text.count(before) == 1, before
    return text.replace(before, after)


def reference(changed):
    """Python lexical closures, strict argument order and an iterative fuel model."""
    log = []

    def mark(x):
        log.append(x)
        return x

    def keep(frame):
        return lambda: 100 * frame[0] + frame[1]

    def call(get, x):
        mark(40)
        return mark(get() + x)

    first = keep((mark(3), mark(2)) if changed else (mark(2), mark(3)))
    other = (mark(4), mark(5))
    second = keep(other)
    token = iter([other])
    alias = second if changed else first
    a = call(alias, mark(6))
    captured = next(token)
    shared = mark(first() + alias())
    saved = mark(second())
    order = mark(100 * captured[0] + captured[1])
    budget = 5 if changed else 4
    for step in range(budget + 1):
        mark(1 + step % 2)
    spent = -1
    mark(0)
    stopped = mark(88)
    return log + [a + shared + saved + order + spent + stopped]


def kernel(wvl, work):
    worker = work/'worker.cjs'
    run(wvl, 'kernelcheck', '--emit-js', worker)
    terms.check(worker)
    lib = ROOT/'compiler/kernel'
    reduce = lib/'reduce.rs.wvl'
    # Inject a real substitution fault. Dropping weakening captures the
    # supplied variable under the lambda and must change this test's result.
    broken = work/'broken.rs.wvl'
    broken.write_text(change(reduce.read_text(), 'lift(value, depth, meter)', 'value'))
    for src, answer in [(reduce, '42'), (broken, '0')]:
        got = run(wvl, 'exec', 'Capture.main', lib/'term.rs.wvl', src, HERE/'lift.rs.wvl')
        assert got == answer, (got, answer)
    print('Capture mutation detected. Untyped omega exhausted 32 and 512 ticks.')


def fixtures(work, source):
    cases = []

    def add(name, text, diagnostic):
        path = work/(name+'.rs.wvl')
        path.write_text(text)
        cases.append((path, diagnostic))

    move = 'let only = bind(unlock, linear(other));'
    use = 'let b = invoke(only, Resume());'
    repeated = use + '\n    let again = invoke(only, Resume());'
    add('twice', change(source, use, repeated), 'duplicate linear use')
    add('lost', change(source, use, 'let b = other;'), 'unconsumed linear values')
    moved = '''let handle = linear(other);
    let only = bind(unlock, handle);
    let copy = consume(handle);'''
    add('reuse', change(source, move, moved), 'duplicate linear use')
    add('widen', source+'\nfn leak(frame:Frame)->View {bind(unlock,linear(frame))}\n',
        ': expected')
    add('escape', '''module Captures
export main
type Ref=borrow Int
type Unary=fn(Int)->Int
fn plus(n:Ref,x:Int)->Int {read(n)+x}
fn escape(n:Ref)->Unary {bind(plus,n)}
fn main()->Int {42}
''', 'escaping borrow or mutable capture')
    return cases


def rejected(wvl, target, path, error, output):
    run(wvl, 'build', '--target', target, path, '-o', output, reject=error)
    assert not output.exists(), (target, path)


def web(wvl, source, dest, answer):
    run(wvl, 'web', 'Higher', source, '-o', dest)
    program = 'const m=await import(process.argv[1]); console.log(String(m.main()))'
    assert run('node', '--input-type=module', '-e', program, dest) == answer


def compiled(wvl, work):
    source = (HERE/'portable.rs.wvl').read_text()
    # Disturb order, selection and fuel together. The mutated trace is also
    # checked exactly so an unrelated crash is never evidence of detection.
    mutant = change(source, 'mark(2), mark(3)', 'mark(3), mark(2)')
    mutant = change(mutant, 'let alias = first;', 'let alias = second;')
    mutant = change(mutant, 'loop(4, 1)', 'loop(5, 1)')
    portable = work/'portable.rs.wvl'
    # Rename the local captures without changing identifiers in other
    # functions (trace has its own local named first).
    original, body = source.split('fn main()')
    aliases = {'first': 'sourceView', 'alias': 'borrowedName', 'only': 'oneShot'}
    renamed = re.sub(r'\b(first|alias|only)\b', lambda m: aliases[m[0]], body)
    assert renamed != body
    alpha = work/'alpha.rs.wvl'
    alpha.write_text(original + 'fn main()' + renamed)
    altered = work/'altered.rs.wvl'
    portable.write_text(source)
    altered.write_text(mutant)
    bad = fixtures(work, source)
    higher = HERE/'higher.rs.wvl'
    wrong = work/'wrong.rs.wvl'
    wrong.write_text(change(higher.read_text(), 'f(g(x))', 'g(f(x))'))
    web(wvl, higher, work/'higher.mjs', '42')
    web(wvl, wrong, work/'wrong.mjs', '0')
    assert run(wvl, 'run', '--target', 'js', higher) == '42'
    assert run(wvl, 'run', '--target', 'js', wrong) == '0'
    assert reference(True) != reference(False)
    for target in TARGETS:
        for path, changed in [(portable, False), (alpha, False), (altered, True)]:
            actual = run(wvl, 'run', '--target', target, path)
            rows = [int(x) for x in actual.splitlines()]
            assert rows == reference(changed), (target, path, rows, reference(changed))
        for path, diagnostic in bad:
            rejected(wvl, target, path, diagnostic, work/'invalid')
        if target != 'js':
            rejected(wvl, target, higher, 'Higher.make: unsupported signature', work/'invalid')
        print(target, 'exact original, alpha and mutated traces, five ownership refusals', flush=True)


def main():
    if not __debug__:
        raise RuntimeError('Run without -O so assertions are enabled')
    wvl = Path(shutil.which(sys.argv[1] if len(sys.argv) > 1 else 'wvl')).absolute()
    with tempfile.TemporaryDirectory() as temp:
        work = Path(temp)
        os.environ.update(WVL_STDLIB=str(ROOT/'stdlib'), WVL_REFERENCE=str(work/'absent'))
        run(wvl, 'format', '--check', HERE)
        kernel(wvl, work)
        compiled(wvl, work)
    print('Nine compiled targets, JS and web higher-order tests and kernel reference passed.')


if __name__ == '__main__':
    main()
