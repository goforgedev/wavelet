# Content-addressed placement acceptance

Run the full test with a rebuilt compiler, OTP 29, Node 26 and a local
Podman image. The container leg uses `docker.io/library/node:26-bookworm-slim`
with `--pull=never`. Set `WVL_CONTAINER` or `WVL_NODE_IMAGE` to override
the engine or image. Without the opt-in the script runs only the BEAM leg.

```sh
WVL_PLACEMENT_CONTAINER=1 bash tests/targets/placement/check.sh /path/to/wvl
```

## Identity and authority

The [test build](../tests/targets/placement/check.sh) compiles two Wavelet
definitions and their [composition](../tests/targets/placement/checkout.rs.wvl)
as paired live bundles. It verifies each local manifest, then compiles the
Erlang exports with deterministic output. Renaming the private helper must
produce byte-identical definitions and closures. Changing its arithmetic
must change both the dependency and the graph identity.

The [BEAM receiver](../tools/targets/placement_store.erl) identifies
a definition by a SHA-256 digest of its versioned tuple of module, exact live
manifest and compiled BEAM bytes. A graph is the digest of a versioned ordered
list of definition IDs. It admits only preconfigured graphs. The logical names
`stable` and `retail` may initially alias one graph. Publication compares the
current pin, requires all verified dependencies and renames a local file.
An old pin cannot silently execute the newer policy. The test controller is
trusted to approve these particular builds, including the metadata. Hashes
provide integrity, with no claim of publisher authentication.

## Execution and replay

Four independent BEAM VMs receive code by private stdio. The
[controller](../tests/targets/placement/placement_test.erl) checks separate OS
processes and empty module lookups. It interrupts the sequence after one
dependency, after staging the replacement and after publication. Each peer
reopens the same temporary store. Retries identify missing objects and
recheck bytes before loading. Reordering unapproved stages, mismatched
dependency bytes, stale updates and corruption of a stored object must fail.
The retained alias keeps working. Remote results must match the independently
compiled transitive closure across both versions.

The [guest test](../tests/targets/placement/container.mjs) transfers the Wasm
artifacts over standard input to a read-only, unprivileged container without
networking or host mounts. After two verified objects, the guest emits a
checkpoint and exits. A fresh container rechecks the checkpoint, accepts the
remaining objects, and compares each composed result to its compiled closure.
Substituting the new implementation under the old digest must fail before an
answer. The guest uses the existing scalar calculation registry.

This is an acceptance harness for a two-stage pure Int pipeline. The explicit
deployment plan supplies the order. No general source dependency inference
or semantic equivalence is assumed. IDs depend on the compiler and target
representation. The VMs and containers run locally. The test covers replay
at operation boundaries, without simulating disk power loss, arbitrary
network partitions, or remote execution on a second physical machine.

## Reusing the receiver

Start `placement_store` as a `gen_server` on a dedicated VM with a
private existing directory. The initialization tuple contains that
directory, a map from definition IDs to module and manifest pairs, a
map from closure IDs to nonempty ordered stage lists, and a map from
each allowed name to its own map of permitted closure IDs. Only trusted
bootstrap code chooses these inputs. See the [peer setup](../tests/targets/placement/placement_test.erl)
for the message protocol and a three-stage example. The receiver handles
unary Int stages. A closure authorized for one name cannot be pinned under
another name without its own authorization. Each process with local VM
access is trusted. The store assumes exclusive ownership of its directory
and of the module names, and does not isolate arbitrary BEAM code.
