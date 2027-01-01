"""Drive the installed-style CLI and its infrastructure from a non-Wavelet app."""
import http.client
import json
import os
from pathlib import Path
import select
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
from urllib.parse import urlsplit

repo = Path(__file__).resolve().parents[2]
wvl = Path(shutil.which(sys.argv[1])).resolve()
example = repo / 'examples/cloud/infra.rs.wvl'
expected = dict(stack='shop', topics=dict(orders='orders', refunds='refunds'),
                links=dict(billing='orders', stock='orders', returns='refunds'))


def cli(*args, fail=False):
    proc = subprocess.run([wvl, *args], cwd=root, capture_output=True,
                          text=True, timeout=35)
    assert (proc.returncode != 0) == fail, (args, proc.stdout, proc.stderr)
    return proc.stderr if fail else proc.stdout


def source_tests():
    data = example.read_text()
    target.write_text(data.replace('orders = Topic', 'orders=Topic'))
    unformatted = target.read_bytes()
    assert json.loads(cli('up', '--local', '--check')) == dict(expected, env='local')
    assert target.read_bytes() == unformatted
    for form in 'canonical rs py ml ex law logo lisp java'.split():
        cli('convert', target, '--to', form, '-o', form)
        val = json.loads(cli('up', '--env', 'local', form, '--check'))
        assert val == dict(expected, env='local')
    for args in [[], ['--env', 'other'], ['--env','aws'],
                 ['--env','aws','--port','4312','-o','bad'],
                 ['--local','--env','gcp'], ['--local','--emit','bad'],
                 ['--local','--port','-1'], ['--local','--port','65536'],
                 ['--local','--port','1','--check'],
                 ['--env','gcp','--check','--emit','bad']]:
        cli('up', *args, fail=True)
    for a, b in [('shop','googreserved'),('shop','x'),('shop','foo-bar'),
                 ('orders"','refunds"'), ('billing','stock'),
                 ('billing','${var.bad}'), ('billing',''),
                 ('bill, orders,','bill, Topic("absent"),'),
                 ('stack() -> Topology','stack() -> Topology needs { Console }')]:
        bad = data.replace(a, b)
        assert bad != data
        target.write_text(bad)
        cli('up','--env','aws','-o','bad',fail=True)
        assert not (root/'bad').exists()
    target.write_bytes(unformatted)
    other=root/'infra.py.wvl'
    other.write_bytes((root/'py/infra.py.wvl').read_bytes())
    assert 'expected one' in cli('up','--local','--check',fail=True)
    other.unlink()
    print('Nine views, non-mutating check, malformed arguments and invalid plans passed')


def exports():
    for env, resource in [('aws','aws_sns_topic_subscription'),
                          ('gcp','google_pubsub_subscription'),
                          ('azure','azurerm_servicebus_subscription')]:
        folder=root/env
        cli('up','--env',env,'--emit',env)
        out=folder/'main.tf.json'
        original=out.read_bytes()
        doc=json.loads(original)
        assert doc['locals']==expected
        assert doc['resource'][resource]['items']['for_each']=='${local.links}'
        output=doc['output']
        assert set(output)=={'topics','subscriptions','publish_permissions',
                            'receive_permissions'}
        source=resource.replace('_subscription','_topic') if env!='aws' else 'aws_sns_topic'
        dest=resource if env!='aws' else 'aws_sqs_queue'
        for name,kind,expected_role in [
                ('publish',source,{'gcp':'roles/pubsub.publisher',
                                   'azure':'Azure Service Bus Data Sender',
                                   'aws':'["sns:Publish"]'}),
                ('receive',dest,{'gcp':'roles/pubsub.subscriber',
                                 'azure':'Azure Service Bus Data Receiver',
                                 'aws':'["sqs:ReceiveMessage","sqs:DeleteMessage"]'})]:
            grant=output[name+'_permissions']['value']
            role=expected_role[env]
            rule = ('jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",'
                    'Action='+role+',Resource=r.arn}]})' if env=='aws' else
                    '{role="'+role+'",scope=r.id}')
            assert grant=='${{for k,r in '+kind+'.items : k => '+rule+'}}', grant
        if env=='aws':
            policy=doc['resource']['aws_sqs_queue_policy']['items']['policy']
            assert 'aws:SourceArn' in policy and 'sns.amazonaws.com' in policy
        cli('up','--env',env,'-o',env,fail=True)
        assert out.read_bytes()==original
        cli('up','--env',env,'py','-o',env+'2')
        assert (root/(env+'2')/'main.tf.json').read_bytes()==original
        if '--providers' in sys.argv:
            for args in (['init','-input=false','-backend=false'],['validate']):
                subprocess.run(['tofu',*args,'-no-color'],cwd=folder,check=True,timeout=240)
    assert target.read_bytes()==example.read_bytes()
    print('All three exports match. Checked collision refusal and automatic formatting')


