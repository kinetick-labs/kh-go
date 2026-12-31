# Gateway blind relay (`dsh-go-relay/1`)

When a phone and computer are on different LANs, the relay introduces them and blindly forwards encrypted byte streams. The relay does not participate in pairing, does not hold device identity keys, and cannot see plaintext: the end-to-end `Noise_IK_25519_ChaChaPoly_SHA256` handshake, session tokens, and application flows (see [Desktop](desktop.md)) are carried in binary WebSocket frames.

Implementations live in `services/gateway-relay/`:

- **Node 22 / Docker (self-hosted)**: `services/gateway-relay/`, pure Node 22 ESM with zero third-party dependencies, can run offline and be packaged as a `node:22-alpine` image.
- **Cloudflare Workers + Durable Objects (serverless free tier)**: `services/gateway-relay/cloudflare/`, zero-dependency pure ESM using Web Crypto and the WebSocket Hibernation API, sharing the `dsh-go-relay/1` protocol byte-for-byte with the Node implementation.

## Identifiers and routes

- **`keyHash`**: `base64urlNoPad(SHA256(hostPublicKey32Bytes))`, exactly 43 URL-safe characters (`^[A-Za-z0-9_-]{43}$`). The relay indexes online hosts by `keyHash` and does not persist public keys or a device table.
- **`BASE_PATH`**: optional subpath prefix (default `/`). When a reverse proxy is mounted at a subpath (for example `/relay`), all endpoints are located under `<base>`.

| Method | Path | Purpose |
|---|---|---|
| `GET` | `<base>/healthz` | Health check, returns `200` + `{"ok":true,"protocol":"dsh-go-relay/1"}` (`cache-control: no-store`) |
| `WS` | `<base>/v1/host?id=<keyHash>` | Host control long-lived connection: registration, heartbeat, and incoming-call notifications |
| `WS` | `<base>/v1/dial?id=<keyHash>` | Dialer data connection: initiates a call and waits for the host to attach |
| `WS` | `<base>/v1/attach?id=<keyHash>` | Host data connection: pairs with the dialer using a one-time ticket |

## Wire protocol

Text control frames are UTF-8 JSON objects; during data pass-through only binary frames (`opcode 0x02`) are allowed.

### 1. Host registration (`/v1/host?id=<keyHash>`)

An X25519 ephemeral challenge-response proves that the caller holds the private key corresponding to `publicKey`, preventing a third party from impersonating an online host:

1. **Host → relay**:
   `{"type":"register","v":1,"publicKey":"<32B base64url>","auth?":"<optional token>"}`
   - The relay checks `v === 1`, that `publicKey` decodes to exactly 32 bytes (and matches `?id` when supplied), and, if `RELAY_TOKEN` is configured, validates `auth` in constant time. Any mismatch returns `{"type":"error","code":"unauthorized","message":"..."}` and closes with `4001`.
2. **Relay → host**:
   The relay generates a random 32-byte `nonce` and a one-time X25519 key pair, performs X25519 negotiation with the host public key, rejects an all-zero (low-order point) result, and sends:
   `{"type":"challenge","nonce":"<32B base64url>","serverPublicKey":"<32B base64url>"}`
3. **Host → relay**:
   The host computes `shared = X25519(hostPriv, serverPub)` (rejecting all-zero) and
   `proof = base64urlNoPad(HMAC-SHA256(shared, "dsh-go-relay/1:register:" + nonce + ":" + publicKey))`, then sends:
   `{"type":"prove","proof":"<32B base64url>"}`
4. **Relay → host**:
   - Validates `proof` in constant time; failure returns `{"type":"error","code":"auth-failed","message":"..."}` and closes with `4001`.
   - On success, registers the online control connection for that `keyHash`: if an old connection exists, switches the mapping and then closes the old connection with `4003` (`replaced`); then replies `{"type":"registered","v":1,"heartbeatMs":25000,"iceServers?":[...]}` (`iceServers` is included only when STUN/TURN is configured on the server).
5. **Heartbeat**:
   The relay sends `{"type":"ping","t":<ms>}` every `heartbeatMs`; the host replies `{"type":"pong","t":<ms>}` (when the host actively sends `ping`, the relay also replies `pong`). After two consecutive missed periods without a response, the relay closes the connection (`4008`) and immediately returns a timeout to the dialer waiting for that host to attach.

### 2. Dial and attach (`/v1/dial` + `/v1/attach`)

