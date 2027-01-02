# Open a local site from Wavelet

A site can offer an opt-in browser launch after its HTTP server starts.
[LocalBrowser](../stdlib/node/launch.rs.wvl) exposes a Wavelet effect
called `BrowserLaunch`. The operator grants it for one synchronous
callback on a listening Node HTTP server bound to `127.0.0.1`. Importing
the package, starting the server and printing its address have no launch
side effects.

## Build a startup hook

In the source tree, compile the [example](../tests/node/launch/call.rs.wvl)
with the typed declarations and wrapper. Copy the platform adapter beside
the generated code. This needs a compiler that recognizes `BrowserLaunch`.

```sh
out=$(mktemp -d)
mkdir -p "$out/node_modules/wavelet-node"
cp stdlib/node/launch.mjs "$out/node_modules/wavelet-node/"
wvl web Startup stdlib/node/launch_host.rs.wvl stdlib/node/launch.rs.wvl \
    tests/node/launch/call.rs.wvl -o "$out/startup.mjs"
```

The Wavelet hook can open the supplied URL or add a path and query.

```rust
fn launch(url: Text) -> Text needs { BrowserLaunch }
{
    openLocal(url)
}
```

Call the hook from the Node host after the listener is ready. Both
modules must resolve the same instance of `wavelet-node/launch.mjs`.
Here `server` is the site's HTTP server and `openRequested` is true
only on an explicit request.

```js
import {withBrowserLaunch} from 'wavelet-node/launch.mjs'
import {launch} from './startup.mjs'

server.listen(0, '127.0.0.1', () => {
  const result = withBrowserLaunch(server, openRequested, url => {
    console.log(url)
    return launch(url)
  })
  console.log(result)
})
```

## Contract

The [adapter](../stdlib/node/launch.mjs) reads the actual listener
address and port. It refuses to grant on an unbound or non-loopback
listener. It checks the address again before launch. A request must use
`http://127.0.0.1:PORT` exactly, optionally followed by a slash and a
path, query or fragment. Credentials, raw spaces, ASCII controls,
backslashes and URLs over 4,096 UTF-16 code units are refused. The site
operator controls any subsequent redirects.

Use `withLaunch` for a typed `LaunchResult`. Its handler must consume
the one-use `LaunchOwner` with `openOnce` or `cancelLaunch` on every path.
A refused URL consumes the grant. Nested grants fail. Returning from
the callback revokes any outstanding authority, even on an exception.
The host and any external code it imports are trusted.

| Result from `openLocal` | Meaning |
| --- | --- |
| `opened` | The launcher exited successfully. Page load is unconfirmed. |
| `disabled` | No opt-in, disabled launcher, or cancellation via an empty URL. |
| `denied` | No active grant, repeated use, invalid URL or lost listener. |
| `unavailable` | Missing, relative or inaccessible executable. |
| `failed` | Other spawn failure, nonzero exit or five-second timeout. |

The default opener is `/usr/bin/open` on macOS and `/usr/bin/xdg-open`
on Linux. Other systems require an explicit launcher. Set `WVL_BROWSER`
to an absolute executable path, or to an empty string or `none` to
disable. The adapter invokes the executable directly with one argument
and no shell. Choose a launcher that returns promptly. During the call
the Node event loop pauses for at most the launcher timeout.

Run the [gate](../tests/node/launch/check.py) with a controlled launcher.
No desktop browser is opened. The check also compiles negative cases
for undeclared effects, ownership mistakes and invalid host declarations.

```sh
python3 -B tests/node/launch/check.py "$(command -v wvl)"
```
