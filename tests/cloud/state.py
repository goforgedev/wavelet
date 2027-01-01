"""Exercise rolling broker loss, exclusive state and atomic queue fan-out."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
import http.client
import json
from pathlib import Path
import select
import shutil
import sqlite3
import subprocess
import sys
import tempfile
from urllib.parse import urlsplit

repo = Path(__file__).resolve().parents[2]
wvl = Path(shutil.which(sys.argv[1])).resolve()
stack = (repo/'examples/cloud/infra.rs.wvl').read_text()


def refuse(*args):
    p = subprocess.run([wvl,'up',*args],cwd=root,timeout=15,capture_output=True)
    assert p.returncode and not p.stdout, p
    return p.stderr


@contextmanager
def broker(crash=False):
    p = subprocess.Popen([wvl,'up','--local','--state','data'],cwd=root,
                         stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    try:
        assert select.select([p.stdout],[],[],35)[0]
        line=p.stdout.readline()
        assert line,p.stderr.read()
        addr=urlsplit(json.loads(line)['url'])

        def post(name,body=b'',key=None,code=200):
            c=http.client.HTTPConnection(addr.hostname,addr.port,timeout=10)
            headers={'Content-Type':'application/octet-stream'}
            if key is not None:
                headers['Idempotency-Key']=key
            try:
                c.request('POST','/'+name,body,headers)
                r=c.getresponse()
                assert r.status==code,(r.status,code,name)
                return r.read()
            finally:
                c.close()
        yield post
    finally:
        if p.poll() is None:
            p.kill() if crash else p.terminate()
        assert p.wait(timeout=10)==(-9 if crash else 0),p.stderr.read()


with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    source=root/'infra.rs.wvl'
    source.write_text(stack)
    orders='topics/orders'
    bill='subscriptions/billing'
    stock='subscriptions/stock'
    db=root/'data/queues.sqlite'
    refuse('--local','--check','--state','data')
    refuse('--env','gcp','--emit','dest','--state','data')
    assert not db.exists() and not (root/'dest').exists()
    with broker(crash=True) as call:
        assert b'locked' in refuse('--local','--state','data')
        call(orders,b'bad','not valid',400)
        call(bill,b'','invalid',400)
        with ThreadPoolExecutor(6) as pool:
            list(pool.map(lambda _:call(orders,b'one','first',202),range(20)))
        call(orders,b'conflict','first',409)
        call('topics/refunds',b'other','first',202)
        call(orders,b'\0\xff','second',202)
        assert call(bill)==b'one'
    source.write_text(stack.replace('"shop"','"elsewhere"'))
    assert b'topology mismatch' in refuse('--local','--state','data')
    source.write_text(stack)
    with broker() as call:
        call(orders,b'one','first',202)
        assert call(bill)==b'\0\xff'
        call(bill,code=204)
        assert call('subscriptions/returns')==b'other'
        for i in range(62):
            call(orders,bytes([i]),str(i),202)
            assert call(bill)==bytes([i])
        call(orders,b'one','first',202)
        call(orders,b'overflow','late',429)
        call(bill,code=204)
    with broker() as call:
        assert call(stock)==b'one'
        call(orders,b'overflow','late',202)
        assert call(stock)==b'\0\xff'
        for i in range(62):
            assert call(stock)==bytes([i])
        assert call(stock)==call(bill)==b'overflow'
        call(stock,code=204)
    # Fail the second subscriber's insert and verify the transaction
    # also rolled back the earlier insert and idempotency record.
    cn=sqlite3.connect(db)
    cn.execute("""CREATE TRIGGER refuse BEFORE INSERT ON pending
                  WHEN NEW.name='stock' BEGIN SELECT RAISE(ABORT,'injected'); END""")
    cn.commit()
    p=subprocess.Popen([wvl,'up','--local','--state','data'],cwd=root,
                       text=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        assert select.select([p.stdout],[],[],35)[0]
        url=urlsplit(json.loads(p.stdout.readline())['url'])
        c=http.client.HTTPConnection(url.hostname,url.port,timeout=5)
        c.request('POST','/'+orders,b'last',{'Idempotency-Key':'last',
                  'Content-Type':'application/octet-stream'})
        try:
            c.getresponse()
            raise AssertionError('broker acknowledged a failed write')
        except http.client.RemoteDisconnected:
            pass
        c.close()
        assert p.wait(timeout=10)!=0 and 'injected' in p.stderr.read()
    finally:
        if p.poll() is None:
            p.terminate()
            p.wait(timeout=5)
    assert cn.execute('select count(*) from pending').fetchone()==(0,)
    assert cn.execute("select count(*) from sent where request='last'").fetchone()==(0,)
    cn.execute('drop trigger refuse')
    cn.commit()
    cn.close()
    with broker() as call:
        call(orders,b'last','last',202)
        assert call(bill)==call(stock)==b'last'
    print('SQLite recovery, lock refusal, 20 concurrent retries, fan-out rollback and replay passed')