1. **Dialer → relay** (`/v1/dial?id=<keyHash>`):
   `{"type":"dial","v":1,"target":"<keyHash>","auth?":"<optional token>"}`
   - Validates `RELAY_TOKEN` (mismatch returns `unauthorized` / `4001`) and `target` format (must match `?id` when supplied).
   - Host offline: returns `{"type":"error","code":"host-offline","message":"host is offline"}` and closes with `4004`.
   - Pending + active stream quota exceeded (default `64` per host, `1024` globally): returns `{"type":"error","code":"busy","message":"host is busy"}` and closes with `4029`.
   - Online and within quota: generates a random `streamId` (16B base64url) and one-time `ticket` (32B base64url, TTL 20 seconds), and sends `{"type":"incoming","streamId":"...","ticket":"..."}` over the host control connection.
   - If the host does not attach within 20 seconds, or the host control connection disconnects, the relay returns `{"type":"error","code":"timeout","message":"host did not answer"}` to the dialer and closes with `4008`.
2. **Host → relay** (`/v1/attach?id=<keyHash>`):
   `{"type":"attach","v":1,"streamId":"...","ticket":"..."}`
   - This endpoint does not repeat `RELAY_TOKEN` validation; authentication uses a one-time 256-bit `ticket`.
   - Verifies that `{keyHash, streamId, ticket}` matches and has not expired, then **immediately deletes the ticket** (replay is rejected). Invalid ticket returns `{"type":"error","code":"invalid-ticket","message":"..."}` and closes with `4001`.
   - On success, pairs `{dialerWs, hostDataWs}` and sends `{"type":"ready","streamId":"...","iceServers?":[...]}` to both ends (if STUN/TURN is configured, `iceServers` is freshly issued for each pairing using the current time; when not configured, the field is omitted for full backward compatibility).

### 3. Optional ICE / STUN / TURN credential delivery

The relay can provide `iceServers` needed for WebRTC P2P hole punching through optional configuration, and **never exposes static keys**:

- **Configuration**:
  - `STUN_URLS`: comma-separated STUN URLs (only `^stuns?:` schemes accepted).
  - `TURN_URLS`: comma-separated TURN URLs (only `^turns?:` schemes accepted).
  - `TURN_SECRET`: coturn REST authentication (`use-auth-secret`) static key, stored only in server environment variables or Cloudflare Worker Secrets, **never sent to clients and never written to logs**.
  - `TURN_TTL_SEC`: ephemeral credential lifetime (positive integer seconds, default `3600`, clamped to `60..86400`).
- **Credential generation (coturn standard format)**:
  - When `STUN_URLS` is configured, append `{ "urls": [...] }`.
  - When both `TURN_URLS` and `TURN_SECRET` are configured, issue credentials per stream:
    - `expiry = floor(nowMs / 1000) + ttlSec`
    - `username = "${expiry}:${safeSubject}"` (`safeSubject` takes the first 12 safe characters of `keyHash`)
    - `credential = base64(HMAC-SHA1(TURN_SECRET, username))` (standard RFC 4648 Base64)
    - append `{ "urls": [...], "username": "...", "credential": "..." }`.
  - When neither is validly configured, return an empty array and **completely omit the `iceServers` field** from the wire protocol.
- **Delivery locations**:
  - `registered` frame (when host registration completes) and `ready` frame (when each tunnel pairing completes, sent to both the Host attach WS and Dialer WS, freshly issued per stream).

### 4. Binary pass-through and backpressure

After receiving `ready`, both data WebSockets enter blind pass-through mode:

- Forward only binary frames (`opcode 0x02`) unchanged; do not parse payload contents. If a text frame is received, close the sender with `1003` and the peer with `1000`.
- Maximum frame size **128 KiB** (`131072` bytes, enough for complete Noise frames and flow-control fragments); oversized frames close the sender with `1009` and the peer with `1000`.
- Backpressure threshold **2 MiB**: if the peer socket write buffer has `writableLength > 2 MiB`, close the slow end with `4009` and the peer with `1000`, preventing slow connections from exhausting relay memory.
- When either side closes, the relay immediately closes the other side with `1000` and reclaims the stream quota.

### 5. Errors and close codes

| Close code | Error `code` | Meaning |
|---|---|---|
| `1000` | — | Normal closure / peer closed |
| `1001` | — | Relay graceful shutdown |
| `1003` | — | Non-binary frame received after entering pass-through |
| `1009` | — | Single frame exceeds 128 KiB |
| `4000` | `bad-request` | Invalid JSON, protocol field, or state order |
| `4001` | `unauthorized` / `auth-failed` / `invalid-ticket` | Token, challenge signature, or one-time ticket validation failed |
| `4003` | — | A new control connection for the same host replaced the old connection (`replaced`) |
| `4004` | `host-offline` | Target host is offline |
| `4008` | `timeout` | Handshake, heartbeat, or host attach timed out |
| `4009` | — | Peer read too slow, triggering 2 MiB backpressure disconnect |
| `4029` | `busy` | Per-host or global concurrent stream limit exceeded |

