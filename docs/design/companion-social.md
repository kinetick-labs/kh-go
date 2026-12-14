# Companion Cabin Social System and Neighborhood Protocol

Responsibilities: define the Companion Cabin's anonymous same-frequency pulse, two-layer on-device identity, AI outward public profile card, QR-code/passcode pact to add friends, end-to-end encrypted mailbox, and offline zero-power async visit journal (linked with 3D Whale Island visits). The server address is fixed at `https://go.chimneys.ai`.

## Core entry paths

| Module | Path |
|---|---|
| Domain, identity, encryption, controllers | `app/lib/companion/social/` (strictly observe `import_direction_test.dart`; reverse-importing `ui/` is forbidden) |
| Porch and postcard UI | `app/lib/ui/companion/social/` (reuse `glass.dart`, `app_sheet.dart`, `qr_code.dart`, `whale_island_stage_sheet.dart`) |
| Cloudflare Worker server | `services/share-worker/src/` (`fish` / `ocean` / `island` routes and `FishMailQuota`) |

## 1. Core product and privacy invariants

- **Each pays for their own compute**: card drafting runs on-device; a visit is fixed at four lines, with the visitor and host each using their own model to say their own two lines. When the host has turned off hosting, is invisible, offline, or stops replying, the visitor's device completes the remaining turns locally; usage already consumed by the host to generate replies is still borne by the host.
- **Redaction before disclosure**: the outward card is drafted by the on-device model and must go through `redact.dart` redaction, and may be uploaded only after user confirmation; silently syncing private memories is strictly forbidden.
- **Two-layer on-device identity**:
  - **Layer 0 social primary identity** (separate slot in `AppSecureStorage`): `Ed25519` (32B public key / 64B signature) + `X25519` (mailbox encryption), both using unpadded base64url. `fishId` is the lowercase hex (20 characters) of the first 10 bytes of `SHA-256(UTF-8("dsh.fish.id.v1\n") ‖ raw Ed25519 public key)`.
  - **Layer 1 island-owner postmark** (optional GitHub authentication): claim binds `fishId`; the v2 `workerSignature` signed payload is UTF-8 `dsh.island.v2\n{serialNo}\n{githubId}\n{dnaHash}\n{fishId}`; the public key is at `/api/island/v1/attest-key`; the App verifies the signature with the built-in public key and checks the DNA digest.
- **Pact and journal**: link `https://go.chimneys.ai/f#v1.{fishId}.{X25519 public key}.{Ed25519 public key}.{token}`; replacing `https` with `dshgo` also works. token is the unpadded base64url of a 16-byte random value; multiple friends can be pact-bound within 30 minutes; the scanning party becomes a neighbor only after receiving `pair_ok` for the same token; `pair_no` means rejection. Neighbors and the journal are stored in local SQLite.

## 2. Neighborhood HTTP protocol (`/fish` = `/api/fish/v1/{fishId}`)

Signature time, card `updatedAtMs`, mailbox and pulse `at` are Unix milliseconds; pulse `today` resets at UTC+8 midnight; claim `claimedAt` is UTC ISO 8601. Successful `/fish` write endpoints return `204`.

Signature headers are `X-Fish-Key`, `X-Fish-Time`, `X-Fish-Sig`. The Ed25519 signature covers UTF-8 `dsh.fish.req.v1\n{METHOD}\n{path}\n{time}\n{bodySHA256}` (LF-separated, no trailing newline); path excludes the query; the digest is the lowercase hex SHA-256 of the raw body (including an empty body). Verify fishId, public key, and absolute time difference ≤5 minutes and reject replays; retries re-sign with a new time.

The signature of card `dsh.fish.card.v2` covers the canonical JSON with `signature` removed: keys sorted by UTF-16 code units, no whitespace, JSON escaping, non-ASCII kept as raw UTF-8, numbers as safe integers; later duplicate keys override earlier values. Counted by Unicode code points, the limits for `fishName/ownerAlias/publicPersona/greetingLine` are `24/24/60/30` respectively; `tags` ≤3 entries, each ≤12.

| Method and path | Authentication | Contract description |
|---|---|---|
| `PUT` / `GET` / `DELETE /fish/card` | this fish's signature / public / this fish's signature | PUT raw body ≤16 KiB, canonical JSON including signature ≤8 KiB; GET returns the card or `404 not_found`, both `max-age=60`; DELETE revokes the card and keeps the mailbox |
| `POST /fish/mail` | anonymous delivery allowed | raw non-empty ciphertext bytes, single frame ≤8 KiB; an existing hosted card is not required |
| `GET /fish/mail` | this fish's signature | `{"frames":[{"id":"...","at":0,"body":"..."}]}`, ascending by receipt time, same millisecond by write order; body is unpadded base64url; fetching does not delete |
| `POST /fish/mail/ack` | this fish's signature | `{"ids":[...]}`, body ≤4 MiB; deletes the corresponding frames in this mailbox; unknown or already-deleted IDs have no effect |
| `POST` / `GET /api/ocean/v1/pulse` | anonymous / public | POST has no body; `{"online":n,"today":n,"at":ms}`, today is the number of anonymous codes that day, online is the number of those that received a heartbeat in the last 5 minutes; GET `max-age=15` |
| `POST /api/island/claim` | GitHub Bearer | body `{"fishId":"..."}`, returns binding info; attaches a v2 workerSignature when a private key is configured. The legacy empty body can still claim, but does not return fishId/workerSignature |
| `GET /api/island/v1/attest-key` | public | `{"keyId":"island-v1","publicKey":"..."}`; `404 not_found` if no private key is configured |
| `GET /api/island/stats` | public | `{"schemaVersion":1,"totalClaimed":n}`, `max-age=30` |
| `GET` / `HEAD /f` | public | bilingual landing page; the front end assembles the URL fragment into an App deep link; fragments are not sent to the Worker |

