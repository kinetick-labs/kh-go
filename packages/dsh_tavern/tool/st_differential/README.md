# ST 1.19 Request Differential Harness and Upstream Source Pin

Used to record fixed SillyTavern 1.19.0 raw HTTP request bodies and compare them byte-for-byte with the `packages/dsh_tavern` Dart engine (field order, number formatting, and whitespace must all match; do not commit or fabricate golden files in the repository).

## Pinned Upstream Sources (raw bytes; do not modify line endings/BOM)

| Component | Pinned repository and commit | Key raw files |
|---|---|---|
| SillyTavern 1.19.0 | `SillyTavern/SillyTavern` `@ 7e8663cd9c184a550b37238218bdd32c6efc68e9` | `openai.js` and 5 other oracle inputs (raw Git raw bytes; no trailing LF may be appended) |
| SPreset | `starowo/starowo.github.io` `@ 53bd585da14248ba10baaede7fc7ed0cebe1eeeb` | `regex_bind/inject.js` (290,243 B, SHA-256 `4858bcb57530e3ff6ef68f0c94a4d291e2914c766c274f888e9a2fdf8d0efb59`, Git blob `efb49a4c8e7a713ada65116f8959183f7d1dd7a5`) |
| Helper 4.12.2 | `N0VI028/JS-Slash-Runner` `@ 29331c36fb9b2e880d4d488ff919317e1bc95684` | For the complete source manifest, see [../../docs/HELPER-GENERATION-SOURCES.json](../../docs/HELPER-GENERATION-SOURCES.json) |

## Local Recording and Comparison Steps

1. Start a clean local ST instance at the pinned commit (disable third-party extensions and auto-loading of the last chat), open a new page, and keep no character selected.
2. In `packages/dsh_tavern`, start the local recorder (listen only on `127.0.0.1:19091`, use a new output directory each time, and do not send real model requests outbound):
   ```sh
   node tool/st_differential/recorder.mjs --out st-recordings-run1
   ```
3. On the ST connection page, select Chat Completion / DeepSeek, set the reverse proxy to `http://127.0.0.1:19091`, and connect (no real key required).
4. In the ST page console, load the browser driver to run the main fixture (`test/fixtures/st-differential.json`, 20 synthetic test cases):
   ```js
   var dshDiff = await import('http://127.0.0.1:19091/browser-driver.mjs');
   console.log(dshDiff.guardStatus());
   ```
5. Use the comparison script in the directory to compare the recording directory with the Dart capture byte-for-byte.
