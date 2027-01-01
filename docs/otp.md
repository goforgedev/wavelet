# OTP and Elixir acceptance

Run both checks from the repository root with the same Wavelet compiler.

```sh
bash tests/live/otp/check.sh /absolute/path/to/wvl
bash tests/live/phoenix/check.sh /absolute/path/to/wvl
```

The first check builds in a temporary directory with no Mix dependencies.
It uses Erlang (including erlc and epmd), Elixir, Mix and Node. The tested
versions were OTP 29, Elixir 1.20.4 and Node 26. The peer check starts
a private epmd process and two local BEAM nodes on loopback, with a
temporary home directory. The second check is the existing Phoenix
integration gate. It additionally needs rebar3, npm, Chrome and the
dependencies in the Phoenix fixture.

## Running a generated library in a release

The [OTP gate](../tests/live/otp/check.sh) generates three BEAM libraries
from the same [Wavelet inventory policy](../examples/live/inventory.rs.wvl).
It builds a production Mix release and invokes its bundled executable
with `eval`, starting the application and its supervision tree.

- The [Erlang server](../tests/live/otp/stock_service.erl) dispatches
  through the generated `stock:call/2`. Guards reject malformed requests
  and out-of-range counts before they advance state. A selective receive
  leaves both an unrelated reference and a malformed matching tag intact.
- The [Elixir consumer](../tests/live/otp/stock_check.ex) uses protocol
  implementations for tuples and maps. Its immutable map and lazy stream
  must agree, and the stream must stop before an unsupported element.
- Each supervisor strategy kills the middle of three linked children.
  The test checks link signals and monitored termination reasons, then
  verifies exactly which process identifiers changed and calls each live
  replacement. It covers one-for-one, rest-for-one and one-for-all.
- The running server is suspended while the [revised library](../tests/live/otp/reserve.rs.wvl)
  is loaded. Its answer for ten units with three held changes from seven to
  six, then back to seven after rollback. The server keeps its process
  identifier and request count through both code changes. A second release
  invocation must flag a same-signature mutation that returns five.
- A [separate BEAM peer](../tests/live/otp/peer.exs) runs the server.
  Disconnect must retire the old monitor with `noconnection`. The same
  server retains its count after reconnection. A fresh monitor observes
  normal shutdown and the original monitor cannot fire again.

## Recovery boundary

The [LiveView browser test](../tests/live/phoenix/browser.cjs) exercises
a VM exit during an inventory read, offline public previews, same-origin
reconnection, rejection of stale results and recovery after an asset
revision. Run it separately from the dependency-free release check.

Wavelet supplies the executable stock decisions. OTP and Elixir supply
the application, protocol dispatch, mailbox, distribution and supervision
semantics. The gate checks replacement of a generated module in a live
release, without exercising an entire release-handler upgrade, WAN
partitions or migration between incompatible wire types.
