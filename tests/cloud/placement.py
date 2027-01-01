"""Run a real broker, a Go client and its replacement in separate containers."""
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile
import uuid

repo = Path(__file__).resolve().parents[2]
wvl = Path(shutil.which(sys.argv[1])).resolve()
stack = 'wvl-' + uuid.uuid4().hex[:12]
engine = os.getenv('WVL_CONTAINER', 'podman')
node = os.getenv('WVL_NODE_IMAGE', 'docker.io/library/node:26-bookworm-slim')
arch = {'arm64':'arm64','aarch64':'arm64','x86_64':'amd64'}[platform.machine()]
images = []


def tool(*args, data=None, fail=False):
    r = subprocess.run([engine, *args], input=data, capture_output=True,
                       timeout=120)
    if fail:
        assert r.returncode == 1, (args, r.returncode, r.stderr[-500:])
        return r.stderr
    assert not r.returncode, (args, r.returncode, r.stderr[-800:])
    return r.stdout


def build(label, base, command):
    name = 'localhost/' + stack + '-' + label
    folder = work/label
    (folder/'Dockerfile').write_text(
        'FROM '+base+'\nWORKDIR /app\nCOPY . .\nENTRYPOINT ' +
        json.dumps(command) + '\n')
    tool('build','--pull=never','--network=none','-t',name,folder)
    images.append(name)
    return name


def place(private):
    flags = ['--grants','/grants'] if private else []
    cid = tool('run','--pull=never','-d','--network=none','--name',stack,
               '-e','WVL_STDLIB=/app/stdlib',broker,*flags).decode().strip()
    try:
        # Ask the broker's namespace for readiness without exposing a host port.
        tool('exec',cid,'node','-e',"""
            const wait = ms => new Promise(r=>setTimeout(r,ms))
            ;(async()=>{
              for(let i=0;i<300;i++){
                try {
                  const a=await fetch('http://127.0.0.1:7400/health')
                  if(await a.text()==='ready')return
                } catch {}
                await wait(100)
              }
              process.exitCode=1
            })()
        """)
        before = json.loads(tool('logs',cid).splitlines()[0])
        def app(image, *args, grant=None, fail=False):
            data = None
            if grant:
                data = tool('exec',cid,'cat','/grants/'+grant)
            return tool('run','--pull=never','--rm','-i','--read-only',
                        '--cap-drop=all','--network=container:'+cid,
                        '-e','BASE='+before['url'],image,*args,
                        data=data,fail=fail)
        if private:
            assert b'403' in app(old,'order','denied',fail=True)
            assert b'403' in app(new,'order','denied',
                                 grant='subscriptions-stock',fail=True)
            assert app(new,'order','second',grant='topics-orders')==b'Published second\n'
            assert b'403' in app(new,'billing',grant='subscriptions-stock',fail=True)
            for name in ('billing','stock'):
                assert app(new,name,grant='subscriptions-'+name)==b'second\n'
        else:
            assert app(old,'order','first')==b'Published first\n'
            assert app(new,'billing')==b'first\n'
            assert app(new,'order','second')==b'Published second\n'
            assert app(old,'billing')==b'second\n'
            assert app(new,'stock')==b'first\n'
            assert app(old,'stock')==b'second\n'
        # Same container and all three original subscriber processes still live.
        tool('exec',cid,'node','-e',
             'for(const pid of JSON.parse(process.argv[1])) process.kill(pid,0)',
             json.dumps(list(before['workers'].values())))
        assert tool('logs',cid).count(b'"workers"') == 1
        print('Isolated container replacement passed', 'scoped' if private else 'legacy + v2')
    finally:
        tool('rm','-f',cid)


with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    for name in ['broker','legacy','replacement']:
        (work/name).mkdir()
    source = repo/'examples/cloud'
    shutil.copy(wvl,work/'broker/wvl')
    shutil.copytree(repo/'stdlib',work/'broker/stdlib')
    shutil.copy(source/'infra.rs.wvl',work/'broker')
    shutil.copy(source/'node/orders.mjs',work/'replacement')
    subprocess.run(['go','build','-trimpath','-o',work/'legacy/shop',
                    source/'go/shop.go'], check=True,cwd=work, timeout=180,
                   env=dict(os.environ,CGO_ENABLED='0',GOOS='linux',GOARCH=arch))
    try:
        broker = build('broker',node,['node','--stack-size=4000','wvl',
                                      'up','--local','--port','7400'])
        old = build('legacy','scratch',['/app/shop'])
        new = build('replacement',node,['node','orders.mjs'])
        place(False)
        place(True)
    finally:
        for img in reversed(images):
            tool('rmi',img)
