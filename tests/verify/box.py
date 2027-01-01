"""Exercise the two-coordinate affine rule independently of ordinary checking."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

here = Path(__file__).resolve().parent
repo = here.parents[1]
wvl = Path(shutil.which(sys.argv[1])).resolve()
source = here/'box.rs.wvl'


def run(*args, reject=None):
    p = subprocess.run([wvl, *args], cwd=repo, text=True,
                       capture_output=True, timeout=90)
    if reject:
        assert p.returncode and reject in p.stderr, p
    else:
        assert p.returncode == 0, p.stderr
    return p.stdout.strip()


def replay(raw, value):
    # Call the independent issuer even for inputs the frontend refuses.
    renamed = raw.replace('Limits','Line').replace('combine','apply')
    r = subprocess.run(['node','--stack-size=4000',driver],input='X'+renamed,
                       text=True,capture_output=True,timeout=25)
    assert r.returncode == 0 and r.stdout.strip() == str(value), (raw,r)


with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    driver = work/'replay.cjs'
    kernel = ['term','reduce','infer','replay','affine','boolean']
    run('compile','AffineReceipt.main','stdlib/compiler/bytes.rs.wvl',
        'stdlib/compiler/tokens.rs.wvl',*sorted((repo/'compiler/parser').glob('*.rs.wvl')),
        *[f'compiler/kernel/{item}.rs.wvl' for item in kernel],
        here/'affine_receipt.rs.wvl','-o',driver)
    base = work/source.name
    shutil.copy(source,base)
    raw = base.read_text()
    verify = ['verify','--entry','Limits.combine']
    replay(raw,42)
    for view in 'rs py ex ml logo law lisp'.split():
        run('convert',base,'--to',view,'-o',work/view)
        file = work/view/f'box.{view}.wvl'
        assert 'kernel-checked' in run(*verify,file)
        assert run('run',file)=='42'
    change = work/'changed.rs.wvl'
    for start,end in [('a <= 10','a <= 9'),('b >= -2','b >= -1'),
                      ('result <= 55','result <= 56')]:
        text = raw.replace(start,end)
        change.write_text(text)
        replay(text,42)
        run(*verify,base,'--against',change,reject='replay rejected')
    for start,end in [('>= -9','>= -8'),('<= 55','<= 54'),('a >= -3','a >= 11'),
                      ('b >= -2','b >= 16'),('b >= -2','a >= -2'),
                      ('a <= 10','b <= 10'),('3 * b','a * b'),
                      ('3 * b','9223372036854775807 * b'),
                      ('3 * b','3 * b + 1'),('a + 3 * b','combine(a, b)'),
                      ('>= -9 && result <= 55','!= 0'),
                      ('>= -9 && result <= 55','< 0 || result > 0')]:
        assert raw.count(start)==1
        replay(raw.replace(start,end),1)
    run('web','Limits',base,'-o',work/'box.mjs')
    subprocess.run(['node','--input-type=module','-e',"""
        import {combine} from './box.mjs'
        import assert from 'node:assert/strict'
        for(let a=-4n;a<=11n;a++)for(let b=-3n;b<=16n;b++) {
          if(a>=-3n&&a<=10n&&b>=-2n&&b<=15n)
            assert.equal(combine(a,b),a+3n*b)
          else assert.throws(()=>combine(a,b),/requires failed/)
        }
    """],cwd=work,check=True)
    print('Seven views, 252 input pairs, 68 guard refusals, three stale claims and 12 independent negative checks passed')
