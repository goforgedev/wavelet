"""Named, simply typed lambda calculus reference. No Wavelet libraries."""
from functools import lru_cache
import json
import subprocess

B = ('Bool',)
END = ('pi', B, B)
YES, NO = ('true',), ('false',)


def var(name):
    return ('var', name)


def lam(name, body, domain=B):
    return ('lam', name, domain, body)


def app(fn, arg):
    return ('app', fn, arg)


def names(t, free=True):
    if t[0] == 'var':
        return {t[1]}
    if t[0] == 'lam':
        inside = names(t[3], free)
        return inside - {t[1]} if free else inside | {t[1]}
    if t[0] == 'app':
        return names(t[1], free) | names(t[2], free)
    return set()


def replace(t, key, arg):
    """Substitute by textual name, renaming a conflicting binder first."""
    if key not in names(t):
        return t
    if t[0] == 'var':
        return arg
    if t[0] == 'app':
        return app(replace(t[1], key, arg), replace(t[2], key, arg))
    _, x, domain, body = t
    if x in names(arg):
        fresh = 'v'
        while fresh in names(t, False) | names(arg, False) | {key}:
            fresh += '_'
        body = replace(body, x, var(fresh))
        x = fresh
    return lam(x, replace(body, key, arg), domain)


def normal(t):
    if t[0] == 'lam':
        return lam(t[1], normal(t[3]), t[2])
    if t[0] != 'app':
        return t
    f = normal(t[1])
    if f[0] == 'lam':
        return normal(replace(f[3], f[1], t[2]))
    return app(f, normal(t[2]))


def encode(t, env=()):
    # Only the wire format uses indices. The reference reduction uses names.
    if t[0] == 'var':
        return ('var', env.index(t[1]))
    if t[0] == 'lam':
        return ('lam', t[2], encode(t[3], (t[1],) + env))
    if t[0] == 'app':
        return ('app', encode(t[1], env), encode(t[2], env))
    return t


@lru_cache(None)
def typed(size, scope):
    # Enumerate exactly size syntax nodes (type annotations cost zero).
    if size == 1:
        return [(YES, B), (NO, B)] + [(var(k), v) for k, v in scope]
    out = []
    for key in ('x', 'y'):
        for domain in (B, END):
            inner = dict(scope)
            inner[key] = domain
            for t, result in typed(size - 1, tuple(inner.items())):
                out.append((lam(key, t, domain), ('pi', domain, result)))
    for left in range(1, size - 1):
        for f, sig in typed(left, scope):
            if sig[0] == 'pi':
                for arg, ty in typed(size - 1 - left, scope):
                    if sig[1] == ty:
                        out.append((app(f, arg), sig[2]))
    return out


def check(worker):
    jobs, expected = [], []

    def expect(mode, term, want, **options):
        jobs.append(dict(mode=mode, term=term, **options))
        expected.append(want)

    cases = {}
    for size in range(1, 7):
        for term, ty in typed(size, ()):
            raw = encode(term)
            entry = (ty, encode(normal(term)))
            if raw in cases and cases[raw] != entry:
                raise ValueError('alpha renaming changed the reference answer')
            cases[raw] = entry
    # The y supplied to x must remain bound to the *outer* lambda.
    capture = lam('y', app(lam('x', lam('y', var('x'))), var('y')))
    alpha = lam('a', app(lam('b', lam('c', var('b'))), var('a')))
    assert encode(capture) == encode(alpha)
    assert encode(normal(capture)) == ('lam', B, ('lam', B, ('var', 1)))
    for raw, (ty, result) in cases.items():
        expect('infer', raw, ty)
        expect('normalize', raw, result)
        expect('infer', result, ty)

    # Pure eta is observational. Do not assert kernel eta conversion.
    ident = ('lam', B, ('var', 0))
    neg = ('lam', B, ('boolElim', ('lam', B, B), YES, NO, ('var', 0)))
    maps = [(ident, (NO, YES)), (neg, (YES, NO)),
            (('lam', B, YES), (YES, YES)), (('lam', B, NO), (NO, NO))]
    wrap = ('lam', END, ('lam', B, app(('var', 1), ('var', 0))))
    for f, table in maps:
        for arg, value in zip((NO, YES), table):
            expect('normalize', app(f, arg), value)
            expect('normalize', app(app(wrap, f), arg), value)
    # Dropping a binder when it occurs free in f would turn this identity
    # into an open term. This is not a valid eta contraction.
    inner = ('lam', B, ('var', 1))
    expect('normalize', ('lam', B, app(inner, ('var', 0))), ident)
    expect('infer', inner, None)
    expect('infer', app(ident, ident), None)
    omega = ('lam', B, app(('var', 0), ('var', 0)))
    expect('normalize', app(omega, omega), None)
    term = YES
    for _ in range(32):
        term = app(ident, term)
    expect('normalize', term, 'checking budget exhausted', fuel=20)
    expect('normalize', term, YES, fuel=50000)

    output = subprocess.run(['node', worker], input=json.dumps(jobs), text=True,
                            stdout=subprocess.PIPE, timeout=60, check=True)
    results = json.loads(output.stdout)
    assert len(results) == len(jobs)
    for job, want, got in zip(jobs, expected, results):
        if want is None:
            assert not got['ok'] and 'ill-typed' in got['error'], (job, got)
        elif isinstance(want, str):
            assert not got['ok'] and got['error'] == want, (job, got)
        else:
            assert got['ok'] and got['value'] == json.loads(json.dumps(want)), (job, want, got)
    count = sum(len(typed(size, ())) for size in range(1, 7))
    print(f'{count} named terms, {len(cases)} alpha classes, {len(jobs)} kernel jobs')
