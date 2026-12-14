# HarmonyOS Plugin Static Compatibility Scan

Performs a read-only static screening of the actual original npm package or a fixed installation tree (checks native binaries/compilation inputs, `child_process`, Wasm, `bin`, and lifecycle scripts), without executing any JS/scripts/binaries inside the package, rejects symbolic links, and follows the tarball size and SHA-512 verification.

## Decision boundaries (target environment: OpenHarmony arm64 / Node 24.22.1 `--jitless` / no Wasm / no external processes)

| Status | Meaning | Non-conclusion boundary |
|---|---|---|
| `usable` | The scanned scope did not hit any of the five blocking categories; installation tree mode also verified all required dependencies | Does not mean it has passed on a real device or has no dynamic loading |
| `partial` | Functionality is limited, required dependencies were not verified, or there are evidence gaps | Does not guarantee a usable subset exists |
| `unavailable` | The manifest explicitly excludes the target `os`/`cpu`, or there is no alternative entry and the only `main` is native/Wasm | Does not mean a crash on a real device has been actually tested |

- All reports always include `deviceValidated: false`, file SHA-256, and at most 12 source locations, and distinguish `ownStatus` from the final `status` including dependencies.
- Single-package mode truthfully lists untraversed `dependencies` / required peers; installation tree mode traverses the complete required closure according to the `node_modules` upward rule (deduplicating cycles, validating semver), does not resolve over the network, and does not manage optional dependencies.
- Scan results are written by a trusted builder to `dsh-go.json` (`plugins[name].platforms.ohos`) and format 1 `index.json` (`metadata.platforms.ohos`); `plugins/*.json` submitted by authors are not allowed to fill in this field themselves.

## CLI and test commands

Run under `market/` (first `npm ci --ignore-scripts`, and the output path must not already exist):

```sh
# A single unpacked package (does not traverse node_modules)
node scripts/ohos-scan-cli.mjs --package /abs/package-dir --out /abs/package-report.json

# npm original tarball (exact SHA-512 SRI must be provided)
node scripts/ohos-scan-cli.mjs --tarball /abs/package.tgz --integrity 'sha512-...' --out /abs/tarball-report.json

# Fixed runtime installation tree (outputs all-packages.json and bundled.json)
node scripts/ohos-scan-cli.mjs --installed /abs/runtime-root --out /abs/bundled-report

# Applies a platform data patch that binds version and integrity to an existing sidecar
node scripts/ohos-scan-cli.mjs --apply-sidecar /abs/dsh-go.json --data platforms/ohos-2026-11-02.json --out /abs/new-dsh-go.json

# Run the offline test suite
node --test --test-isolation=none
```
