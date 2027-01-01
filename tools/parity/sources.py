"""Index upstream names at immutable revisions. No support is inferred."""
import argparse
import csv
import json
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]
REF = ROOT / 'docs/roadmap/reference'
BASE = 'unison-src/transcripts-using-base/all-base-hashes.output.md'


def download(path, *cmd):
    data = subprocess.check_output(cmd)
    path.write_bytes(data)


def sources(cache, manifest):
    """Use only the library subtree for Rattle. GitHub truncates its root."""
    for key, (repo, sha) in manifest.items():
        if key == 'go':
            download(cache / 'go_spec.html', 'curl', '-fsSL',
                     f'https://raw.githubusercontent.com/{repo}/{sha}/doc/go_spec.html')
            continue
        name = key
        revision = sha
        prefix = ''
        if key == 'rattle':
            prefix = 'rattle/library/'
            name = 'rattle.library'
            for namepart in prefix.strip('/').split('/'):
                data = subprocess.check_output(
                    ['gh', 'api', f'repos/{repo}/git/trees/{revision}'])
                revision = next(t['sha'] for t in json.loads(data)['tree']
                                if t['path'] == namepart and t['type'] == 'tree')
        tree = cache / (name + '.tree')
        download(tree, 'gh', 'api', f'repos/{repo}/git/trees/{revision}?recursive=1')
        data = json.loads(tree.read_bytes())
        if data['truncated'] or not data['tree']:
            raise ValueError(f'incomplete tree for {key}')
        files = (prefix+t['path'] for t in data['tree'] if t['type'] == 'blob')
        (cache / (name + '.paths')).write_text(''.join(f+'\n' for f in files))
        if key == 'unison':
            download(cache / Path(BASE).name, 'curl', '-fsSL',
                     f'https://raw.githubusercontent.com/{repo}/{sha}/{BASE}')


def reference_lines(cache):
    rules = {
        'blood': [
            ('library', r'std/(?!.*_tests?\.blood$).+\.blood'),
            ('language', r'docs/guide/.+\.md')],
        'idris': [
            ('library', r'libs/(?:base|prelude|linear|network|contrib|test)/.+\.idr'),
            ('language', r'docs/source/(?:proofs|ffi|reference|tutorial|app)/.+\.rst')],
        'lean': [
            ('library', r'src/(?:Init|Std|Lean)(?:/.+)?\.lean'),
            ('language', r'src/Lean/Parser/.+\.lean')],
        'erlang': [
            ('library', r'(?:lib/[^/]+|erts/(?:preloaded|etc))/src/.+\.erl'),
            ('language', r'system/doc/reference_manual/.+\.md')],
        'elixir': [
            ('language', r'lib/elixir/pages/(?:getting-started|meta-programming|mix-and-otp|references)/.+\.md'),
            ('library', r'lib/(?:elixir|ex_unit|iex|logger|mix|eex)/lib/.+\.ex')],
        'wing': [
            ('language', r'docs/docs/0[23]-.+/.+\.md'),
            ('library', r'packages/@winglang/sdk/src/cloud/(?!index\.)[^/]+\.ts')],
        'xgo': [
            ('library', r'(?:builtin|x|test|dql|tpl)/.+(?<!_test)\.go'),
            ('language', r'(?:cl/_test[^/]+/[^/]+/in\.(?:xgo|gop)|doc/[^/]+\.md)')],
        'rattle.library': [
            ('library', r'rattle/library/(?!third_party/)[^/]+/src/.+\.rt')],
        'unison': [
            ('language', r'unison-src/(?:transcripts/[^/]+(?<!\.output)\.md|tests/.+\.u)')]
    }
    for file, groups in rules.items():
        lang = file.split('.')[0]
        paths = (cache / (file + '.paths')).read_text().splitlines()
        for category, pattern in groups:
            hits = [path for path in paths if re.fullmatch(pattern, path)]
            if not hits:
                raise ValueError((lang, pattern))
            for path in hits:
                yield lang, category, path
    for doc in ['REFERENCE', 'GUIDE', 'MACROS', 'THREAT_MODEL']:
        yield 'rattle', 'language', 'rattle/docs/' + doc + '.md'
    transcript = (cache / Path(BASE).name).read_text()
    entries = re.split(r'(?m)^  [0-9]+\. +-- #[^\n]+\n', transcript)[1:]
    if not entries:
        raise ValueError("missing Unison base transcript")
    for entry in entries:
        title = entry.splitlines()[0].strip()
        match = re.match(r'(?:(?:builtin|unique|structural) )*(?:type|ability) (\S+)', title)
        name = match[1] if match else title.split(' : ')[0].split(',')[0]
        if not name or ' ' in name:
            raise ValueError(title)
        yield 'unison', 'library', name
    spec = (cache/'go_spec.html').read_text()
    for section in re.findall(r'<h[234] id="([^"]+)"', spec):
        yield 'go', 'language', 'doc/go_spec.html#' + section
    for pkg in (ROOT / 'docs/beta13/go-stdlib.txt').read_text().splitlines():
        yield 'go', 'library', pkg
    for entry in csv.DictReader((ROOT/'docs/beta13/xgo-methods.tsv').open(),
                                delimiter='\t'):
        yield 'xgo', 'method', entry['receiver'] + '.' + entry['method']


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--cache', type=Path, help='use already downloaded source lists')
    p.add_argument('--check', action='store_true')
    args = p.parse_args()
    manifest = json.loads((REF / 'pins.json').read_text())
    with TemporaryDirectory() as folder:
        cache = args.cache or Path(folder)
        if not args.cache:
            sources(cache, manifest)
        rows = sorted(set(reference_lines(cache)))
    result = 'language\tkind\tname\n' + ''.join('\t'.join(r)+'\n' for r in rows)
    out = REF / 'inventory.tsv'
    if args.check:
        if result != out.read_text():
            raise SystemExit('reference inventory drift')
    else:
        out.write_text(result)
    for lang in sorted({r[0] for r in rows}):
        print(lang, {kind:sum(r[:2] == (lang,kind) for r in rows)
                     for kind in ['language','library','method']})


if __name__ == '__main__':
    main()
