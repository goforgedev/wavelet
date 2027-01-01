"""HTTP compatibility, discovery and scoped grants against the running CLI."""
import base64
import http.client
import json
import os
from pathlib import Path
import select
import shutil
import stat
import subprocess
import sys
import tempfile
from urllib.parse import urlsplit

repo = Path(__file__).resolve().parents[2]
wvl = Path(shutil.which(sys.argv[1])).resolve()
media = ('application/octet-stream', 'application/json')


def check(private, old=None):
    directory = root/'grants'
    args = [wvl, 'up', '--local']
    if private:
        args.extend(['--grants', directory])
    proc = subprocess.Popen(args, cwd=root, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, text=True)
    try:
        assert select.select([proc.stdout], [], [], 40)[0]
        line = proc.stdout.readline()
        assert line, proc.stderr.read()
        info = json.loads(line)
        url = urlsplit(info['url'])

        def call(path, status, body=b'', grant=None, get=False):
            conn = http.client.HTTPConnection(url.hostname, url.port, timeout=5)
            try:
                headers = {'Content-Type': media[path.startswith('/v2/')]}
                if grant:
                    headers['Authorization'] = 'Bearer ' + grant
                conn.request('GET' if get else 'POST', path, body, headers)
                res = conn.getresponse()
                data = res.read()
                assert res.status == status, (path, res.status, status)
                if status == 200:
                    assert res.getheader('Content-Type') == (
                        media[1] if get else headers['Content-Type'])
                return data
            finally:
                conn.close()

        doc = call('/bindings', 200, get=True)
        api = json.loads(doc)
        if '--schema' in sys.argv:
            from openapi_spec_validator import validate
            validate(api)
        assert api['openapi'] == '3.1.0'
        assert api['servers'] == [{'url': info['url']}]
        assert api['info']['title'] == 'shop'
        assert api['x-wavelet-max-bytes'] == 65536
        keys = {}
        for kind, table in [('topics', info['topics']), ('subscriptions', info['links'])]:
            for name, topic in table.items():
                key = kind + '-' + name
                keys[key] = None
                if private:
                    path = directory/key
                    assert stat.S_IMODE(path.stat().st_mode) == 0o600
                    token = path.read_text()
                    assert len(token)==64 and token not in line and token.encode() not in doc
                    keys[key] = token
                for version in (1,2):
                    op = api['paths'][f'/v{version}/{kind}/{name}']['post']
                    assert op['x-wavelet-grant'] == (key if private else None)
                    assert op['x-wavelet-topic'] == topic
                    envelope = op.get('requestBody') or op['responses']['200']
                    assert list(envelope['content']) == [media[version-1]]
        assert len(api['paths']) == len(keys)*2
        send = keys['topics-orders']
        bill = keys['subscriptions-billing']
        take = keys['subscriptions-stock']
        if private:
            assert api['security'] == [{'grant': []}]
            assert stat.S_IMODE(directory.stat().st_mode) == 0o700
            assert len(set(keys.values())) == len(keys)
            for prefix in ('','/v1','/v2'):
                for denied in (None, old, bill, send[:-1]):
                    call(prefix+'/topics/orders', 403, b'ignored', denied)
                call(prefix+'/subscriptions/billing', 403, grant=send)
                call(prefix+'/subscriptions/stock', 403, grant=bill)
            call('/subscriptions/billing', 204, grant=bill)
            call('/subscriptions/stock', 204, grant=take)
        else:
            assert 'security' not in api
        call('/v3/topics/orders', 404, grant=send)
        for invalid in (b'{}', b'"*"', b'"YQ"', b'"YR=="', b'null', b'\xff'):
            call('/v2/topics/orders', 400, invalid, send)
        call('/v2/topics/orders', 413, json.dumps(
            base64.b64encode(bytes(65537)).decode()).encode(), send)
        for raw in (b'', b'\x00\xff', bytes(range(256))*256):
            encoded = json.dumps(base64.b64encode(raw).decode()).encode()
            call('/topics/orders', 202, raw, send)
            call('/v2/topics/orders', 202, encoded, send)
            if private:
                call('/subscriptions/billing', 403, grant=take)
                call('/v2/subscriptions/billing', 403, grant=old)
            for v, expected in (('v2',encoded),('v1',raw)):
                assert call('/'+v+'/subscriptions/billing',200,grant=bill)==expected
                assert call('/subscriptions/stock',200,grant=take)==raw
        call('/subscriptions/billing',204,grant=bill)
        call('/v2/subscriptions/stock',204,grant=take)
        assert call('/bindings',200,get=True)==doc
        return send
    finally:
        proc.terminate()
        assert proc.wait(timeout=10)==0, proc.stderr.read()
        assert not directory.exists()


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    shutil.copy(repo/'examples/cloud/infra.rs.wvl',root)
    check(False)
    print('Discovery, legacy and versioned binary/JSON delivery passed')
    if '--public-only' not in sys.argv:
        earlier = check(True)
        assert check(True, earlier) != earlier
        for args in (['--local','--check'], ['--env','aws','-o','out'], ['--local']):
            p = subprocess.run([wvl,'up',*args,'--grants',root],
                               cwd=root,capture_output=True,timeout=15)
            assert p.returncode and not (root/'out').exists()
        print('Scoped grants, legacy enforcement, rotation, denial and cleanup passed')