def local(crash=False):
    proc = subprocess.Popen([wvl,'up','--local','--port','0'],cwd=root,
                            stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    try:
        assert select.select([proc.stdout],[],[],35)[0], 'startup timeout'
        line=proc.stdout.readline()
        assert line, proc.stderr.read()
        info=json.loads(line)
        addr=urlsplit(info.pop('url'))
        children=info.pop('workers')
        assert info==expected and addr.hostname=='127.0.0.1'
        assert set(children)==set(expected['links']) and len(set(children.values()))==3
        if crash:
            os.kill(children['stock'],signal.SIGTERM)
            assert proc.wait(timeout=10)!=0
            assert 'subscription stopped' in proc.stderr.read()
        else:
            def call(route, body=b'', status=200, method='POST', **headers):
                client=http.client.HTTPConnection(addr.hostname,addr.port,timeout=5)
                try:
                    headers['Content-Type']='application/octet-stream'
                    client.request(method,'/'+route,body,headers)
                    r=client.getresponse()
                    assert r.status==status,(r.status,route,status)
                    return r.read()
                finally:
                    client.close()

            assert call('health',method='GET')==b'ready'
            call('topics/orders',status=403,Origin='https://example.org')
            call('topics/absent',status=404)
            call('topics/orders',b'a'*65537,413)
            call('topics/orders',b'\x00\xff',202)
            assert call('subscriptions/stock')==b'\x00\xff'
            assert call('subscriptions/billing')==b'\x00\xff'
            call('subscriptions/returns',status=204)
            # A full subscriber must refuse the whole fan-out, even when
            # a different subscriber has already emptied its own queue.
            for i in range(64):
                msg=bytes([i])
                call('topics/orders',msg,202)
                assert call('subscriptions/stock')==msg
            call('topics/orders',b'dropped',429)
            call('subscriptions/stock',status=204)
            for i in range(64):
                assert call('subscriptions/billing')==bytes([i])
            call('topics/orders',b'again',202)
            assert call('subscriptions/stock')==b'again'
            call('topics/refunds',b'money',202)
            assert call('subscriptions/returns')==b'money'
            if '--go' in sys.argv:
                # The Go executable gets only the address. It has no Wavelet
                # dependency or shared process state with the other clients.
                def shop(*args, ok=True):
                    p = subprocess.run([root/'shop', *args], cwd=root,
                                       env={'BASE': addr.geturl()},
                                       capture_output=True, timeout=10)
                    assert p.returncode == (0 if ok else 1), p.stderr
                    return p.stdout if ok else p.stderr

                assert shop('billing') == b'again\n'
                assert shop('order', 'order-172') == b'Published order-172\n'
                assert call('subscriptions/stock') == b'order-172'
                assert shop('billing') == b'order-172\n'
                assert shop('orders', '172') == b'Published 172\n'
                assert b'no order history' in shop('orders')
                assert b'nonempty' in shop('orders', '', ok=False)
                for consumer in ('billing', 'stock'):
                    assert shop(consumer) == b'172\n'
                    assert shop(consumer, ok=False) == b'no pending orders\n'
                assert call('health', method='GET') == b'ready'
                print('Independent Go processes and Python shared one running stack')
            proc.terminate()
            assert proc.wait(timeout=10)==0,proc.stderr.read()
        for pid in children.values():
            try:
                os.kill(pid,0)
            except ProcessLookupError:
                continue
            raise AssertionError(('orphan worker',pid))
        with socket.socket() as sock:
            assert sock.connect_ex((addr.hostname,addr.port))!=0
    finally:
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=10)


with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    target=root/example.name
    source_tests()
    exports()
    if '--go' in sys.argv:
        subprocess.run(['go', 'build', '-o', root/'shop',
                        repo/'examples/cloud/go/shop.go'], cwd=root,
                       check=True, timeout=180)
    local()
    local(crash=True)
    print('Python to 3 workers, fan-out, backpressure, restart, crash and shutdown passed')
