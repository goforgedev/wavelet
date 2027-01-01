"""Check every ordered source/destination pair for both language families."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

root=Path(__file__).resolve().parents[2]
wvl=Path(shutil.which(sys.argv[1])).absolute()
views='canonical rs py ml ex lisp logo law java'.split()


def suffix(v,kind):
    return ('' if v=='canonical' else '.'+v)+'.'+kind


def call(*args, bad=False):
    p=subprocess.run([wvl,*args],cwd=work,capture_output=True,text=True,timeout=120)
    if (p.returncode!=0)!=bad:
        raise AssertionError((args,p.returncode,p.stdout,p.stderr))
    return p.stdout+p.stderr


def snapshot(path):
    return {str(f.relative_to(path)):f.read_bytes() for f in path.rglob('*')
            if f.is_file()}


def matrix(kind,seed,filename):
    cli=['spec'] if kind=='lawspec' else []
    fmt=['spec','fmt'] if cli else ['format']
    family=work/kind
    family.mkdir()
    # Independent source directories share a basename. A single recursive
    # destination pass must read each spelling and preserve the subfolders.
    for src in views:
        call(*cli,'convert',seed,'--to',src,'-o',family/src)
    original=snapshot(family)
    assert len(original)==len(views)
    for dst in views:
        name=filename+suffix(dst,kind)
        expected=original[dst+'/'+name]
        assert max(map(len,expected.decode().splitlines()))<=80
        assert b"crosses the implementation boundary" in expected
        out=work/(kind+'-'+dst)
        call(*cli,'convert',family,'--to',dst,'-o',out)
        assert snapshot(out)=={k+'/'+name:expected for k in views},(kind,dst)
        call(*fmt,'--check',out)
        call(*fmt,out)
        assert snapshot(out)=={k+'/'+name:expected for k in views},(kind,dst)
        restored=work/(kind+'-rs-'+dst)
        call(*cli,'convert',out,'--to','rs','-o',restored)
        key=filename+suffix('rs',kind)
        assert snapshot(restored)=={k+'/'+key:original['rs/'+key] for k in views}
    assert snapshot(family)==original
    collision=work/(kind+'-collision')
    collision.mkdir()
    for v in ['canonical','java']:
        shutil.copy(family/v/(filename+suffix(v,kind)),collision)
    untouched=snapshot(collision)
    for option in [[],['--check']]:
        output=work/'invalid'
        message=call(*cli,'convert',collision,'--to','py','-o',output,*option,bad=True)
        assert 'collision' in message.lower(),message
        assert not output.exists() and snapshot(collision)==untouched
    print(kind,len(views)**2,'pairs, format stability, round trips and collisions passed',flush=True)


with tempfile.TemporaryDirectory() as d:
    work=Path(d)
    program=work/'counter.rs.wvl'
    program.write_text('// A counter crosses the implementation boundary.\n'+
        (root/'tests/lawspec/units/counter.rs.wvl').read_text())
    spec=work/'counter.lawspec'
    spec.write_text('-- A counter crosses the implementation boundary.\n'+
        (root/'examples/lawspec/views/canonical/counter.lawspec').read_text())
    matrix('wvl',program,'counter')
    matrix('lawspec',spec,'counter')
