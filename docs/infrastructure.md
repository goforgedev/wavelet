# Infrastructure without an application

Install Wavelet beta.14 or later with Node 26. The local broker runs
independently of your application. Run only trusted infrastructure
definitions. To try the packaged example in a disposable directory, run

```sh
demo=$(mktemp -d)
cd "$demo"
npm install --ignore-scripts --no-audit --no-fund @goforgedev/wavelet@0.25.0-beta.14
cp -R node_modules/@goforgedev/wavelet/source/examples/cloud .
export PATH="$PWD/node_modules/.bin:$PATH"
cd cloud
wvl up --local
```

To build from the repository instead, set `BETA12` to the absolute path
of the published beta.12 compiler and run from the repository root.

```sh
out=$(mktemp -d)
export WVL_STDLIB="$PWD/stdlib"
bash tools/convert/from-beta12.sh "$BETA12" "$out/wvl"
export PATH="$out:$PATH"
cd examples/cloud
wvl up --local
```

The command stays in the foreground. Its first line is JSON containing
the loopback `url`, stack name, topics, subscription links and worker PIDs.
Copy the URL into `BASE` in another shell. For a known URL, use
`wvl up --local --port 7400` and set `BASE=http://127.0.0.1:7400`.

```sh
curl --fail "$BASE/health"
curl --fail -H 'Content-Type: application/octet-stream' \
  --data-binary 'order-172' "$BASE/topics/orders"
curl --fail -H 'Content-Type: application/octet-stream' \
  --data-binary '' "$BASE/subscriptions/billing"
curl --fail -H 'Content-Type: application/octet-stream' \
  --data-binary '' "$BASE/subscriptions/stock"
```

Both subscribers receive the same bytes. Use any HTTP client.
[Python integration tests](../tests/cloud/check.py) exercise the running
service without linking a Wavelet library or deploying an application.
Ctrl-C stops the broker and its workers. `--env local` is equivalent to
`--local`. Use `wvl up --local --check` for the topology alone.

## Use an independently built application

Keep the stack running. In a second terminal in `examples/cloud`, set
`BASE` to its printed URL. The [Go shop](../examples/cloud/go/shop.go)
uses only the Go standard library. Build once and run separate processes.

```sh
export BASE=http://127.0.0.1:7400  # if started with --port 7400
bin=$(mktemp -d)
go build -o "$bin/shop" go/shop.go
"$bin/shop" order order-172
"$bin/shop" billing
"$bin/shop" stock
```

The publisher prints `Published order-172` after the broker accepts the
message. `orders ID` also publishes. `orders` alone explains the topic
without consuming any messages. The broker keeps no order history.

Each consumer prints `order-172` once on an initially empty stack. Starting
the consumer again reports an empty queue. You can stop and replace the
clients without stopping the broker. The example speaks the local HTTP
protocol. Cloud clients need their provider's messaging API.

## Define the infrastructure

The [example](../examples/cloud/infra.rs.wvl) is the only project file.
Use one `infra.FORM.wvl`. The [development compiler](dialects.md) also
accepts `infra.wvl` and `infra.java.wvl`. Its
`Infrastructure.stack` function returns a `Cloud.Topology`. The
[Wavelet library](../stdlib/cloud/stack.rs.wvl) validates declarations
and subscription edges before the CLI opens a port or writes output.
The generated entry requires a pure function. As with project manifests,
run only trusted code. Preflight runs through the compiler in a temporary
directory. This is not a security sandbox.

```rust
fn stack() -> Topology
{
    let orders = Topic("orders");
    let store = addTopic(emptyStack("shop"), orders);
    subscribe(store, orders, "billing")
}
```

Names start with a lowercase ASCII letter, followed by lowercase letters
or digits, up to 20 characters total. Stack names have at least three
characters and cannot start with `goog`. A stack declares 1 to 16 topics
and 1 to 16 subscriptions. Each kind has unique names. Every referenced
topic must exist. A directory argument selects a different project.
Normal runs format the definition. Check mode uses a private copy.

## Local delivery contract

The broker binds to 127.0.0.1. Each subscription is a separate Node
process with a 64-message in-memory FIFO. Use the printed numeric host.
Access is intended for trusted local processes. Browser-origin requests
are rejected. The default profile trusts local clients. Use the optional grants below
to restrict operations.

| Request | Result |
| --- | --- |
| GET /health | 200 while the broker is serving |
| POST /topics/NAME | 202 after all subscribers enqueue the payload |
| POST /subscriptions/NAME with an empty body | 200 and the oldest payload, or 204 if empty |
| Unknown resource or topic without subscribers | 404 or 409 respectively |
| Oversized body or wrong POST media type | 413 above 65,536 bytes or 415 without application/octet-stream |
| Subscription at capacity | 429 before enqueueing to any subscriber |

