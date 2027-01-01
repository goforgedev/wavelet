"""Join per-module execution evidence with the pinned Go and XGo ledgers."""
import argparse
import csv
from hashlib import sha256
import json
from pathlib import Path
import re

root = Path(__file__).resolve().parents[2]
ref = root/'docs/roadmap/reference'
beta = root/'docs/beta13'
columns = 'language kind name revision coverage module operation law target_programs web_comparisons bounds'.split()


def read(path):
    with path.open() as data:
        return list(csv.DictReader(data,delimiter='\t'))


def registered():
    script = (root/'tests/library/check.sh').read_text()
    return {module:f'tests/library/{folder}/{stem}.lawspec'
            for folder,stem,module in re.findall(
                r'^verify (\w+) (\w+) (\w+) ',script,re.M)}


def measurements(modules,lines):
    observed = {}
    for module in modules:
        counts = [int(m[1]) for line in lines if (m:=re.fullmatch(
            module+r' (\d+) Go comparisons passed',line))]
        targets = [m[1] for line in lines if (m:=re.fullmatch(
            module+r' ([\w-]+) passed',line))]
        if len(counts)!=1 or counts[0]<=0 or 'js' not in targets or len(targets)!=len(set(targets)):
            raise ValueError('missing or repeated measurement for '+module)
        observed[module] = dict(comparisons=counts[0],programs=targets)
    return observed


def extend(previous,log,compiler):
    """Attach a new module without attributing older runs to its compiler."""
    if not compiler or not compiler.is_file():
        raise ValueError('supply the exact compiler used for this run')
    lines=log.read_text().splitlines()
    focus=[m[1] for line in lines if (m:=re.fullmatch(
        r'Library focus (\w+) verified',line))]
    old=previous['modules']
    if (len(focus)!=1 or set(registered())-set(old)!=set(focus)
            or any(line.startswith('Library group ') for line in lines)):
        raise ValueError('expected one new verified module')
    added=measurements(focus,lines)
    added[focus[0]]['compiler']=sha256(compiler.read_bytes()).hexdigest()
    return {**previous,'modules':{**old,**added}}


def observe(log, compiler):
    if not compiler or not compiler.is_file():
        raise ValueError('supply the exact compiler used for this run')
    modules = registered()
    lines = log.read_text().splitlines()
    script = (root/'tests/library/check.sh').read_text()
    groups = {}
    for name, body in re.findall(
            r'^if library_group (\w+); then(.*?)(?=^if library_group |\Z)',
            script,re.M|re.S):
        groups[name] = groups.get(name,0) + len(re.findall(r'^verify ',body,re.M))
    totals = [(m[1],int(m[2])) for line in lines if (m:=re.fullmatch(
        r'Library group (\w+) verified (\d+) modules',line))]
    if (totals != [('all',len(modules))] and
            (sorted(totals) != sorted(groups.items()) or
             sum(n for _,n in totals) != len(modules))):
        raise ValueError('incomplete library run')
    observed = measurements(modules,lines)
    return dict(compiler=sha256(compiler.read_bytes()).hexdigest(),
                modules=observed,pins=json.loads((ref/'pins.json').read_text()))


def render(report):
    pins=json.loads((ref/'pins.json').read_text())
    if any(pins[k]!=report['pins'][k] for k in ['go','xgo']):
        raise ValueError('review changed upstream pin before refreshing the evidence')
    modules=registered()
    if set(report['modules'])!=set(modules):
        raise ValueError('rerun changed module inventory')
    if not re.fullmatch('[a-f0-9]{64}',report['compiler']):
        raise ValueError('invalid compiler digest')
    for module,sample in report['modules'].items():
        if not re.fullmatch('[a-f0-9]{64}',sample.get('compiler',report['compiler'])):
            raise ValueError('invalid compiler digest: '+module)
        programs=sample['programs']
        if ('js' not in programs or len(programs)!=len(set(programs)) or
                type(sample['comparisons']) is not int or sample['comparisons']<1):
            raise ValueError('invalid module evidence: '+module)
    inventory={(r['language'],r['kind'],r['name']) for r in read(ref/'inventory.tsv')}
    rows=[]
    def emit(lang,kind,name,module,op,bounds):
        if (lang,kind,name) not in inventory or not bounds:
            raise ValueError('missing source or scope: '+name)
        sample=report['modules'][module]
        law=modules[module]
        if not (root/law).is_file():
            raise ValueError(law)
        rows.append((lang,kind,name,pins[lang][1],'partial',module,op,law,
                     ','.join(sample['programs']),str(sample['comparisons']),bounds))
    for r in read(beta/'go-references.tsv'):
        for module in r['modules'].split(','):
            emit('go','library',r['package'],module,'-',r['scope'])
    for r in read(beta/'xgo-coverage.tsv'):
        if r['profile']!='open':
            emit('xgo','method',r['receiver']+'.'+r['method'],r['module'],
                 r['function'],r['scope'])
    keys={r[:3] for r in rows}
    if len({r[:6] for r in rows})!=len(rows):
        raise ValueError('duplicate module mapping')
    print(f'{len(keys)} partial references, {len(inventory-keys)} outside this report')
    return ''.join('\t'.join(row)+'\n' for row in [columns,*sorted(rows)])


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    runs=parser.add_mutually_exclusive_group()
    runs.add_argument('--log',type=Path)
    runs.add_argument('--add-log',type=Path,
                      help='append the one newly registered module from a focused run')
    parser.add_argument('--wvl',type=Path)
    args=parser.parse_args()
    results=ref/'library-run.json'
    table=ref/'library-coverage.tsv'
    if args.log or args.add_log:
        report=(observe(args.log,args.wvl) if args.log else
                extend(json.loads(results.read_text()),args.add_log,args.wvl))
        result=render(report)
        results.write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
        table.write_text(result)
    elif render(json.loads(results.read_text()))!=table.read_text():
        raise ValueError('reference table changed, rerun the full library gate')


if __name__=='__main__':
    main()
