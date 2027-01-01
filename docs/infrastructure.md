# Infrastructure without an application

Use the compiler built from this checkout. The public beta.13 CLI predates
`up`. You need Node 26 and a trusted infrastructure definition. You can
provision the local messaging service before writing any application.

From the repository root, set `BETA12` to the absolute path to the
published beta.12 compiler. Build the development CLI once.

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
Use one `infra.FORM.wvl` in any of the seven syntaxes. Its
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
are rejected. This local profile has no client authentication.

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
Queues disappear on shutdown. A restart creates an empty topology.
There is no transaction across worker crashes, persistence, lease,
redelivery or cloud delivery guarantee.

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
