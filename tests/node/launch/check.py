"""Check the Node opener and its Wavelet authority boundary."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

here = Path(__file__).resolve().parent
root = here.parents[2]
wvl = Path(shutil.which(sys.argv[1])).absolute()
library = root / 'stdlib/node'
provider = library / 'launch_host.rs.wvl'
wrapper = library / 'launch.rs.wvl'
count = 0


def run(*args, reason=None):
    global count
    proc = subprocess.run([wvl, *args], text=True, cwd=root,
                          capture_output=True, timeout=60)
    if not reason and proc.returncode == 0:
        return
    if reason and proc.returncode == 1 and reason in proc.stderr + proc.stdout:
        count += 1
        return
    raise AssertionError((args, reason, proc.stdout, proc.stderr))


with TemporaryDirectory() as work:
    tmp = Path(work)
    os.environ.update(WVL_STDLIB=str(root/'stdlib'), WVL_REFERENCE=str(tmp/'off'))
    host = tmp / 'node_modules/wavelet-node/launch.mjs'
    host.parent.mkdir(parents=True)
    shutil.copyfile(library/'launch.mjs', host)
    app = tmp / 'app.mjs'
    run('format', '--check', provider, wrapper, here)
    run('web', 'Startup', provider, wrapper, here/'call.rs.wvl', '-o', app)
    subprocess.run(['node', here/'live.mjs', host, app], check=True, timeout=30)
    bad = tmp/'bad.mjs'
    probe = tmp/'bad.rs.wvl'

    def reject(reason, src, *modules):
        probe.write_text('module Bad\n' + src + '\n')
        run('web', 'Bad', *modules, probe, '-o', bad, reason=reason)
        if bad.exists():
            raise AssertionError('rejected input wrote output')

    direct = ('import LaunchHost (claimLaunch)\nexport bad\n'
              'fn bad()->Int {claimLaunch()}')
    reject('unknown module', direct)
    reject('undeclared effects', direct, provider)
    reject('undeclared effects', direct.replace('claimLaunch()',
           'external_0_claimLaunch()'), provider)
    reject('undeclared effects', direct.replace('->Int', '->Int needs {State}'),
           provider)
    reject('undeclared effects', '''import LaunchHost (submitLaunch)
export bad
fn bad()->Int {submitLaunch(1,"url")}''', provider)
    api = '''import LocalBrowser (LaunchOwner,LaunchResult,cancelLaunch,openLocal,status)
export bad
'''
    for reason, src in [
        ('undeclared effects', 'fn bad()->Text {openLocal("")}'),
        ('unconsumed linear values', 'fn bad(o:LaunchOwner)->Text {""}'),
        ('duplicate linear use', '''
fn bad(o:LaunchOwner)->LaunchResult needs {BrowserLaunch} {
    let first = cancelLaunch(o);
    cancelLaunch(o)
}'''),
        ('branches consume different linear values', '''
fn bad(o:LaunchOwner,b:Bool)->Text needs {BrowserLaunch} {
    if b {status(cancelLaunch(o))} else {""}
}'''),
        ('undeclared effects',
         'fn bad(o:LaunchOwner)->LaunchResult {cancelLaunch(o)}'),
        ('unknown value', 'fn bad(o:LaunchOwner)->Int {invoke(o,Open())}'),
        ('borrowed, mutable or linear field',
         'struct Save {o:LaunchOwner}\nfn bad()->Int {1}'),
    ]:
        reject(reason, api + src, provider, wrapper)

    fake = tmp/'foreign.rs.wvl'
    raw = provider.read_text()
    for decl in [
        raw.replace(' needs { BrowserLaunch }', ''),
        raw.replace('BrowserLaunch', 'TaskData'),
        raw.replace('Int, Text', 'Int, Bool'),
        raw.replace('-> Int', '-> Bool'),
        raw.replace('wavelet-node', 'other'),
        raw.replace('LaunchHost', 'Alternate'),
        raw.replace('claimLaunch', 'other'),
        'foreign Fake "other" {fn open()->Int needs {BrowserLaunch}}',
    ] + [f'foreign Fake "{path}" {{fn withBrowserLaunch()->Int}}' for path in
         ['wavelet-node/launch.mjs', 'wavelet-node/./launch.mjs',
          'Wavelet-node/lib/../LAUNCH.mjs']]:
        fake.write_text(decl)
        reject('invalid LaunchHost binding', 'export bad\nfn bad()->Int{0}', fake)
    print(f'{count} launch authority, ownership and provider refusals passed')
