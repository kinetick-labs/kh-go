# Native page for plugin configuration (`plugin-config`)

Responsibility: Define the dual-data-source protocol, security allowlist, and credential binding boundaries for the App to natively render and edit the complete configuration of third-party plugins (including non-volatile fields). For cross-reference with [docs/plugins/native-for-free.md](../plugins/native-for-free.md) and implementation modules.

## Core entry paths

| Module | Path |
|---|---|
| Wire format and error codes | `packages/dsh_client/lib/src/plugin_config_api.dart` |
| State, allowlist, and dual-source adaptation | `app/lib/state/plugin_config/` (`plugin_config_api.dart`, `plugin_config_scope.dart`, `plugin_config_state.dart`, `plugin_config_entries.dart`) |
| Native config form UI | `app/lib/ui/plugins/config/plugin_config_page.dart` |

## 1. Dual data sources and capability detection

The KH Go kernel's `settings/describe` and `settings/mutate` only project/write `.volatile()` fields. The App automatically selects between the two data sources:

- **Bridge mode (`BridgePluginConfigApi`)**: Used when the host provides `/dsh-go/v1/plugin-config`; behind the scenes, it writes `cordis.patch.yml` via the engine `ConfigEditor` and takes effect under Loader coordination (supports regular and volatile fields).
- **Volatile fallback (`EngineSettingsPluginConfigApi`)**: Used when the first probe returns a 404 with no code (old bridge/no bridge) or when routed through Relay (no HTTP channel); it goes directly through `settings/describe` + `settings/mutate`. It re-probes only after the host restarts (`HostReady`); non-404 errors (such as 503) are reported explicitly and do not silently degrade.

## 2. Bridge HTTP routes and error codes

Base path `/dsh-go/v1/plugin-config` (requires Bridge authentication and route guard; not included in `openRoutes`):

| Route | Semantics |
|---|---|
| `GET /dsh-go/v1/plugin-config` | Directory and capability detection: returns `entryId`, `package`, `label`, `state`, `configurable`, `reason`, `owner`, `bundle`, `kind`, `source`, `writable`. |
| `GET /dsh-go/v1/plugin-config/<entryId>` | Lazily loads the schema per entry (`uid/refs` graph; live nodes carry `meta.volatile`) and an opaque string `revision`. |
| `POST /dsh-go/v1/plugin-config/<entryId>` | `{revision, ops}` (set/unset); live fields are sent immediately on change, regular fields are accumulated until "Save" and submitted once; the response's new entry and new `revision` are authoritative. |
| `credentials/describe` · `set` · `unset` | Secrets bound to `credentialRef` are written in an independent transaction and values are never echoed; **bare `role('secret')` fields are rejected from being written into profile YAML**. |

- **Error code conventions**: `400 invalid-operation`, `404 entry-unavailable`, `409 conflict` (re-read to refresh revision), `409 overridden` (fixed by the configuration file), `409 apply-failed` (old configuration restored), `422 invalid-config` (mark errors by `path`), `500 recovery-failed` (requires re-reading and supports restoring original settings), `503 host-unavailable`; on timeout/disconnect, re-read first before deciding whether to retry, never automatically replay, and the UI uses only the App's own copy and never directly displays the host's original error text.

## 3. Security allowlist invariants (deny by default, `plugin_config_scope.dart`)

Bridge covers the entire profile (including core entries such as `webserver`/`sandbox-policy`/`dsh-app-phone`); **the server-side and client-side allowlists are intersected, and a denial by either side is a denial**:

1. An entry E is allowed only when it belongs to an enabled, error-free qualifying bundle B (`B.enabled && B.error == null && ((B.official && B.optional) || (B.installed && B.source!= null))`), and `rowId == E.entryId` is uniquely declared across all enabled bundles (including the core layer), the package name matches, the server-side `owner ∈ {optional, installed}`, and `kind == plugin`.
2. **Only the latest manifest confirmed by the host is recognized**: during refresh, unconfirmed optimistic toggles, read failures, and cross-connection/cross-identity caches are all in a non-`confirmed` state, and all reads/writes and credential operations are denied.
3. **Credentials are also subject to scope constraints**: `credentials/*` only allows operating on `credentialRef`s declared by plugin forms already read within the operation scope.
4. **Four-layer enforcement**: list/search, state layer, write layer (validation before sending the request throws `PluginConfigFailure`), and page layer all validate independently.
5. **The only core-row exception: MCP server rows**. `mcp-server-*` rows (module `@deepseek-ai/dsh-mcp-manager/server`, resolving to the manager package bundled with the installation, top-level entry) are listed with `kind: mcp-server` and `owner: core`: only advanced items are read/written (`toolLoading`, three timeouts, `reconnect`, and `oauth.requestTimeoutMs` / `oauth.authorizationTimeoutMs` for logged-in servers); other fields and `oauth` itself are rejected (400), and out-of-range values are rejected with a path (422). Basic items still only go through `connectors/saveServer`. The App's plugin settings manifest does not include these rows (owner is core); only the "Advanced" page for custom servers uses it (`app/lib/ui/plugins/mcp/mcp_server_advanced_page.dart`); verify with `node --test runtime/tests/plugin-config-mcp-server.test.mjs`.

## Minimal verification command
```bash
(cd packages/dsh_client && dart test test/plugin_config_api_test.dart)
(cd app && flutter test test/plugin_config/)
```