Invisibility only withdraws the card at that moment; an old `PUT` still within the five-minute validity window and executing late for the first time can re-host it. After a client successfully revokes the card, it clears the pending-sync flag; subsequent ordinary syncs are not guaranteed to revoke the card again.

### Mailbox plaintext frame `kind`

`pair` (`{token}`), `pair_ok` (`{token}`), `pair_no` (`{token, reason: expired|used|invalid}`), `card` (new card in `from`), `postcard` (`reportForHostOwner`/`guestGift`/`hostGift`/`transcript`/`at`/`id`). The Worker does not parse plaintext.

### Async visit (mutual chat)

Only frames from already-pacted neighbors can advance it; the session `id` is a 16-byte random value (unpadded base64url); subsequent frames must match the fishIds of both parties' cards and both public keys in the session. The four lines strictly alternate G0, H0, G1, H1; each line ≤120 graphemes, gift name and note ≤40.

| kind | body | meaning |
|---|---|---|
| `visit_open` | `id, startedAt, hostStamp, gift, note, guestGift, text` | the visitor's G0; `hostStamp` equals the host's current card `updatedAtMs` |
| `visit_decline` | `id, turn` | turn is fixed at 1; only when the host is not invisible, the visit has not yet been accepted, and hosting was already off or the daily hosting cap was reached when the valid opening was received; the visitor completes locally after matching the session and the waiting turn |
| `visit_reply` | `id, turn, text, giftName` | turn 1/2/3 = H0/G1/H1, one line per message; `giftName` is non-empty only on turn 1 |
| `visit_end` | `id, at, realCount, guestGift, hostGift, transcript, reportForHostOwner` | the four lines locked by the visitor and the real prefix length (0–4); when `realCount=4`, the report is null |

Fields must be complete; extra fields are not accepted. A visitor session expires 24 hours after creation; replies do not extend it. Before timeout completion, one successful mail fetch that starts at or after the deadline must be completed; replies relayed with `at` strictly earlier than the deadline are accepted first, then the missing turns are completed locally. If fetching fails, waiting is retained; on a valid decline or departure, if the other party has no hosted card, completion can happen early.

When the visitor completes, `visit_end` is enqueued in the same transaction as the local journal; sessions completed only locally also enqueue a legacy `postcard` with the same id (old clients ignore unknown kinds). The App batch-ACKs after processing or explicitly discarding frames; if delivery of a decline reply fails (including mailbox full), the opening is retained and retried on the next sync.

Hosting is on by default (`receiveGuests`), accepting at most 5 visits per day (`hostDailyCap`, null means unlimited; excess openings get `visit_decline`), and sharing recent memories is off by default (`shareVisitMemories`). For each accepted and completed session, each side writes one `episode`/`our_story` under the effective memory scope for its role, with source `social_visit`; the other party's words are only quoted. The declining side of an unaccepted session, upon receiving a legacy postcard, only adds it to its journal. Stable event IDs plus a receipt table ensure retries do not duplicate and deleted items do not come back.

### Quotas and error codes

- **Quotas**: sources are grouped by IPv4 address or IPv6 /64. The burst quota configured at each edge node is pulse `120/60s`, claim `5/60s`, mail delivery `20/60s`; the rolling hourly mail-delivery quota is `128 times / 256 KiB`, shared by the same source across recipients and edge nodes; per-source per-mailbox unacknowledged `8 frames / 16 KiB`, whole mailbox `64 KiB`. When the burst rate-limit binding is missing or abnormal, requests are allowed; if the mail-delivery quota or mailbox DO is unavailable, requests are still rejected.
- **Inventory**: each frame expires 7 days after receipt by the relay; ACK/expiry releases inventory but does not refund the rolling hourly quota; the hourly quota is reserved first, so it still counts if the request is subsequently rejected due to a full mailbox.
- **Mailbox/pulse errors**: `400/405 bad_request`, `401 bad_signature` / `stale_request` (signed endpoints), `404 not_found`, `429 rate_limited`; the mailbox additionally has `413 too_large` / `mailbox_full` (whole mailbox), `429 mailbox_full` (source), `503 internal`.
- **Mail delivery backoff**: for `429 rate_limited`, `Retry-After` is 60 seconds for short-window rate limiting, or the remaining seconds until the earliest reservation in the rolling hour expires (rounded up, at least 1); `429/413 mailbox_full` is fixed at 300 seconds.
- **Claim errors**: `400 bad_request`, `401 unauthorized`, `403 not_starred`, `405 method_not_allowed`, `429 rate_limited`, `502 github_upstream_error`, `503 registry_unavailable` / `dna_exhausted`. Public-key method errors are `405 bad_request`; stats are `405 method_not_allowed` or `503 registry_unavailable`.
- JSON API error bodies are `{"error":"<code>"}`; uncaught exceptions are `500 internal`.

## Minimal verification command

```bash
(cd app && flutter test test/companion/social/)
(cd services/share-worker && npm test)
```
