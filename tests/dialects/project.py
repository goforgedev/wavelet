"""Run each example with its matching real binding, then a faulty binding."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

root=Path(__file__).resolve().parents[2]
cli=Path(shutil.which(sys.argv[1])).absolute()
views='canonical java law rs py ml ex lisp logo'.split()


def call(*args,fail=False):
    p=subprocess.run([cli,*args],cwd=tmp,text=True,capture_output=True,timeout=120)
    if (p.returncode!=0)!=fail:
        raise AssertionError((args,p.returncode,p.stdout,p.stderr))
    return p.stdout+p.stderr


with tempfile.TemporaryDirectory() as scratch:
    tmp=Path(scratch)
    shutil.copytree(root/'examples/paired',tmp/'examples')
    rs=tmp/'examples/rs/calendar.rs.wvl'
    original=rs.read_text()
    assert '(-1)' in original
    (tmp/'wrong.rs.wvl').write_text(original.replace('(-1)','(-2)'))
    for form in views:
        suffix='' if form=='canonical' else '.'+form
        base=tmp/'examples'/form/('calendar'+suffix)
        program=Path(str(base)+'.wvl')
        spec=Path(str(base)+'.lawspec')
        assert call('run','--entry','Bindings.main',program).strip()=='42'
        call('spec','check',spec)
        test=['spec','test',spec,'--engine','standalone','--seed','42',
              '--count','128','--bindings']
        assert 'count=128 passed' in call(*test,program)
        call('convert','wrong.rs.wvl','--to',form,'-o',form)
        bad=tmp/form/('wrong'+suffix+'.wvl')
        assert 'failed law There is no year zero' in call(*test,bad,fail=True)
        print(form,'program, binding, quantified law and broken calendar passed',
              flush=True)
    # Exercise recursion from the working directory without a path.
    (tmp/'wrong.rs.wvl').unlink()
    for form in views:
        shutil.rmtree(tmp/form)
    before={p:p.read_bytes() for p in tmp.rglob('*') if p.is_file()}
    for cmd in [['convert'],['spec','convert']]:
        call(*cmd,'--to','java','--check')
        assert before=={p:p.read_bytes() for p in tmp.rglob('*') if p.is_file()}
    call('convert','--to','canonical')
    call('spec','convert','--to','canonical')
    for prefix,ext in [('wavelet','wvl'),('lawspec','lawspec')]:
        got=list((tmp/(prefix+'-canonical')).rglob('*.'+ext))
        assert len(got)==len(views)
        assert {p.name for p in got}=={'calendar.'+ext}
