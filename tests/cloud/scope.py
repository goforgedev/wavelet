"""Use wvl up outputs and only mocked OpenTofu plan operations."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('wvl')
parser.add_argument('--providers', action='store_true')
parser.add_argument('--mirror', type=Path)
args = parser.parse_args()
wvl = Path(shutil.which(args.wvl)).resolve()
tool = repo/'tools/cloud-scope.mjs'
aws = '123456789012'
sub = '11111111-2222-3333-4444-555555555555'
ns = f'/subscriptions/{sub}/resourceGroups/shop-stage-messaging/providers/Microsoft.ServiceBus/namespaces/samplebus-stage'
targets = {
    'aws': (11, aws, ['--region','us-east-1'], 'aws_sns_topic', 'region', 'us-west-2'),
    'gcp': (5, 'sample-project', [], 'google_pubsub_topic', 'project_id', 'other-project'),
    'azure': (7, sub, ['--region','eastus','--namespace','samplebus'],
              'azurerm_servicebus_topic', 'subscription_id', '22222222-2222-3333-4444-555555555555')
}
mocks = {
    'aws': f"""mock_provider "aws" {{
  mock_resource "aws_sns_topic" {{
    defaults = {{ arn = "arn:aws:sns:us-east-1:{aws}:store" }}
  }}
  mock_resource "aws_sqs_queue" {{
    defaults = {{
      arn = "arn:aws:sqs:us-east-1:{aws}:store"
      id = "https://sqs.us-east-1.amazonaws.com/{aws}/store"
      url = "https://sqs.us-east-1.amazonaws.com/{aws}/store"
    }}
  }}
}}""",
    'azure': f"""mock_provider "azurerm" {{
  mock_resource "azurerm_servicebus_namespace" {{
    defaults = {{ id = "{ns}" }}
  }}
  mock_resource "azurerm_servicebus_topic" {{
    defaults = {{ id = "{ns}/topics/shop-stage-orders" }}
  }}
}}""",
    'gcp': 'mock_provider "google" {}'
}


def run(*command, fail=None, cwd=None):
    env = os.environ.copy()
    if command[0] == 'tofu':
        # No inherited CLI arguments, cloud credentials or workspace choice.
        keep = ['PATH','HOME','TMPDIR']
        if not args.mirror:
            keep.append('TF_PLUGIN_CACHE_DIR')
        env = {k:env[k] for k in keep if k in env}
    p = subprocess.run(command, cwd=cwd, env=env, text=True,
                       capture_output=True, timeout=240)
    if fail:
        assert p.returncode == 1 and fail in p.stderr, (command,p.stdout,p.stderr)
    else:
        assert p.returncode == 0, (command,p.stdout,p.stderr)
    return p.stdout


def plans(folder, target):
    _, _, _, topic, var, wrong = targets[target]
    checks = f'{topic}.items["orders"].name == "shop-stage-orders"'
    if target == 'azure':
        checks += ' && azurerm_servicebus_namespace.stack.name == "samplebus-stage"'
    test = folder/'scope.tftest.hcl'
    test.write_text(mocks[target] + f"""
run "scoped" {{
  command = plan
  assert {{
    condition = {checks}
    error_message = "Unexpected physical destination."
  }}
}}
run "wrong_destination" {{
  command = plan
  variables {{
    {var} = "{wrong}"
  }}
  expect_failures = [output.wavelet_scope]
}}
""")
    plugins = ['-plugin-dir='+str(args.mirror.resolve())] if args.mirror else []
    run('tofu','init','-backend=false','-input=false','-no-color',*plugins,cwd=folder)
    run('tofu','validate','-no-color',cwd=folder)
    result = run('tofu','test','-filter='+test.name,'-no-color',cwd=folder)
    assert '2 passed, 0 failed' in result, result
    print(target, 'schema and mock plans passed, including wrong destination')


def exercise(root, target):
    n, account, extra, *_ = targets[target]
    folder = root/target
    run(wvl,'up','--env',target,root/'source','--emit',folder)
    main = folder/'main.tf.json'
    data = main.read_bytes()
    doc = json.loads(data)
    base = ['node',tool,folder,'--target',target,'--account',account,*extra,
            '--environment','stage']
    run(*base,'--environment','prod',fail='duplicate scope option')
    other = base.copy()
    other[4] = 'azure' if target == 'aws' else 'aws'
    run(*other,fail='unexpected export')
    run(*base,'--max-resources',str(n-1),fail='approved maximum')
    run(*base,'--check',fail='missing or changed review')
    run(*base[:-1],'../other',fail='invalid environment')
    assert list(folder.iterdir()) == [main]
    summary = run(*base,'--max-resources',str(n))
    assert json.loads(summary)['resources'] == n
    assert main.read_bytes() == data
    override = folder/'scope_override.tf.json'
    before = override.read_bytes()
    config = json.loads(before)
    assert config['locals']['stack'] == 'shop-stage'
    backend = config['terraform']['backend']['local']
    assert backend['path'] == f'wavelet-{target}-{account}-shop-stage.tfstate'
    settings = next(iter(config['provider'].values()))
    assert settings == {
        'aws':dict(allowed_account_ids=[aws],region='us-east-1'),
        'gcp':dict(project='sample-project'),
        'azure':dict(subscription_id=sub)
    }[target]
    for kind, members in doc['resource'].items():
        for name in members:
            assert config['resource'][kind][name]['lifecycle']['prevent_destroy'] is True
    assert run(*base) == run(*base,'--check') == summary
    run(*base[:-1],'prod',fail='changed review')
    other = base.copy()
    other[6] = {'aws':'222222222222','gcp':'second-project','azure':sub.replace('1','6')}[target]
    run(*other,'--check',fail='changed review')
    assert before == override.read_bytes()
    override.write_bytes(before.replace(b'"prevent_destroy": true',b'"prevent_destroy": false'))
    run(*base,'--check',fail='changed review')
    override.write_bytes(before)
    additional = folder/'extra.tofu'
    additional.write_text('locals {}')
    run(*base,'--check',fail='unexpected configuration')
    additional.unlink()
    changed = root/(target+'-next')
    changed.mkdir()
    def candidate(links):
        update = dict(doc,locals=dict(doc['locals'],links=links))
        (changed/'main.tf.json').write_text(json.dumps(update,indent=2)+'\n')
    next_args = ['node',tool,changed,*base[3:],'--previous',folder]
    links = doc['locals']['links']
    candidate(dict(links,billing='refunds'))
    run(*next_args,fail='removal or replacement')
    candidate(dict(stock='orders',returns='refunds'))
    run(*next_args,fail='removal or replacement')
    candidate(dict(links,archive='orders'))
    run(*next_args)
    main.write_bytes((changed/'main.tf.json').read_bytes())
    run(*base,'--check',fail='changed review')
    main.write_bytes(data)
    if args.providers or args.mirror:
        plans(folder,target)
        assert run(*base,'--check') == summary
    print(target, n, 'expanded resources, repeat, additive and rejection controls passed')


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    (root/'source').mkdir()
    shutil.copy(repo/'examples/cloud/infra.rs.wvl',root/'source/')
    for t in targets:
        exercise(root,t)
