"""Check the generated Node host, one-use ownership and both effect sites."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

here = Path(__file__).resolve().parent
root = here.parents[2]
wvl = Path(shutil.which(sys.argv[1])).absolute()
hostlib = Path('stdlib/node')
provider = hostlib / 'reply_host.rs.wvl'
wrapper = hostlib / 'reply.rs.wvl'
count = 0


def run(*args, reason=None):
    global count
    proc = subprocess.run([wvl, *args], text=True, cwd=root, capture_output=True)
    if not reason and proc.returncode == 0:
        return proc.stdout
    if reason and proc.returncode == 1 and reason in proc.stderr + proc.stdout:
        count += 1
        return
    raise AssertionError((args, reason, proc.stdout, proc.stderr))


with TemporaryDirectory() as work:
    tmp = Path(work)
    os.environ.update(WVL_STDLIB=str(root/'stdlib'), WVL_REFERENCE=str(tmp/'off'))
    host = tmp / 'node_modules/wavelet-node/host.mjs'
    host.parent.mkdir(parents=True)
    app = tmp / 'app.mjs'
    headers = [Path('stdlib/text/search.rs.wvl'), Path('stdlib/net/headers.rs.wvl'),
               hostlib/'header_reply.rs.wvl']
    run('format', '--check', provider, wrapper, hostlib/'host.rs.wvl', here, *headers)
    host.write_text(run('run', hostlib/'host.rs.wvl'))
    run('web', 'ReplyService', hostlib/'http_host.rs.wvl', provider, wrapper, *headers,
        here/'service.rs.wvl', '-o', app)
    subprocess.run(['node', here/'live.mjs', host, app], check=True)

    # Confirm the release check matters even if raw client code claims a
    # reply, abandons it and returns an otherwise valid body.
    def abandoned(expected, code):
        p = subprocess.run(['node', host, app, '--request', 'GET', '/abandon'],
                           capture_output=True, text=True)
        if p.returncode != code or p.stdout.strip() != expected:
            raise AssertionError((p.returncode, p.stdout, p.stderr))

    abandoned('{"error":"invalid service response"}', 1)
    host.write_text(host.read_text().replace('active.reply.body !== body', 'false'))
    abandoned('true', 0)

    bad = tmp/'bad.mjs'
    probe = tmp/'bad.rs.wvl'

    def reject(reason, src, *modules):
        probe.write_text('module Bad\n' + src + '\n')
        run('web', 'Bad', *modules, probe, '-o', bad, reason=reason)
        if bad.exists():
            raise AssertionError('rejected input wrote output')

    direct = 'import ReplyHost (claimReply)\nexport bad\nfn bad()->Int {claimReply()}'
    reject('unknown module', direct)
    reject('undeclared effects', direct, provider)
    reject('undeclared effects', direct.replace('{claimReply()}', '{external_0_claimReply()}'), provider)
    reject('undeclared effects', direct.replace('->Int', '->Int needs {State}'), provider)
    reject('undeclared effects', '''import ReplyHost (settleReply)
export bad
fn bad()->Bool {settleReply(1,200,"","true")}''', provider)

    api = 'import OwnedReply (ReplyOwner,send,cancelReply)\nexport bad\n'
    for reason, src in [
        ('unconsumed linear values', 'fn bad(o:ReplyOwner)->Text {""}'),
        ('duplicate linear use', '''fn bad(o:ReplyOwner)->Text needs {HttpReply} {
            let first = send(o,200,"","true");
            cancelReply(o)
        }'''),
        ('branches consume different linear values', '''fn bad(o:ReplyOwner,b:Bool)->Text needs {HttpReply} {
            if b {cancelReply(o)} else {""}
        }'''),
        ('undeclared effects', 'fn bad(o:ReplyOwner)->Text {cancelReply(o)}'),
        ('unknown value', 'fn bad(o:ReplyOwner)->Int {invoke(o,OpenReply())}'),
        ('borrowed, mutable or linear field', 'struct Save {o:ReplyOwner}\nfn bad()->Int {1}'),
    ]:
        reject(reason, api + src, provider, wrapper)

    header_api = """import OwnedReply (ReplyOwner, cancelReply)
import HeaderReply (sendHeaders)
import HttpHeaders (empty)
export bad
"""
    reject('undeclared effects', header_api +
           'fn bad(o:ReplyOwner)->Text{sendHeaders(o,200,empty(),"true")}',
           provider, wrapper, *headers)
    reject('duplicate linear use', header_api + """
fn bad(o:ReplyOwner)->Text needs {HttpReply} {
    let reply = sendHeaders(o,200,empty(),"true");
    cancelReply(o)
}""", provider, wrapper, *headers)
    fake = tmp/'foreign.rs.wvl'
    raw = (root/provider).read_text()
    for decl in [
        raw.replace(' needs { HttpReply }', ''),
        raw.replace('HttpReply', 'TaskData'),
        raw.replace('Int, Int', 'Int, Bool'),
        raw.replace('-> Bool', '-> Int'),
        raw.replace('wavelet-node', 'other'),
        raw.replace('ReplyHost', 'Alternate'),
        raw.replace('claimReply', 'other'),
    ] + [f'foreign Fake "{path}" {{fn claimReply()->Int}}' for path in
         ['wavelet-node/host.mjs', 'wavelet-node/./host.mjs',
          'Wavelet-node/lib/../HOST.mjs']]:
        fake.write_text(decl)
        reject('invalid ReplyHost binding', 'export bad\nfn bad()->Int{0}', fake)
    print(f'{count} ownership, authority and provider refusals and one missing-release mutation passed')
