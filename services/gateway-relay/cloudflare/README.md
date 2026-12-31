# KH Go Gateway Relay — Cloudflare Workers + Durable Objects

Zero-dependency `dsh-go-relay/1` blind WebSocket relay running on **Cloudflare Workers + SQLite-backed Durable Objects (WebSocket Hibernation API)** — compatible with the **Cloudflare Workers Free plan** (`new_sqlite_classes`).

Full protocol specification: [`docs/design/gateway-relay.md`](../../../docs/design/gateway-relay.md).

## Quick Deploy

```bash
cd services/gateway-relay/cloudflare

# 1. Deploy Worker + RelayRoom Durable Object (prompts Cloudflare login on first run)
npx wrangler deploy

# 2. (Recommended) Set a private RELAY_TOKEN so only your own devices can use this relay
npx wrangler secret put RELAY_TOKEN
```

Verify health:

```bash
curl -s https://<your-worker>.workers.dev/healthz
# {"ok":true,"protocol":"dsh-go-relay/1"}
```

> **Tip**: `*.workers.dev` may be unreliable in some network environments. Bind a custom domain to this Worker in the Cloudflare Dashboard, then enter `https://<your-custom-domain>` in the KH Go desktop and mobile apps.

## Optional Configuration

Set non-sensitive variables in `[vars]` in [`wrangler.toml`](./wrangler.toml); inject secrets with `wrangler secret put`:

| Variable | Type | Default | Description |
|---|---|---|---|
| `BASE_PATH` | var | `/` | Optional subpath prefix when mounted under a shared domain (e.g. `/relay`) |
| `RELAY_TOKEN` | **secret** | _(unset)_ | Optional shared secret checked on `/v1/host` and `/v1/dial` (`npx wrangler secret put RELAY_TOKEN`) |
| `HEARTBEAT_MS` | var | `25000` | Server-to-host control heartbeat interval (ms) driven by DO `alarm()` |
| `MAX_STREAMS_PER_HOST` | var | `64` | Pending + active stream cap per host `keyHash` |
| `STUN_URLS` | var | _(unset)_ | Optional comma-separated STUN URLs (`stun:` / `stuns:`) |
| `TURN_URLS` | var | _(unset)_ | Optional comma-separated TURN URLs (`turn:` / `turns:`) |
| `TURN_SECRET` | **secret** | _(unset)_ | Optional coturn `use-auth-secret` static secret (`npx wrangler secret put TURN_SECRET`, never sent to clients) |
| `TURN_TTL_SEC` | var | `3600` | Ephemeral TURN credential TTL in seconds (clamped `60..86400`) |

## Local Tests & Dev

```bash
# Run pure Node 22 unit & Durable Object hibernation tests (zero dependencies)
npm test

# Local Cloudflare dev server (requires wrangler)
npx wrangler dev
```
