# OHOS single-entry gate

Run the unified HarmonyOS offline full gate matrix (without modifying the caller's source, Android pristine, or prepared inputs):

```sh
bash tooling/ohos/run-gates.sh --config ../gate-inputs.json --out ../gate-run-001
```

See `tooling/ohos/gate-inputs.example.json` for the configuration template (paths are resolved relative to the configuration file); `--out` must be a new directory outside the source tree that does not already exist. By default, the entry point runs Flutter with `CI=true --suppress-analytics --no-version-check` and copies the candidate tree in isolation to separate `flutter-source` and native/Android comparison trees for execution.

## Result contract

- Artifacts: each group saves raw `stdout`/`stderr`/`argv`/`cwd`/time/exit code; writes `progress.json` in real time and finally outputs `summary.json`, `SUMMARY.md`, `plan.json`, and `coverage.json` (verify that the two OHOS test directories have no missing `.test.mjs`/`.test.py`).
- Status definitions:
  - `PASS`: exit code 0 and zero `skip`/`todo` (including the Flutter JSON reporter `testDone.skipped` and controlled TAP checks).
  - `FAIL`: command failure, timeout, or integrity/source-unchanged validation failure.
  - `INCOMPLETE`: exits 0 but `skip`/`todo` is present, or the bridge manifest is not fully covered.
  - `BLOCKED_NOT_RUN`: required input/environment missing or a prerequisite group failed.
- Hard rules: any status other than `PASS`, unexpected modifications in the source tree, unmapped tests, or symlinks in protected trees cause the overall exit code to be non-zero; clear test coverage variables inherited from the parent environment; `gate-coverage.json` records tests invoked indirectly by outer scripts.
- CI runs the entry-point contract self-test (`tooling/ohos/tests/run-gates.test.py`), which is not equivalent to the full matrix with complete local inputs; run the full command above before package assembly and release.

## Required input preparation (`gate-inputs.json`)

First use the official preparer to generate the OHOS composition inputs in a new directory outside the repository; the KH Go, Node, and npm versions are taken from `runtime/ohos/package/composition.json` (add `--offline` when you have a complete cache):

```sh
python3 -I -B runtime/ohos/package/prepare-inputs.py \
  --target ohos --node "$GATE_NODE" --npm "$GATE_NPM" \
  --cache "$GATE_NPM_CACHE" --out "$GATE_PREPARED"
```

| Configuration key | Description |
|---|---|
| `node_root` / `fetch_node` | Full Node distribution directory specified by composition (including `include/node`); `fetch_node` is a dedicated Node with the Undici fix compiled in |
| `cxx` / `cc` | Local C++20/C compiler, plus Python 3, Git, OpenSSL/zlib development libraries, and `pdfinfo`/`pdftoppm` |
| `prepared` | OHOS input directory produced by `prepare-inputs.py` above |
| `android_pristine` / `android_baseline` | Unpatched full prefix of the KH Go lock specified by composition (with optional retained) and baseline source of the same version and same common patch chain, used to verify that platform changes do not alter Android bytes |
| `pnpm_prefix` / `typescript_prefix` / `esbuild_prefix` | Version-pinned standalone `npm ci` prefixes (including `esbuild@0.27.3` and the ETS transpilation adapter) |
| `native_library_dir` / `ohos_headers` / `node_source` | Linux fixture libraries (`libdsh_flock.so`, `libdsh_require_builtin.so`, forbidden in HAP), public OHOS NDK headers, and official Node source `src/node_version.h` + `deps/undici` |
| `lifecycle_before_route` / `image_size` / `market_modules` | Lifecycle pre-image file, image-size dependency, and standalone `node_modules` under `market/` |
| `dart` / `flutter` / `app_fonts` / `secure_fork` / `picker_fork` | Linux Dart/Flutter SDK, application fonts (`DSH_TEST_FONT_DIR`), and optional pinned fork overrides |
| `webview_original` / `fork_roots` / `path_provider_source` / `embedding_har` | Original WebView package, fork root mappings, pinned source, and upstream Flutter embedding HAR |
| `sdk` / `java_home` / `sdk_cache` / `sdk_resources` | OpenHarmony API 26 SDK, JDK 17, pinned hvigor/embedding caches, and missing build resource PNGs |

The environment must allow local ports, child processes, compilation, and procfs/drop-UID negative controls; if permissions or interfaces are missing, mark the corresponding group `BLOCKED_NOT_RUN`.

## Engine inputs and public interfaces

KH Go and Node versions are read uniformly from `runtime/ohos/package/composition.json`. Historical recipe comparisons can still read old locks; the current Android comparison explicitly passes the current composition and requires both source trees to use the same common patch chain. Do not treat the fixed input stream of an old recipe as the baseline for a new version.

The workspace, image, and web entry points invoke the actual patch selector in `rtbuild.py` within the source tree, resolving file identities after common and platform overrides in `series` order. A complete composition requires the selected patches to have pins for the current version; local provider input checks only prove the listed modules and cannot replace the official target-report or manifest. Shared Python helper, public Session fixture, and actual scheduling implementation are also included in the input record.

Tool execution in 0.3 goes through `dsh-tool-registry-native` and `ctx.tools.execute()`; the tool list uses `getAll()`. Real SessionData/SessionStore provide session data, and Agents are created by `ctx.agents.create()`. Web tool availability is determined by Agent routing, so conversion tests use real Agents and a local HTTP service; lazy loading, recovery after conversion failure, and result caching remain independent assertions.

`gate-coverage.json` identifies entry points intended only for historical comparison. They may retain old package names and versions; the current matrix will not use them to claim that historical commands fully pass in the new version.

The HMR plain/jitless group invokes the core `runtime/tests/client-hmr-idle.test.mjs` and `client-hmr-closed-response.test.mjs`, using the actual target prefix specified by `DSH_TEST_PREFIX`, covering idle polling, cancellation, iterator exit, and unload for 0.3 `pluginEvents.follow`. `runtime/tests/support/client-hmr-fixture.mjs` records a fingerprint with the frozen source and is included in group inputs; it is not executed as an independent test root. The original OH SSE entry point is retained only for historical comparison.

## Coverage matrix

| Group family | Coverage |
|---|---|
| `target/Android` | Android/OHOS patch target isolation, byte-for-byte comparison of the three target trees, rejection of repeated apply/wrong target, and Android two-ABI recipe comparison |
| Composition | `compose-runtime.py`, manifest/archive/import auditing, and composition payload process matrix |
| Host | `Host::Start` preflight, profile, strict rounds, bridge/MCP routing |
| Network | `runtime/ohos/net` matrix, jitless bootstrap of the real installation engine, built-in and external Undici Fetch/FormData/Abort |
| `process/Git/rg` | Virtual Shell, restricted Git, virtual rg oracle, scalar comparison, and Linux guest/9P/TinyEMU gates (`tooling/ohos/research/`) |
| `publication/lifecycle` | Native locks and non-overwriting publication, circuit breaking, tool boundary reconciliation, and crash/freeze recovery |
| Deletion/scheduling/upload | Composition-generated core/route, directory sync negative controls, and standalone prefix consumers |
| ArkTS channels | File/media/PDF/voice/HMS share/link/notification/runtime/clipboard/WebView/islands channels and static Dart bridge auditing, HAR patch verification |
| Dart/Flutter | `diagnostics`/`performance`, `secrets`/`attachments`, `share_hosted` tests, and related data-layer `analyze` |
| Native protocols & SDK | Android/OHOS `run-native-tests` and strict `check-arkts.sh --hms-stubs` (HMS always marked `UNCOMPILED_HMS`) |

The gates only prove the Linux control chain, real Dart consumers, and static compilation against the public SDK; on-device permissions, HUKS, official HMS, OHOS AOT, and fully signed HAP still require on-device acceptance testing.

## Simulation scope and on-device acceptance checklist

| Environment | Actual operations | Results to save |
|---|---|---|
| OHOS authorized directory | After selecting a directory in the system, read, write, and move; revoke permission during the operation, then reauthorize | Returned content and errors, whether original files remain intact, whether leases/FDs are released, and whether operations can continue after reauthorization |
| OHOS restart and storage | Create and update a session, force-stop the app, then launch it and open the old session; repeat the same process when publishing attachments | Session and attachment readability, temporary file and lock cleanup, whether committed content is retained; compare with a normal exit |
| OHOS image SDK | Send images containing orientation information, alpha channels, oversized dimensions, and abnormal formats; cancel during conversion and retry | Actual pixel orientation/dimensions, output format, limit errors, and cache/native resource state after cancellation |
| OHOS network | Use the device's actual network to access streaming responses, switch networks, disconnect, cancel, and reconnect; cover TLS and proxies | Error classification, cancellation reasons, old connection reclamation, whether subsequent requests succeed; Linux loopback does not replace this result |
| OHOS HMS and signed HAP | Build and install a signed package using the official SDK, and complete login, notification, sharing, and permission interactions | Actual build/install logs and callbacks; HMS stub compilation remains marked `UNCOMPILED_HMS` |
| iOS NodeMobile / iSH | Start the jitless engine on the device, execute the virtual shell and iSH channels, save attachments, and trigger exit/relaunch | Actual NodeMobile version, path without child processes, ImageIO pixel results, sync scope within HOME, and background recovery behavior |

Linux native fixtures provide only the boundaries they declare: local file locks, explicit SDK doubles, or publication syscall observations. When official libraries, devices, or a complete common patch directory are missing, retain the corresponding `NOT_RUN`/`BLOCKED_NOT_RUN` and record the missing inputs; existing partial passes do not replace these results.