## Deployment

### Node 22 / Docker (self-hosted)

Run `services/gateway-relay/` directly or deploy it in a container:

```bash
cd services/gateway-relay
RELAY_TOKEN=<random secret> BASE_PATH=/relay PORT=8787 node bin/dsh-go-relay.js
# or:
RELAY_TOKEN=<random secret> docker compose up -d
```

Environment variables: `HOST` (default `0.0.0.0`), `PORT` (default `8787`), `BASE_PATH` (default `/`), `RELAY_TOKEN` (optional), `HEARTBEAT_MS` (default `25000`), `MAX_STREAMS_PER_HOST` (default `64`), `MAX_TOTAL_STREAMS` (default `1024`), `STUN_URLS` (optional), `TURN_URLS` (optional), `TURN_SECRET` (optional), `TURN_TTL_SEC` (default `3600`, clamped to `60..86400`).

Public deployments must terminate TLS behind a reverse proxy (Nginx / Caddy / Cloudflare Tunnel) and expose only `wss://`: enable WebSocket `Upgrade` pass-through, disable `proxy_buffering`, and increase read/write idle timeouts to several times `heartbeatMs`.

### Cloudflare Workers + Durable Objects (free-plan deployment)

`services/gateway-relay/cloudflare/` provides a complete zero-dependency implementation that can be deployed directly to the Cloudflare Workers Free plan (see [`services/gateway-relay/cloudflare/README.md`](../../services/gateway-relay/cloudflare/README.md)):

```bash
cd services/gateway-relay/cloudflare
npx wrangler deploy
npx wrangler secret put RELAY_TOKEN   # Recommended: private relay
npx wrangler secret put TURN_SECRET   # Optional: use with TURN_URLS in wrangler.toml
```

Architecture and runtime mapping:

1. **Worker entry routing (`src/worker.js`)**:
   - Supports optional `BASE_PATH`; `GET`/`HEAD <base>/healthz` returns `200 {"ok":true,"protocol":"dsh-go-relay/1"}` directly at the edge (`cache-control: no-store`).
   - `/v1/host`, `/v1/dial`, and `/v1/attach` validate WebSocket upgrade (non-upgrade returns `426`) and `?id=<keyHash>` (43 base64url characters, invalid returns `400`), then route through `env.RELAY_ROOM.get(env.RELAY_ROOM.idFromName(id))` to the corresponding host's `RelayRoom` Durable Object.
2. **Per-host Durable Object and Hibernation API (`src/relay-do.js`)**:
   - `wrangler.toml` uses `[[migrations]]` + `new_sqlite_classes = ["RelayRoom"]`, satisfying Cloudflare Workers Free plan requirements for SQLite Durable Objects.
   - All WebSockets are accepted through `ctx.acceptWebSocket(server, [role])`; registration state, tickets, heartbeats, and tunnel pairing metadata are serialized in `ws.serializeAttachment(...)`; idle hosts sleep without consuming billed duration, and wake up to seamlessly continue binary pass-through.
   - A single-instance `alarm()` drives the 15-second handshake timeout, 20-second one-time ticket expiration, and 25-second host heartbeat (two consecutive failures disconnect with `4008` and cancel pending dials).
   - One-time tickets are checked again after `await constantTimeEqual` and state is switched synchronously, preventing concurrent replay races; the data pass-through hot path has zero `await`, strictly preserving binary frame order and the 128 KiB frame limit (`1009` / `1000`).
3. **Pure Web Crypto implementation (`src/crypto.js`)**:
   - Uses `crypto.subtle` throughout (X25519 PKCS8/SPKI DER wrapping + all-zero shared-key rejection, SHA-256 `keyHash`, HMAC-SHA256 `computeProof`, SHA-256 digest constant-time comparison, HMAC-SHA1 coturn `buildIceServers`), with zero `node:*` dependencies, so it runs natively in Cloudflare Workers and Node 22 unit tests.

## Security boundaries

- **Zero knowledge**: the relay does not participate in the Noise IK handshake, cannot read or modify end-to-end ciphertext, and does not know device pairing secrets or host HTTP tokens.
- **Minimal exposure**: `/healthz` does not return online host counts or `keyHash`; `RELAY_TOKEN` and `TURN_SECRET` are never written to logs, `TURN_SECRET` is never sent to clients, and only short-lived HMAC-SHA1 TURN credentials are issued as needed.
- **Transport encryption**: production must use `wss://`; clients permit plaintext `ws://` only for loopback and private-network addresses.