Reads remove messages immediately. A dropped connection can lose a
message. If a worker dies the broker shuts down and exits nonzero.
By default queues disappear on shutdown. With `--state`, committed pending
messages survive a restart. Neither mode provides a lease, acknowledged
consumption, automatic redelivery or a cloud delivery guarantee.

## Keep pending messages across local restarts

From the example directory, choose a new, private state directory on a
local disk. Reuse exactly that directory when restarting the same stack.

```sh
wvl up --local --port 7400 --state "$HOME/.wavelet-shop"
```

In a second terminal, try publishing twice with the same key.

```sh
export BASE=http://127.0.0.1:7400
curl -i -H 'Content-Type: application/octet-stream' \
  -H 'Idempotency-Key: demo-172' --data-binary 'order-172' \
  "$BASE/topics/orders"
```

Restart the broker before reading the subscriptions. Each has one copy.
A matching retry gets 202 without a new delivery. Reusing that key with
different bytes gets 409. Keys contain 1 to 128 ASCII letters, digits,
dots, underscores or hyphens. The last 4,096 successful keyed publishes
across the stack are retained, keyed by topic and ID. After eviction a
retry can deliver again. Other publishes have no duplicate suppression.
The default volatile mode refuses idempotency keys.

The [storage adapter](../tools/host/cloud/state.cjs) holds an exclusive
SQLite database in the state directory. One transaction records all
destinations and the optional request digest. Each worker receives its
committed pending rows in order on startup. A read removes the oldest row
before sending the response. Client disconnection can still lose that
message. A second broker or an unreviewed change to the saved topology fails startup.
State contains plaintext payloads. Protect the directory, keep it outside
source control and use a separate new grant directory on restart.

[The recovery test](../tests/cloud/state.py) interrupts the broker, tries
20 concurrent retries and injects a failure on the second subscriber to
check rollback. Run it with `python3 -B tests/cloud/state.py "$WVL"`.

## Review a local change

From `examples/cloud`, choose a new directory for each environment. The
local environment identity is the state path. The following commands
write a plan, show the proposed resources and start the broker.

```sh
work=$(mktemp -d)
wvl up --local --state "$work/staging" --plan "$work/create.json"
cat "$work/create.json"
wvl up --local --state "$work/staging" --apply "$work/create.json"
```

Stop the broker before planning the next change. For example, add another
subscription to `orders`. Keep existing names and their topic bindings.
Use a new plan file and the same state path. Review the `before` and
`after` fields. The plan also records the requested port (zero selects
an ephemeral port), grant directory and lifetime. Repeat any such flags
on apply. Applying the last successful plan again restarts the broker
without duplicating deliveries. New subscriptions start empty. Existing
queues and retry records survive the change.

Preview compiles the topology from a copy and leaves the source and
database untouched. Apply recomputes the topology, compares the plan
and rechecks the prior state under the exclusive lock. It refuses
deletions, redirections, stack renames and stale plans. It commits
changes to an existing stack and the plan receipt together after worker,
port and grant setup. An interrupted first creation may require a fresh
preview. Keep the source, plan and state in trusted directories. This
comparison detects drift. It does not authenticate the reviewer.

The [lifecycle tests](../tests/cloud/review.py) include port conflicts,
a forced failure between topology update and receipt, repeated startup
and delivery across a change. The local CLI has no delete operation.
The plan format is local only. Cloud targets still export OpenTofu.

## Export a cloud project

From the same example directory, choose a new output directory per
environment. These commands need no cloud credentials or OpenTofu install.

```sh
wvl up --env aws   --emit out-aws
wvl up --env gcp   --emit out-gcp
wvl up --env azure --emit out-azure
```

