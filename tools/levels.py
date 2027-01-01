"""Track entire dependency layers from a fixed baseline without accepting work."""
import argparse
import json
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]
graph = 'docs/roadmap/frontier.json'


def load(rows):
    index = {n['key']: n for n in rows}
    if len(index) != len(rows):
        raise ValueError('duplicate task')
    for key, n in index.items():
        if type(n['done']) is not bool or not set(n['needs']) <= index.keys():
            raise ValueError('invalid task: ' + key)
        if n['done'] and not all(index[k]['done'] for k in n['needs']):
            raise ValueError('unresolved dependencies: ' + key)
    return index


def levels(before, now, depth):
    # Freeze the set of work at each depth. A long path to a prerequisite
    # outweighs any shorter path. Do not double-count joins or newly added work.
    original, current = load(before), load(now)
    missing = original.keys() - current.keys()
    if missing:
        raise ValueError('removed tasks: ' + ', '.join(sorted(missing)))
    for key, task in original.items():
        if not set(task['needs']) <= set(current[key]['needs']):
            raise ValueError('removed dependency: ' + key)
        if task['done'] and not current[key]['done']:
            raise ValueError('reopened prerequisite: ' + key)
    complete = {k for k, n in original.items() if n['done']}
    accepted = {k for k, n in current.items() if n['done']}
    result = []
    while len(complete) < len(original):
        batch = sorted(k for k, n in original.items()
                       if k not in complete and set(n['needs']) <= complete)
        if not batch:
            raise ValueError('cyclic baseline')
        if len(result) < depth:
            entries = []
            for key in batch:
                task = current[key]
                blocked = sorted(set(task['needs']) - accepted)
                if task['done'] and not task.get('evidence'):
                    raise ValueError('missing acceptance evidence: ' + key)
                status = 'checked' if task['done'] else ('blocked' if blocked else 'ready')
                entries.append((key, status, ','.join(blocked) or '-'))
            result.append(entries)
        complete.update(batch)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('baseline', help='starting Git commit in this repository')
    parser.add_argument('--depth', type=int, default=3)
    parser.add_argument('--require-complete', action='store_true')
    args = parser.parse_args()
    if not re.fullmatch('[0-9a-f]{7,40}', args.baseline) or args.depth < 1:
        parser.error('supply a commit hash and positive depth')
    data = subprocess.check_output(
        ['git', 'show', args.baseline + ':' + graph], cwd=root)
    batches = levels(json.loads(data), json.loads((root/graph).read_text()), args.depth)
    pending = 0
    for i, batch in enumerate(batches, 1):
        count = sum(status == 'checked' for _, status, _ in batch)
        print(f'Level {i}  {count}/{len(batch)} checked')
        pending += len(batch) - count
        for row in batch:
            print(i, *row, sep='\t')
    print(f'{pending} remaining across {len(batches)} levels')
    return int(args.require_complete and pending > 0)


if __name__ == '__main__':
    raise SystemExit(main())
