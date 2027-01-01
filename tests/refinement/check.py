"""Compare a kernel-replayed source refinement with each executing backend."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

here = Path(__file__).resolve().parent
wvl = Path(shutil.which(sys.argv[1])).resolve()
targets = 'js ts go beam jvm clr wasm arm64-macos x86_64-linux'.split()


def run(*args, reject=None):
    p = subprocess.run([wvl,*args],cwd=work,text=True,capture_output=True,
                       timeout=100)
    log = p.stdout+p.stderr
    if reject:
        assert p.returncode and any(s in log for s in reject), (args,log[-500:])
        assert not (work/'refused').exists()
    else:
        assert not p.returncode, (args,log[-500:])
    return p.stdout


def expected(f):
    return ''.join(f'{3*f(i)+1}\n' for i in range(256))+'256\n'


with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    src = shutil.copy(here/'scale.rs.wvl', work)
    foreign = shutil.copy(here/'foreign.rs.wvl', work)
    src = Path(src)
    verify = ('verify','--entry','Bounded.scale',src)
    assert 'kernel-checked' in run(*verify)
    raw = src.read_text()
    invalid = [('x * 3 + 1', 'x * 3 + 2', 'proof failed'),
               ('x * 3 + 1', 'scale(x)', 'unsupported proof fragment'),
               ('x <= 255', 'x < 0', 'nonempty domain')]
    files = []
    for i, (a,b,reason) in enumerate(invalid):
        p = work/f'bad{i}.rs.wvl'
        assert raw.count(a)==1
        p.write_text(raw.replace(a,b))
        run('check',p,reject=[reason])
        files.append((p,reason))
    changed = work/'changed.rs.wvl'
    changed.write_text(raw.replace('x <= 255','x <= 254'))
    run(*verify,'--against',changed,reject=['replay rejected'])
    for target in targets:
        actual = run('run','--target',target,src)
        assert actual==expected(int), (target,actual[-100:])
        for path,reason in files:
            run('build','--target',target,path,'-o','refused',reject=[reason])
        trap = {'beam':'wavelet_trap','wasm':'unreachable'}.get(target,'Wavelet trap')
        for entry in ['above','below','overflow']:
            why = 'integer overflow' if entry=='overflow' else 'requires failed'
            expected_errors = [why if target == 'js' else trap]
            if entry == 'overflow' and target == 'jvm':
                expected_errors.append('long overflow')
            if entry == 'overflow' and target == 'clr':
                expected_errors.append('resulted in an overflow')
            run('run','--target',target,'--entry','Bounded.'+entry,src,
                reject=expected_errors)
        flags = ['--target',target,'--entry','ForeignInput.main']
        if target == 'go':
            reverse = lambda n:int(f'{n:08b}'[::-1],2)
            assert run('run',*flags,foreign,src)==expected(reverse)
            wrong = work/'wrong.rs.wvl'
            # 255 still satisfies scale's input guard. Only the foreign
            # wrapper can reject it when its promised range is narrowed.
            wrong.write_text(Path(foreign).read_text().replace(
                'result <= 255', 'result < 255'))
            run('run',*flags,wrong,src,reject=[trap])
        else:
            run('build',*flags,foreign,src,'-o','refused',
                reject=['go/bits.rs.wvl:1:1: expected fn, found foreign'])
        print(target,'256 results, source refusals, guards, overflow and foreign boundary passed')
