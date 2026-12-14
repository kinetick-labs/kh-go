# runtime/ohos/net

The HTTP/HTTPS transport and proxy foundation layer under HarmonyOS with no WebAssembly environment (Node 24.22.1 `--jitless`).

## Principles and Core Conventions

- **Bypass llhttp WASM**: The default client of Undici 7.30.1 built into Node 24.22.1 relies on llhttp WASM and is unavailable without JIT/WASM; `dispatcher.mjs` is compatible with both the built-in Undici 7 legacy and the locked external Undici 8.11.2 Dispatcher callback contract, delegating the underlying parsing to Node's built-in `node:http` / `node:https`; `fetch.mjs` preserves native `Request`/`Response`/`Headers`/`FormData` identities and web stream behavior, with no new npm dependencies.
- **Platform gating**: `preload.mjs` / `dsh-preload.mjs` and `runtime/patches/ohos-network-transport.diff` take effect only when the real `process.platform === 'openharmony'` or the test preload explicitly sets `Symbol.for('dsh.go.ohos.sim') === true`; they do not read the legacy `DSH_GO_OHOS_SIM` environment variable and do not change Android behavior.
- **Startup prerequisite order**: The product host first waits, via `runtime/ohos/preload.mjs`, for `net/dsh-preload.mjs` to resolve and pin Undici 8.11.2 and establish a secure global dispatcher base; if external Undici is loaded first, it reports `ERR_OHOS_NET_BOOTSTRAP_ORDER`; when the prerequisite is missing, KH Go proxy installation reports `ERR_OHOS_NET_BOOTSTRAP_REQUIRED`. When the global proxy is uninstalled, the previous custom/prior dispatcher is restored exactly.
- **Proxy and direct-connection boundaries**:
  - By default, the environment proxy is adopted only when `NODE_USE_ENV_PROXY === '1'`; when unset or `0`, an empty `proxyEnv` is passed explicitly.
  - Loopback targets always use a separate direct-connection pool (preserving the existing `lookup`/CA/dual-stack options); `close()` / `destroy()` synchronously close both the normal pool and the direct-connection pool.
  - `dsh-web-fetch-http` preserves the existing public IP / NAT64 / same-origin redirect validation and passes in the verified `lookup`; `dsh-http-proxy` preserves `proxyForUrl`/`no_proxy` and nested restore logic, and installs direct transport even when no proxy is set, to support native `WebSocket`.
  - An explicit Undici Agent passed in by a custom X.509 SDK is preserved as-is and is not overridden by the default dispatcher.
- **Timeout and request-header semantics**: Defaults are 10s for connection, 300s for response headers, and 300s for no body progress (the timer pauses during backpressure and restarts after resume); request headers are copied independently and normalized to lowercase, rejecting invalid/duplicate `Content-Length`; only an explicit abort sets the controller's `aborted/reason`, while transport errors are handed to `onResponseError` to preserve `RetryAgent` retry semantics; after the policy is disabled, `dispatch` returns `false` and asynchronously notifies the handler once.
- **Query parameters**: Undici's `query` serialization is used, preserving duplicate keys for arrays and string encoding; when the path already contains `?` / `#`, passing `query` at the same time is rejected rather than silently dropping one set of parameters.

## Known Native Spec Gaps

1. **FormData across 307/308 redirects**: Unpatched official Node 24.22.1 recomputes the boundary, causing a mismatch with the first-hop `Content-Type`; the HarmonyOS-specific `libnode.so` build fixes this via `runtime/ohos/node/patch-undici.mjs` (see `runtime/ohos/node/BUILD.md`).
2. **Falsy abort reason in body phase**: Native Fetch in Node 24.22.1 replaces a `null`/`0`/`false` reason during body reading with `AbortError`.

## Test Commands

```sh
# Core transport tests (requires Node 24.22.1 and OpenSSL)
NODE=/path/to/node-v24.22.1/bin/node bash runtime/ohos/net/test.sh

# Strict O0 simulation mode
NODE=/path/to/node-v24.22.1/bin/node \
OHOS_SIM_PRELOAD="$PWD/runtime/ohos/sim/preload.mjs" \
DSH_GO_OHOS_SIM_PLATFORM=openharmony \
bash runtime/ohos/net/test.sh
```
