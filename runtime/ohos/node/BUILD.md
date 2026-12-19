# OpenHarmony-specific `libnode.so` and HAP native library build

Cross-build the OpenHarmony arm64 `libnode.so` and the supporting native library set on a Linux x86_64 host (for consumption by `app/ohos/README.md` and `tooling/ohos/build-hap.sh`). Offline builds and ELF audits do not replace on-device load verification.

## Fixed inputs and host toolchain

- **Node 24.22.1**: [node-v24.22.1.tar.xz](https://nodejs.org/dist/v24.22.1/node-v24.22.1.tar.xz) (SHA-256 `4f5379796280cdaeb0c2f358fd04b6a16cc4fb7dfa83b5a8c91a9d963b435231`) and the same-version host `node`.
- **OpenHarmony Native SDK API 26 (26.0.0.38)**: use only its sysroot, `ld.lld`, and LLVM binutils (do not use its bundled clang 15: it cannot compile the C++20 ranges in Node 24 `deps/ada` or `deps/zlib/crc32_simd.c`).
- **LLVM 23.1.1**: [llvm-project-23.1.1.src.tar.xz](https://github.com/llvm/llvm-project/releases/download/llvmorg-23.1.1/llvm-project-23.1.1.src.tar.xz) (SHA-256 `ebe9be46fe8756d58c5b198ffad0fa2a766257add81a4dc52179bfacc7888ee6`) plus host `clang 23.1.1`, GCC 12.2+, Python 3.12+, GNU make/patch, CMake, and Ninja.
- **Bundled Undici patch**: `build-node.py` invokes `tooling/ohos/prepare-node-fetch.mjs` (using `esbuild@0.27.3` pinned in `build-tools/`) to patch bundled Undici 7.30.1's `FormData` 307/308 redirect replay (`patch-undici.mjs`) and response body cancellation reason, and verifies the embedded bundle.

## Build commands

`--work` and `--output` must be new directories; `ohos-llvm-runtimes` can be reused under the same clang version.

```sh
# 1. Prepare build-tools and self-check the build scripts
npm ci --ignore-scripts --no-audit --no-fund --prefix runtime/ohos/node/build-tools
python3 runtime/tests/ohos/node-build.py --source /absolute/pristine-node-v24.22.1

# 2. Build the static C++ runtime (libc++ / libc++abi / libunwind / compiler-rt)
python3 runtime/ohos/node/build-runtimes.py \
  --sdk-native /absolute/sdk/native --clang /usr/bin/clang \
  --source-archive /absolute/llvm-project-23.1.1.src.tar.xz \
  --work /absolute/new-runtimes-build --output /absolute/ohos-llvm-runtimes --jobs 4

# 3. Cross-compile libnode.so (recommended: -j4 and limit memory; a single V8 compile process uses about 1.8 GB)
python3 runtime/ohos/node/build-node.py \
  --sdk-native /absolute/sdk/native --clang /usr/bin/clang \
  --cxx-runtime /absolute/ohos-llvm-runtimes \
  --source-archive /absolute/node-v24.22.1.tar.xz \
  --host-node /absolute/node-v24.22.1-linux-x64/bin/node \
  --work /absolute/new-node-ohos-build --output /absolute/new-node-ohos-artifacts --jobs 4

# 4. Build and audit the complete HAP native library set (output is DSH_OHOS_NATIVE_LIBS)
python3 runtime/ohos/native/build-hap-libs.py \
  --sdk-native /absolute/sdk/native --clang /usr/bin/clang++ \
  --cxx-runtime /absolute/ohos-llvm-runtimes \
  --libnode-output /absolute/new-node-ohos-artifacts \
  --node-source /absolute/pristine-node-v24.22.1 \
  --flock-package /absolute/node-addon-system-0.1.2 \
  --loader-source /absolute/dsh-node-addon-require-builtin-a58d3599 \
  --node-addon-api /absolute/node-addon-api-8.9.2 \
  --work /absolute/new-hap-libs-build --output /absolute/hap-libs/arm64-v8a
```

## Key build configuration and five Node source patches (`node24-ohos.diff`)

- **Configuration**: `--dest-os=openharmony --dest-cpu=arm64 --cross-compiling --shared`, `--v8-options=--jitless`, `small-icu` (`root,en`), disable `NODE_OPTIONS` / Inspector / snapshots, retain built-in SQLite/zstd/OpenSSL, statically link the LLVM 23 C++ runtime (no dependency on `libc++_shared.so`), embed `runtime/ohos/host/{node_runner.cpp,publication_binding.cc}` (disable RTTI in sync with Node), `-Bsymbolic-functions` + `NODELETE` + default-deny export map `libnode-exports.map`.
- **Five patches** (all except item 1 are guarded by `__OHOS__ && DSH_GO_EMBEDDED_RUNTIME` and do not affect Linux/Android):
  1. `configure.py`: use `.so` for the OpenHarmony shared library suffix (SONAME `libnode.so`).
  2. `deps/uv/src/unix/linux.c`: `uv__use_io_uring` returns 0 directly (use epoll to avoid seccomp-triggered SIGSYS).
  3. `src/node.cc`: pass `kNoStdioInitialization`, `kNoDefaultSignalHandling`, and `kNoAdjustResourceLimits` during initialization to preserve host process settings.
  4. `NodeMainInstance::Run`: install `SetProcessExitHandler` so ordinary JS `process.exit()` stops the current engine rather than killing the entire App process (OOM/abort/native crashes still cannot be isolated).
  5. `deps/v8/src/wasm/pgo.h`: add `#include <atomic>` for libc++ 23 compatibility.

## N-API isolation rules (mandatory reading for hosts and native addons)

ArkTS's `libace_napi.z.so` exports same-named but incompatible `napi_*` in the same process. Ordinary OpenHarmony apps cannot use linker namespace isolation, so the entire chain uses symbol renaming (`napi-rename.h` validated by `gen-napi-rename.py --check`, covering all 161 Node-API functions):

| Component | Compilation rule | Symbol boundary |
|---|---|---|
| `libnode.so` | `-include napi-rename.h` throughout, constrained by `libnode-exports.map` | Export only the 161 `dsh_napi_*`/`dsh_node_api_*`, `dsh_node_start`/`dsh_node_stop`, and the 6 V8/Realm symbols required by `require-builtin`; never export `napi_*`/`uv_*`/`std::*` |
| All Node `.node` addons | **Must** use `-include runtime/ohos/node/napi-rename.h` + `-Wl,-z,defs` to link `libnode.so` | Import `dsh_napi_*`; strictly forbidden to import the original `napi_*` or depend on `libc++_shared.so` (`napi_register_module_v1` entry name remains unchanged); C++ addons must use clang 23 + `--cxx-runtime` |
| `libdsh_host.so` | Do not force-include; use Ark `napi/native_api.h` | Use the real `napi_*` from `libace_napi.z.so`, entering Node only through the C functions `dsh_node_start`/`dsh_node_stop` |

`build-hap-libs.py` outputs `audit.json` and performs a full NEEDED closure, strong import resolution, RUNPATH, and N-API isolation audit on the five libraries (`libnode.so`, `libdsh_host.so`, `libdsh_flock.so`, `libdsh_require_builtin.so`, `libc++_shared.so`); `tooling/ohos/build-hap.sh` copies only the first three into `entry/libs/arm64-v8a` (`libdsh_host.so` is built on the fly by hvigor via `entry/src/main/cpp/CMakeLists.txt`).
