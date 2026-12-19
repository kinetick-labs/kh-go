# runtime/ohos/python

HarmonyOS native in-process CPython 3.14.7 host wiring and cross-build entry point (the actual implementation is `host.c`, `host.mjs`, `host-worker.mjs`, `platform.py`, `loader.mjs`).

## Product semantics and security boundary

- **Execution model**: a single engine with one `PythonHost` lane. The main interpreter is initialized only once (never `Py_Finalize`d per job); each job runs in a fixed Node Worker thread in an independent `Py_NewInterpreterFromConfig` (shared GIL, threads/fork/exec inside subinterpreters disabled), then `Py_EndInterpreter`. The host and Worker open the trusted addon with `RTLD_NOW | RTLD_GLOBAL` to expose the public Python ABI.
- **Supported scope**: `python`/`python3` with `-c CODE [args...]` and workspace script files; per-job independent `argv`/`env`/`cwd`, common path entry points and relative-path SQLite, stdlib imports, HTTPS with explicit CA and the system certificate directory (the C environment `SSL_CERT_DIR=/etc/security/certificates` is set immutably before the first initialization), UTF-8/binary output, and cooperative cancellation of Python traces.
- **Not a strong isolation sandbox (important)**: `createPythonRuntimeBackend.capabilities` explicitly declares `{ confinement: 'none', trustedOnly: true }`. Python/C extensions share the process with the host; path proxying only guards against misuse, has TOCTOU, and cannot intercept direct posix/ctypes calls; calls carrying `spec.policy` (`read-only` / `workspace-write`) must raise `ERR_OHOS_PYTHON_CONFINEMENT` and be rejected by the router or handed over to App Linux; it is strictly forbidden to strip the policy and forward to native Python.
- **Explicit limitations**:
  - `stdin` is not supported (non-empty writes or `input()` raise `ERR_OHOS_PYTHON_STDIN`), nor `pip`/`-m` (raise `ERR_OHOS_PYTHON_ARGUMENTS` suggesting Linux), nor `subprocess`/`os.fork`/`exec`/`system` (raise `ERR_OHOS_PYTHON_PROCESS`), nor `link`/`symlink`/raw `fd`/SQLite URIs, or non-memory SQLite under a read-only workspace.
  - Hard total output limit of 16 MiB (exceeding it raises `ERR_OHOS_PYTHON_OUTPUT_LIMIT`); streamed coalescing sends every 16 KiB / ~10 ms.
  - `dispose()` closes admission, cooperatively cancels active jobs, and waits for the collector to seal and the Worker to actually `exit`; the main interpreter remains quarantined and cannot be recreated in the same process.

## Entry points

```js
import { loadPythonRuntime } from './python/loader.mjs';
const python = loadPythonRuntime({
  runtimeRoot, workspaceRoots, temporaryRoot, readOnly,
  createCollector: (mode, label) => new OutputCollector(mode.maxBytes, label,
    mode.spill && { maxBytes: mode.spill.maxBytes, dir: temporaryRoot, onFailure }),
});
const handle = python.spawn(spec);
```

## Cross-build and packaging (CPython 3.14.7 / OHOS arm64)

Fixed version combination: CPython 3.14.7 + statically compiled OpenSSL 3.5.9, libffi 3.8.0, SQLite amalgamation 3.54.1 (`3540100`); the only permitted dynamic dependencies are the system `libc.so` and unversioned `libz.so`. Required built-in modules: `_ssl`, `_hashlib`, `_sqlite3`, `_ctypes`, `zlib` (`NEEDED` must not contain dynamic libssl/libcrypto/libffi/libsqlite3 or `libz.so.1`; `SONAME` must be `libpython3.14.so`; no `RPATH`/`RUNPATH`).

1. **Build `libpython3.14.so`** (Linux x86_64 host, using the OpenHarmony SDK `aarch64-unknown-linux-ohos-clang`):
   - Statically compile OpenSSL (`linux-aarch64 no-shared --openssldir=/etc/ssl`), libffi (`--disable-shared --enable-static`), and the SQLite amalgamation (`-DSQLITE_THREADSAFE=1 -DSQLITE_OMIT_LOAD_EXTENSION=1 -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_MATH_FUNCTIONS`) with `-O2 -fPIC`, in that order.
   - Configure CPython: `MODULE_BUILDTYPE=static`, `--host=aarch64-linux-musl`, `--with-build-python=python3.14 --enable-shared --without-ensurepip --disable-test-modules --without-static-libpython --prefix=/dshpy --with-openssl="$PREFIX" --with-openssl-rpath=no` plus `ac_cv_file__dev_ptmx=no ac_cv_file__dev_ptc=no ac_cv_buggy_getaddrinfo=no ac_cv_header_libintl_h=no ac_cv_header_linux_qrtr_h=no`, build with `make INSTSONAME=libpython3.14.so`, and keep the matching `pyconfig.h`.
2. **Build the Node bridge and verify ELF/N-API isolation** (force-include `napi-rename.h` so that only `dsh_napi_*` is linked):

```sh
python3 runtime/ohos/python/build-host.py \
  --sdk-native "$OHOS_SDK/native" \
  --python-source "$SRC/Python-3.14.7" --python-build "$BUILD/python" \
  --libnode "$NATIVE/libnode.so" --node-headers "$NODE_SOURCE/src" \
  --output "$BUILD/python-host"
```

3. **Package the stdlib zip, CA, and licenses** (must use an exact `python3.14` host; the license directory contains `CPython.txt`/`OpenSSL.txt`/`libffi.txt`/`SQLite.txt`/`zlib.txt`/`CA.txt`):

```sh
python3.14 runtime/ohos/python/prepare-bundle.py \
  --stdlib "$SRC/Python-3.14.7/Lib" \
  --sysconfig "$BUILD/python/build/lib.linux-aarch64-3.14/_sysconfigdata__linux_aarch64-linux-ohos.py" \
  --version 3.14.7 --ca-bundle "$VERIFIED_CA_PEM" --licenses "$VERIFIED_LICENSES" \
  --output "$BUILD/python-bundle"
```

4. **Include in the runtime and HAP**: `compose-runtime.py` appends `--python-bundle "$BUILD/python-bundle"`, and `libdsh_python.so` and `libpython3.14.so` are placed in `DSH_OHOS_NATIVE_LIBS` (`build-hap.sh` and `audit-hap.py` require both libraries to exist in pairs with the runtime manifest).

## Targeted verification

```sh
"$HOST_PYTHON" -I -B runtime/tests/ohos/python-native.py \
  --production --node-headers "$NODE_HEADERS" --output "$NEW_TEST_OUTPUT"
```
