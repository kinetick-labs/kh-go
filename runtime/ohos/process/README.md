# runtime/ohos/process

Virtual processes, search, restricted Git, Node script Worker, command routing, and directory-grant backend for HarmonyOS environments with no external child processes.

## Architecture and integration

- Provide the `subprocess` / `sandbox` services in the OHOS Cordis profile via `ohos-subprocess` (`index.mjs`) and `ohos-sandbox` (`sandbox.mjs`), **keeping the existing `dsh-bash-sandbox`, `dsh-sandbox-policy`, `dsh-user-approval`, and `tool-bash`**, with approval and policy boundaries unchanged.
- **Dual FIFO queues**: direct `rg` gets an exclusive search slot, while all other virtual commands share the execution slot (write tasks are serialized, and a long `bash` run does not block direct search; `rg` embedded in `bash` uses the execution slot).
- **Permission tickets and isolation boundary**:
  - `sandbox.confine()` issues a random single-use argv ticket and keeps it in a host-side Map; `workspaceRoots` and `temporaryRoot` come only from trusted host configuration and are normalized via `realpath` (rejecting `/`).
  - The virtual FS check and the host operation are non-atomic (`sandbox.enforcement: 'partial'`), and JS path relocation cannot constrain native addons, so this **does not constitute a complete OS sandbox**.
  - `preload.mjs` blocks the global `child_process` on the `openharmony` platform (`ERR_OHOS_NO_SPAWN`); the dedicated Node script Worker still throws `ERR_OHOS_CHILD_PROCESS_UNAVAILABLE`.

## Sub-capability scope

| Capability | Implementation and boundaries |
|---|---|
| **Virtual Shell** | A dedicated `worker_threads` runs a privately transformed `just-bash@3.6.0` (`build-just-bash.py`), with built-in python/js disabled; output is segmented by top-level statement (buffered inside compound statements/pipelines); only batch stdin is supported, no PTY; single-file and interpreter output limit 64 MiB, Worker JS heap limit 256 MiB |
| **Virtual rg** | Used by `dsh-tool-fs-search` and workspace file search: based on a private build of `re2js@1.3.3` (`build-rg-regex.mjs`, see [regex-src/NOTICE.md](regex-src/NOTICE.md)), supports Unicode 16 `\w/\d/\s/\b`; named directional word boundaries `\b{start/end/start-half/end-half}` and `\<`/`\>` explicitly report a regex parse error, while plain boundaries and counts are preserved; Rust character-class nesting and intersection/difference/symmetric-difference syntax explicitly return a regex parse error instead of silently searching as literals; supports ordered positive/negative byte globs, local `.gitignore`/`.rgignore`, and Git worktree/submodule plain `.git` file boundaries; glob syntax failures keep the engine's `SEARCH_INVALID_PATTERN` classification; JSON per-line mode rejects regex atoms that can only consume LF, keeping classes such as `\s` that still match other characters; recognized I/O errors on explicit input keep other hits and return exit 2, and fully broken explicit input does not fall back to searching the current directory; unsupported encodings/explicit binary/overlong lines in a single file only withdraw that file, keeping other hits and returning exit 2 with file diagnostics, while global output and match-count budgets still reject the whole run; JSON search keeps single-read-per-file and a 4 MiB per-line budget, `--files` supports NUL separation, `/` path separators, and sorting by path or modification time; file-scan errors keep existing results and return exit 2 |
| **Restricted Git** | Based on `isomorphic-git@1.44.9` + `diff@8.0.4`, supports `init`, `status`, `add`, `commit`, `log`, `diff`/`diff-tree`, `branch`, `checkout`, `clone` (HTTP/HTTPS via OHOS `createFetch`) and workspace snapshot plumbing; does not support SSH, push/pull/fetch/merge/rebase, or hooks; unknown subcommands return 127 |
| **Node Worker and command routing** | `CommandRouter` provides a dedicated Worker lane for `child_process.spawn('node',...)` / `execFile` and stdio MCP Node services from registered plugin profiles (supports streaming stdio and backpressure; rejects fork/IPC/PTY/sync APIs); external backend slots are injected only by trusted application owners (the `linux` slot is integrated, forwarding `gh`/`python3`/`pip`/`linux` commands, see [../linux/README.md](../linux/README.md); native Python declares `confinement: 'none'`, and calls with a policy are always rejected) |
| **System picker directory grants (`files/`)** | `preload.mjs` binds the main process's `libdsh_host.so` directory lease via `libdsh_workspace_grants.so` + `RTLD_NOLOAD`; the logical root is fixed to the full `/workspaces/<UUID>` (subdirectory scopes are unsupported with `ERR_WORKSPACE_SCOPE_UNSUPPORTED`; missing `prepare` reports `ERR_WORKSPACE_CONFINEMENT_REQUIRED`); the single-use native ticket is consumed only on each actual launch, and Linux guest / Node Worker / owned-git explicitly reject directory leases |

## Build and test

Before starting the Worker, generate the private build artifacts (not committed):

```sh
npm ci --prefix runtime/ohos/process --ignore-scripts --omit=optional
node runtime/ohos/process/build-rg-regex.mjs /path/to/esbuild-0.27.3-prefix
python3 runtime/ohos/process/build-just-bash.py
```

Targeted tests:

```sh
NODE=/path/to/node-v24.22.1/bin/node \
OHOS_TEST_PROCESS_PREFIX=/path/to/patched-ohos-dsh-prefix \
OHOS_TEST_BASE_PREFIX=/path/to/unpatched-dsh-prefix \
OHOS_SIM_PRELOAD="$PWD/runtime/ohos/sim/preload.mjs" \
OHOS_ESBUILD_PREFIX=/path/to/esbuild-0.27.3-prefix \
bash runtime/ohos/process/test.sh
```
