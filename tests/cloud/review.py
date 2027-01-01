"""Apply a reviewed expansion to an existing queue without losing messages."""
from contextlib import contextmanager
import http.client
import json
from pathlib import Path
import select
import shutil
import socket
import sqlite3
import subprocess
import sys
import tempfile
from urllib.parse import urlsplit

repo = Path(__file__).resolve().parents[2]
wvl = Path(shutil.which(sys.argv[1])).resolve()
stack = (repo/'examples/cloud/infra.rs.wvl').read_text()
addition = stack.replace('    subscribe(stock, refunds, "returns")',
    '    let live = subscribe(stock, refunds, "returns");\n'
    '    subscribe(live, orders, "audit")')
assert addition != stack
base = [wvl,'up','--local','--state','staging']


def command(*args,fail=False,cli=base):
    r = subprocess.run([*cli,*args],cwd=root,text=True,capture_output=True,
                       timeout=20)
    assert (r.returncode != 0)==fail, (r.returncode,r.stdout,r.stderr)
    if fail:
        assert not r.stdout,r.stdout
    return r.stderr


def deny(*args,cli=base):
    return command(*args,fail=True,cli=cli)


@contextmanager
def run(plan,*options):
    p = subprocess.Popen([*base,'--apply',plan,*options],cwd=root,
                         stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    try:
        assert select.select([p.stdout],[],[],30)[0]
        line=p.stdout.readline()
        assert line,p.stderr.read()
        info=json.loads(line)
        addr=urlsplit(info['url'])
        def post(name,body=b'',key=None,code=200):
            c=http.client.HTTPConnection(addr.hostname,addr.port,timeout=10)
            headers={'Content-Type':'application/octet-stream'}
            if key:
                headers['Idempotency-Key']=key
            try:
                c.request('POST','/'+name,body,headers)
                r=c.getresponse()
                assert r.status==code,(r.status,code)
                return r.read()
            finally:
                c.close()
        yield post
    finally:
        if p.poll() is None:
            p.terminate()
        if p.wait(timeout=10):
            raise AssertionError('broker failed')


with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    source=root/'infra.rs.wvl'
    db=root/'staging/queues.sqlite'
    raw=stack.replace('fn stack()', 'fn    stack()')
    source.write_text(raw)
    command('--plan','init')
    assert source.read_text()==raw and not db.parent.exists()
    assert (root/'init').stat().st_mode & 0o077 == 0
    assert json.loads((root/'init').read_bytes())['before'] is None
    deny('--plan','init')
    deny('--plan','x','--apply','init')
    deny('--plan','staging')
    deny('--plan','x',cli=[wvl,'up','--local'])
    deny('--apply','init',cli=[wvl,'up','--env','aws','--state','staging'])
    deny('--apply','init',cli=[wvl,'up','--local','--state','production'])
    deny('--apply','init','--grants','access')
    assert not db.parent.exists() and not (root/'production').exists()
    source.write_text(addition)
    assert 'drift' in deny('--apply','init')
    assert not db.parent.exists()
    source.write_text(stack)
    with socket.socket() as s:
        s.bind(('127.0.0.1',0))
        s.listen(1)
        port=str(s.getsockname()[1])
        command('--port',port,'--plan','busy-init')
        assert 'EADDRINUSE' in deny('--port',port,'--apply','busy-init')
        assert not db.parent.exists()
    with run('init') as post:
        post('topics/orders',b'old','k1',202)
        assert 'locked' in deny('--plan','while-live')
        assert not (root/'while-live').exists()
    with run('init') as post:
        assert post('subscriptions/billing')==b'old'
    source.write_text(addition)
    original=db.read_bytes()
    command('--plan','grow')
    assert original==db.read_bytes()
    grow=json.loads((root/'grow').read_text())
    assert 'audit' not in grow['before']['subscriptions']
    assert grow['after']['subscriptions']['audit']=='orders'
    source.write_text(addition.replace('"audit"','"alternate"'))
    command('--plan','other')
    source.write_text(addition)
    with socket.socket() as s:
        s.bind(('127.0.0.1',0))
        s.listen(1)
        port=str(s.getsockname()[1])
        command('--port',port,'--plan','busy')
        assert 'EADDRINUSE' in deny('--port',port,'--apply','busy')
    assert original==db.read_bytes()
    # Force an exception after UPDATE stack but before recording acceptance.
    with sqlite3.connect(db) as c:
        c.execute("""CREATE TRIGGER inject BEFORE INSERT ON reviewed_plan
                     BEGIN SELECT RAISE(ABORT,'fault'); END""")
    assert 'fault' in deny('--apply','grow')
    with sqlite3.connect(db) as c:
        assert 'audit' not in c.execute('SELECT topology FROM stack').fetchone()[0]
        c.execute('DROP TRIGGER inject')
    c.close()
    with run('grow') as post:
        assert post('subscriptions/stock')==b'old'
        post('topics/orders',b'old','k1',202)
        post('subscriptions/audit',code=204)
        post('topics/orders',b'new','k2',202)
    with run('grow') as post:
        for name in ['billing','stock','audit']:
            assert post('subscriptions/'+name)==b'new'
    grow['before']=None
    (root/'altered').write_text(json.dumps(grow,indent=2)+'\n')
    assert 'drift' in deny('--apply','altered')
    source.write_text(addition.replace('"audit"','"alternate"'))
    deny('--apply','other')
    source.write_text(stack)
    deny('--plan','shrink')
    source.write_text(addition.replace('live, orders','live, refunds'))
    deny('--plan','redirect')
    assert not any((root/p).exists() for p in ['shrink','redirect'])
    source.write_text(addition)
    settings=['--grants','rights','--grant-ttl','300']
    command('--plan','private',*settings)
    assert not (root/'rights').exists()
    deny('--apply','private')
    deny('--apply','private',*settings[:-1],'600')
    with run('private',*settings) as post:
        token=(root/'rights/topics-orders').read_text()
        assert token and token not in (root/'private').read_text()
        post('topics/orders',b'forbidden',code=403)
    assert not (root/'rights').exists()
    # Applying a later plan retired the earlier receipt even though the
    # underlying set of topics and subscriptions remained unchanged.
    assert 'drift' in deny('--apply','grow')
    with run('private',*settings):
        assert token!=(root/'rights/topics-orders').read_text()
    print('Reviewed local creation, repeat, additive change, refusal, rollback and queue preservation passed')
