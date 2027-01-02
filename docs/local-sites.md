# A local site written in Wavelet

[Explore](../lessons/explore/server.rs.wvl) uses
[HttpServer](../stdlib/node/http_server.rs.wvl) for HTTP requests and
[LocalBrowser](browser-launch.md) for one optional launch.
[Routes](../lessons/explore/routes.rs.wvl) are pure and can be tested
without a socket. Use a compiler rebuilt from this source checkout.

```sh
export WVL_STDLIB="$PWD/stdlib"
export WVL=/absolute/path/to/rebuilt/wvl
python3 -B tests/node/site/check.py "$WVL"
python3 -B tests/explore/package.py "$WVL"
```

## Request and response

A handler receives a request and a one-use reply. It must return a
response on each path. The library distinguishes GET, HEAD and other
methods. Send a literal body with `plain`, a named byte source with
`asset`, a 405 with `refuse` or a 503 with `cancel`. Choose a MIME
constructor for each asset. HEAD returns the same headers without opening
a stream. A missing grant or mismatched response identity fails closed.

A local application lists its packaged resources at startup. The
[adapter](../stdlib/node/site.mjs) accepts regular byte buffers or a
synchronous factory for a fresh readable stream. The factory receives an
AbortSignal. Node's pipeline applies backpressure, propagates stream
failures and aborts work when the client disconnects. The package runner
resolves the file grants once beneath the app directory. A URL path is
never opened as a filename.

## Ownership boundary

[HttpLifetime](../stdlib/node/http_lifetime.rs.wvl) uses different one-use
owners for a listener, each accepted socket and each outgoing stream.
The platform registers the actual handles and checks the release identity.
An interrupted stream returns the negative key. Normal completion returns
the positive key. Closing stops acceptance, aborts outstanding pipelines
and destroys remaining sockets. The Node adapter is trusted to link
runtime events to these operations. The type checker covers Wavelet
programs. It cannot prove that arbitrary JavaScript releases its resources.

The [negative checks](../tests/node/site/check.py) exercise duplicate
reply, duplicate close, dropped stream, cross-kind release and the wrong
media type. [Live tests](../tests/node/site/live.mjs) deliberately pause
a reader, disconnect, interrupt another stream, check cleanup and reuse
the same port. This profile serves loopback applications with no request
body API, authentication or TLS.
