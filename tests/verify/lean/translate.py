"""A closed fragment of wavelet.kernel.1 to Lean. No user-supplied Lean text."""
from hashlib import sha256
import json
from pathlib import Path

SOURCES = {
    'examples/kernel/append.json': 'wAppend',
    'examples/kernel/involution.json': 'wInvolution',
    'tests/verify/lean/transport.json': 'wTransport',
    'tests/verify/lean/universe.json': 'wUniverse',
}

ATOMS = {'Nat': 'Nat', 'Bool': 'Bool', 'zero': 'Nat.zero',
         'true': 'true', 'false': 'false'}
OPS = {'succ': (1, 'Nat.succ'), 'Vec': (2, 'WVec'), 'nil': (1, '@WVec.nil'),
       'cons': (4, '@WVec.cons'), 'Eq': (3, '@Eq'), 'refl': (2, '@Eq.refl'),
       'natElim': (4, '@Nat.rec'), 'boolElim': (4, '@Bool.rec'),
       'vecElim': (6, '@WVec.rec')}


def lower(term, depth=0):
    if not isinstance(term, list) or not term:
        raise ValueError('invalid term')
    tag, *args = term
    if tag in ATOMS and not args:
        return ATOMS[tag]
    if tag in ('var', 'U') and len(args) == 1:
        index, = args
        if type(index) is not int or index < 0:
            raise ValueError('invalid index')
        if tag == 'U':
            return f'(Type {index})'
        if index >= depth:
            raise ValueError('free variable')
        return f'v{depth - index - 1}'
    if tag in ('lam', 'pi') and len(args) == 2:
        domain = lower(args[0], depth)
        body = lower(args[1], depth + 1)
        left, arrow = ('fun', '=>') if tag == 'lam' else ('∀', ',')
        return f'({left} (v{depth} : {domain}) {arrow} {body})'
    values = [lower(arg, depth) for arg in args]
    if tag == 'app' and len(values) == 2:
        return f'({values[0]} {values[1]})'
    if tag == 'transport' and len(values) == 3:
        motive, proof, value = values
        return f'(Eq.ndrec (motive := {motive}) {value} {proof})'
    if tag not in OPS or len(args) != OPS[tag][0]:
        raise ValueError(f'unsupported term {tag}')
    return '(' + ' '.join([OPS[tag][1], *values]) + ')'


def digest(value):
    return sha256(json.dumps(value, separators=(',', ':')).encode()).hexdigest()


def translate(receipt):
    if (receipt.get('trust') != 'kernel-checked'
            or receipt.get('schema') != 'wavelet.kernel.1'
            or [r['source'] for r in receipt['declarations']] != list(SOURCES)):
        raise ValueError('unexpected input receipt')
    lines = ['import Indexed', 'set_option autoImplicit false',
             'set_option linter.unusedVariables false', 'noncomputable section']
    for record in receipt['declarations']:
        path = record['source']
        name = SOURCES[path]
        raw = json.loads(Path(path).read_text())
        if set(raw) != {'type', 'term'} or any(
                digest(raw[k]) != record[k] for k in raw):
            raise ValueError('receipt mismatch')
        ty, value = lower(raw['type']), lower(raw['term'])
        kind = 'theorem' if name == 'wInvolution' else 'def'
        lines += [f'-- {path} {record["term"]} {record["type"]}',
                  f'{kind} {name} : {ty} := {value}', f'#print axioms {name}']
        if name == 'wInvolution':
            lines += [f'theorem byCases : {ty} := by intro b; cases b <;> rfl',
                      '#print axioms byCases']
    return '\n'.join(lines) + '\n'
