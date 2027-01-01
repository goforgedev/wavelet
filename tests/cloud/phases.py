"""Local preflight purity and live capabilities across two equal topologies."""
from contextlib import contextmanager
import http.client
import json
from pathlib import Path
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from urllib.parse import urlsplit

wvl = Path(shutil.which(sys.argv[1])).resolve()
repo = Path(__file__).resolve().parents[2]
source = (repo/'examples/cloud/infra.rs.wvl').read_text()


@contextmanager
def stack(name, *opts):
    folder = root/name
    process = subprocess.Popen([wvl,'up','--local','--grants',folder,*opts],
                               cwd=root, stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE, text=True)
    try:
        assert select.select([process.stdout],[],[],40)[0]
        line = process.stdout.readline()
        assert line, process.stderr.read()
        yield urlsplit(json.loads(line)['url']), folder, process
    finally:
        process.terminate()
        assert process.wait(timeout=10)==0, process.stderr.read()
        assert not folder.exists()


def begin(addr, path, grant, n):
    con = http.client.HTTPConnection(addr.hostname,addr.port,timeout=5)
    con.putrequest('POST',path)
    con.putheader('Content-Type','application/octet-stream')
    con.putheader('Content-Length',str(n))
    con.putheader('Authorization','Bearer '+grant)
    con.endheaders()
    return con


def finish(con, data, code):
    try:
        if data:
            con.send(data)
        res = con.getresponse()
        assert res.status == code,(res.status,code)
        return res.read()
    finally:
        con.close()


def post(addr,path,grant,code,data=b''):
    return finish(begin(addr,path,grant,len(data)),data,code)


def wait_for_change(folder, previous):
    end = time.monotonic()+5
    while time.monotonic()<end:
        current = {k:(folder/k).read_text() for k in previous}
        if all(current[k]!=v for k,v in previous.items()):
            return current
        time.sleep(.01)
    raise AssertionError('active grants did not rotate')


def reject(text,*args):
    target.write_text(text)
    cmd = [wvl,'up','--local',*args]
    p = subprocess.run(cmd,cwd=root,text=True,capture_output=True,timeout=15)
    assert p.returncode and not p.stdout, (args,p)
    assert not (root/'bad').exists()
    return p.stderr


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    target = root/'infra.rs.wvl'
    for ttl in ('0','-1','0.2','86401','1e2'):
        reject(source,'--grants','bad','--grant-ttl',ttl)
    reject(source,'--grant-ttl','1')
    for decl in ('',' needs { Console }'):
        impure = source.replace('stack() -> Topology','stack() -> Topology'+decl)
        impure = impure.replace('let orders', 'let side = emit(); let orders')
        impure += '\nfn emit() -> Unit needs { Console } { print(17) }\n'
        assert 'effect' in reject(impure,'--grants','bad').lower()
    # The runtime Reader grant cannot be captured by the preflight entry,
    # even through a helper whose own effect is declared.
    capture = source.replace('module Infrastructure', 'module Infrastructure\ngrants')
    capture = capture.replace('let orders', 'let n = captured(); let orders')
    capture += ('\nfn captured() -> Int needs { Streams } {'
                ' let input = reader("orders"); let body = read_all_bytes(input);'
                ' let done = close_reader(input); byte_len(body) }\n')
    assert 'undeclared effects' in reject(capture,'--grants','bad')
    missing=source.replace('subscribe(shop, orders,','subscribe(shop, Topic("elsewhere"),')
    assert 'undeclared topic' in reject(missing,'--grants','bad')
    target.write_text(source)
    send, receive = '/topics/orders','/subscriptions/billing'
    with stack('A') as (a,one,process), stack('B','--grant-ttl','2') as (b,two,_):
        assert a != b
        old = {f.name:f.read_text() for f in one.iterdir()}
        issued = {f.name:f.read_text() for f in two.iterdir()}
        assert old.keys()==issued.keys() and not set(old.values()) & set(issued.values())
        for key,grant in old.items():
            route = '/' + key.replace('-','/')
            post(b,route,grant,403)
            post(a,route,issued[key],403)
        pub = old['topics-orders']
        read = old['subscriptions-billing']
        post(a,send,pub,202,b'kept')
        post(b,send,issued['topics-orders'],202,b'other')
        delayed = begin(a,send,pub,2)
        delayed.send(b'X')
        expires = begin(b,send,issued['topics-orders'],2)
        expires.send(b'Y')
        process.send_signal(signal.SIGHUP)
        active = wait_for_change(one,old)
        finish(delayed,b'Z',403)
        post(a,send,pub,403,b'outdated')
        post(a,receive,read,403)
        reader = active['subscriptions-billing']
        assert post(a,receive,reader,200)==b'kept'
        post(a,receive,reader,204)
        post(a,send,active['topics-orders'],202,b'fresh')
        assert post(a,receive,reader,200)==b'fresh'
        time.sleep(2.05)
        finish(expires,b'Z',403)
        post(b,receive,issued['subscriptions-billing'],403)
        post(b,send,issued['topics-orders'],403,b'expired')
    print('Pure preflight, two isolated stacks, rotation, expiry and held requests passed')