Each output is an independent [OpenTofu JSON configuration](https://opentofu.org/docs/language/syntax/json/)
named `main.tf.json`. Existing destinations are refused. The logical names
are keys in the `topics` and `subscriptions` outputs. The provider files
contain no credentials or app images. Use provider-native SDKs with
separately granted identities. Cloud endpoints do not implement the
local HTTP transport.

| Environment | Configuration | Input variables for a later plan |
| --- | --- | --- |
| AWS | [SNS, SQS and a per-queue source-topic policy](../tools/host/cloud/aws.tf.json) | region |
| GCP | [Pub/Sub topics and pull subscriptions](../tools/host/cloud/gcp.tf.json) | project_id |
| Azure | [Resource group, Standard Service Bus namespace, topics and subscriptions](../tools/host/cloud/azure.tf.json) | subscription_id, region, namespace |

For example, inspect the files and check the AWS schema locally.

```sh
tofu -chdir=out-aws init -backend=false
tofu -chdir=out-aws validate
```

Provider installation downloads the pinned plugins. Keep the lock file.
[Validation](https://opentofu.org/docs/cli/commands/validate/) checks
configuration structure and provider schemas. It does not check cloud
quotas, names in use, actual permissions, costs or delivery. No live
provisioning, application deployment or automatic destruction occurs.
Cloud `up` requires `--emit DIR` (also `-o DIR`) or `--check`.

## Required for 1.0

[Wing's preflight and inflight model](https://github.com/winglang/wing/blob/bedcb175ec26bff18ce80ce3f11221bd6f6da43f/docs/docs/02-concepts/01-preflight-and-inflight.md)
motivates separating resource descriptions from runtime rights. The
current portable subset is messaging. Runtime capability lifting, managed
compute, networks, storage and general cloud primitives are pending.
The [release graph](roadmap/frontier.json) requires every environment to
pass a separate lifecycle test. A successful export cannot close it.

1. Provision the substrate with no app image. Emit versioned connection
   metadata and scoped identity references, without embedding secrets.
2. Attach a separately built workload in another language. Verify ECS
   and EC2 on AWS, Cloud Run, Compute Engine and GKE on GCP, and AKS on
   Azure. Exercise authorized access and denied operations.
3. Replace the workload without replacing shared infrastructure. Compare
   a reviewed offline configuration with direct deployment under a named
   environment. Account for locks, drift, retries, service interruption,
   rollback, billing limits and scoped teardown.
4. Reproduce the checks on clean machines using the published CLI.

## Replace a workload without restarting the broker

The development CLI publishes an OpenAPI 3.1 document at `GET /bindings`.
It contains the active loopback URL, concrete operation paths, source
topic for each subscription, media types and any required grant names.
Worker identifiers and authorization values are absent. The document is
available to local clients even when the operations require grants.

The existing unversioned paths and `/v1` use the original binary format.
Publish to `/v2/topics/NAME` using `application/json` and a JSON string
containing canonical padded base64. Compact encoding is required. The
decoded limit is still 65,536 bytes. A receive posts an empty body to
`/v2/subscriptions/NAME` and returns a JSON string or a 204 when empty.
Both formats share the same queues. Clients can upgrade one at a time.

For example, in `examples/cloud` use a fresh local instance. Choose a
private parent directory outside the application and source tree.

```sh
private=$(mktemp -d)
echo "$private"
wvl up --local --port 7400 --grants "$private/grants"
```

In the client terminal set `private` to the printed directory. The
[Node client](../examples/cloud/node/orders.mjs) reads one permission
from standard input. Its versioned endpoint comes from the live schema.

```sh
export BASE=http://127.0.0.1:7400
curl -fsS "$BASE/bindings"
node node/orders.mjs order order-173 < "$private/grants/topics-orders"
node node/orders.mjs billing < "$private/grants/subscriptions-billing"
node node/orders.mjs stock < "$private/grants/subscriptions-stock"
```

Every data operation on this instance, including the legacy route, now
requires the matching bearer value. The original Go client will receive
403. A billing grant cannot read stock. Only distribute the required file
to each workload. Grant names can be shared, their contents must remain
private. The broker refuses preexisting grant directories. On orderly
shutdown it removes the issued files. Abrupt process loss can leave files
behind. A new broker generates unrelated grants even for the same names.

The directory and host account are trusted. Other programs with access
to the full directory have all rights. This is a local development mode
with no TLS or per-user login. The optional grants do not provision cloud
IAM or implement statically checked application bindings.

Run the independent [protocol tests](../tests/cloud/bindings.py) and
[container replacement tests](../tests/cloud/placement.py) with a rebuilt
compiler. The latter uses Podman, Go and a cached native Node 26 image.
It builds a broker, a Go binary on scratch and a Node consumer. The broker
has a private loopback network. Each invocation runs in its own container
sharing only that network, without a host port. It verifies the original
worker PIDs through application replacement. It removes the test images
and broker when finished.

```sh
podman pull docker.io/library/node:26-bookworm-slim
python3 -B tests/cloud/bindings.py "$WVL"
python3 -B tests/cloud/placement.py "$WVL"
```

Add `--schema` to the bindings test with `openapi-spec-validator` installed
for independent validation of the discovery document.

### Expiration and rotation

For short-lived local credentials, add `--grant-ttl 300` when creating a
grant directory. Acceptable durations are 1 to 86,400 seconds. Without
the option, grants last until shutdown or rotation. To rotate an existing
grant set, send SIGHUP to the broker process, not its subscriber workers.
Rotation preserves messages. Clients must read their newly issued grant.
The broker checks the route permission before and after body upload.
An operation already admitted to a worker can finish after rotation.

The broker replaces each grant file with a complete new value. Only
the broker should write to this directory. A rotation failure terminates
the broker, which loses the volatile queues. Check local separation with
`python3 -B tests/cloud/phases.py "$WVL"`. It runs two brokers with the
same declaration and tries to reuse every grant across both stacks.

### Review workload permissions before granting access

The provider exports include two additional outputs, `publish_permissions`
and `receive_permissions`, keyed by the application's logical names.
They describe individual rights for the resources created by the plan.
No identity is created and no workload receives these rights automatically.

- AWS emits a separate JSON policy per resource. Publishing uses
  [SNS Publish](https://docs.aws.amazon.com/sns/latest/dg/sns-access-policy-use-cases.html)
  on the exact topic ARN. Consuming uses
  [SQS ReceiveMessage and DeleteMessage](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-api-permissions-reference.html)
  on the queue ARN. Other features such as changing visibility would
  require additional review.
- [Google Pub/Sub](https://cloud.google.com/pubsub/docs/access-control)
  exports a publisher role for one topic or subscriber role for one
  subscription, each paired with its resource ID.
- [Azure Service Bus](https://learn.microsoft.com/en-us/azure/service-bus-messaging/authenticate-application)
  exports a [data sender or receiver role](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/integration)
  with the respective topic or subscription resource ID.

Review the chosen principal's existing rights and provider prerequisites
separately. Real provider authorization, identity propagation and denial
checks are still required on each deployment.

## Scope a provider export before initialization

From a Wavelet source checkout, point `WVL` at the matching CLI.
Use a fresh directory for each export. The review command consumes the
existing `wvl up` output and reads the matching provider template in this
checkout. These commands prepare and recheck a configuration locally.

```sh
out=$(mktemp -d)
"$WVL" up --env aws examples/cloud --emit "$out/aws"
node tools/cloud-scope.mjs "$out/aws" --target aws --environment staging \
  --account 123456789012 --region us-east-1 --max-resources 11
node tools/cloud-scope.mjs "$out/aws" --target aws --environment staging \
  --account 123456789012 --region us-east-1 --max-resources 11 --check
```

Use your own destination identifiers. The defaults of each reviewed
configuration are fixed to those identifiers. Use lowercase environment
names beginning with a letter, with optional digits.

| Target | Destination settings | Example stack resource count |
| --- | --- | --- |
| `aws` | Twelve-digit `--account` and `--region`. The AWS provider receives a single allowed account ID. | 11 |
| `gcp` | Google project ID as `--account`. | 5 |
| `azure` | Lowercase subscription UUID as `--account`, location such as `--region eastus` and a `--namespace` base. The environment suffix becomes part of the Service Bus namespace. | 7 |

The [review tool](../tools/cloud-scope.mjs) preserves `main.tf.json` and
adds `scope_override.tf.json` and `scope.tf.json`. Physical names use an
environment suffix on the stack prefix. Local state and workspace paths
include target, account, stack and environment. Each declared resource
receives `prevent_destroy`. Output preconditions reject conflicting
variable values and changed links or topics. The optional
`--max-resources` bounds the expanded resource count, including per-queue
policies. It does not estimate usage or price.

Repeat the command to verify a match. `--check` refuses missing review
files. Add `--previous PATH` to compare another reviewed export of the same
destination and refuse stack replacement, removed topics or subscriptions
and redirected subscriptions. This compares declarations only. It does
not move state, inspect live resources or authenticate review. Use trusted
directories, keep both files with the configuration, and discard incomplete
exports after interruption. Removing configuration can also remove
destruction guards. Separate directories do not share a state lock.

Run the [scoped export tests](../tests/cloud/scope.py) with
`python3 -B tests/cloud/scope.py "$WVL"`. Add `--providers` for OpenTofu
schema validation and two mock-provider plans per target. Alternatively
pass `--mirror PATH` for a trusted local provider mirror. The mock tests
use OpenTofu 1.13.1 with the export's pinned provider schemas. They do
not contact cloud accounts or run apply. Real credentials, remote locks,
state migration, billing limits, drift, rollback and teardown remain
separate qualification work.
