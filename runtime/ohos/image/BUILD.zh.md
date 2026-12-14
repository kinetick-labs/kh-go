# SDK26 Image Node Plugin: CMake / Ninja Build

This recipe produces OH arm64 `libdsh_image_codec.so` for the HarmonyOS image backend pinned to Node 24.22.1. The implementation restores from the final `author402` draft of ohos10 to this round's `a836880` baseline; it includes the selected bridge v3, NDK v3, and build-input verifier v3.

This round has actually run, with GCC 14, G++ 14, and official Node 24.22.1, pure container scanning, the limited encoding ladder, the fake-SDK NDK two color-space release configurations, and the Node async bridge plain/jitless. They only prove host parameter, error, and resource lifetime contracts. **Not verified on a real device**: target CMake configure, OH compile/link/ELF review, real Image NDK, HAP, and device pixel tests were not run; the following commands are to be executed by the local machine once all complete inputs are available.

## Why Two Separate Compilations

The pinned repository `runtime/ohos/node/BUILD.md` specifies: SDK clang15 is not used to build Node24; the Node C++ addon uses clang23 matching the actual libnode and a self-built static libc++. The existing `runtime/ohos/native/loader/build-loader.py` accepts an independent compiler and the actual libnode/build.json; `runtime/ohos/native/build-hap-libs.py` explicitly passes the matching resource-dir, C++ include, static libraries, and SDK linker arguments to it.

v2's CMake enables only `LANGUAGES C`. The SDK toolchain compiles the three pure C OBJECTs `codec_ndk.c`, `container_facts.c`, and `encoding_ladder.c`; Node `addon.cc` and the final shared-library link use an independent `DSH_NODE_CXX_DRIVER` custom command. Thus, even if the SDK toolchain defines its own CXX defaults, it does not participate in Node compilation or linking. Node's forced rename, Node headers, NAPI_VERSION, and C++ flags are not passed to the NDK C objects.

## Required Inputs and Identities

| Input | Actual requirement |
| --- | --- |
| Complete SDK native directory | `oh-uni-package.json` version 26.0.0.38 or 26.0.0.105, with real C toolchain / sysroot / linker / readelf / arm64 stubs. The five selected image headers have version-pinned SHAs; 26.0.0.105 (the release runner's SDK) differs from.38 only in whitespace and line endings, with identical interface declarations. |
| Node headers | Official 24.22.1; the existing isolation verifier checks the fixed SHAs of the two API headers and separately records actual inputs such as types/version. |
| libnode and build.json | The app's actual isolated OH arm64 libnode.so, and the corresponding build.json produced by the pinned `build-node.py`. The actual library size/SHA, Node source pin, OH arm64 configure, and rename digest must match. |
| `DSH_NODE_CXX_DRIVER` | Actual `clang++` (may be a symlink to the same Clang executable, or clang++-version). It must actually report 23.1.1 and satisfy one of the following two pairings (the compilerSha256 in both records must be identical): (1) When `--clang` is Clang itself, its underlying file SHA matches compilerSha256; (2) When `--clang` is a wrapper script, the record stores the digest of that script, and its SHA does not have to match, but it must be exactly the file recorded as `-DCMAKE_CXX_COMPILER` in runtimes.json's configure (or an alias pointing to it), and the file recorded as `-DCMAKE_C_COMPILER` must still match compilerSha256. Keep the clang++ invocation name; do not use the resolved symlink clang filename directly for C++ linking. |
| `DSH_NODE_CXX_RUNTIME` | Output root of the pinned `build-runtimes.py`. Its LLVM23.1.1/source pin and the six static runtime/builtins/CRT digests must exactly match cxxRuntime in the Node build.json, and the actual files are checked one by one. |
| Complete rename | The repository's original `runtime/ohos/node/napi-rename.h`, following `napi_isolation.py`; the two addon entry points retain their original names. |
| SDK four libraries | The explicit arm64 libimage_source.so, libpixelmap.so, libimage_packer.so, and libnative_color_space_manager.so, located in the arm64 directory of the same SDK sysroot, with ELF/SONAME checked. |

The six files of the pinned runtime are `lib/{libc++,libc++abi,libunwind}.a` and `clang-resource/lib/aarch64-linux-ohos/{libclang_rt.builtins.a,clang_rt.crtbegin.o,clang_rt.crtend.o}`. The Node and runtime records must describe the same set, and the current actual files must also match exactly. The SDK manifest is reconciled among the two build records and the current files; the current SDK linker version must match the Node record, and the actual linker digest is recorded separately.

The compilerSha256 in the old record comes from the digest of the file passed to `build-node.py --clang`; both `build-node.py` and `build-runtimes.py` use the clang++ next to it to compile C++. This recipe accepts a clang++ invocation entry with the same executable bytes, or the clang++ recorded in runtimes.json's configure (this is the layout when `--clang` is a wrapper script, and the recorded clang must still be byte-identical), and **does not treat an arbitrary wrapper, a different compiler with different bytes, or merely the same version number as a pairing**. If the owner's compiler layout does not satisfy this relationship provable from the existing records, the real provenance should be clarified and the recipe revised; do not alter records to make it fit or fall back to SDK C++.

Historical runtimes.json records static artifacts and LLVM source archives, but does not list digests for the full set of installed headers. v2 records the current `__config` / `__config_site` / `version`, and verifies that the compiler-rt include link points to that driver's resource headers; it does not backfill complete historical header digests, nor does it claim that these checks alone prove the entire C++ ABI.

## Fixed Commands

Choose the synthetic source root, the complete SDK, and the real paired inputs, and assign them to the following named variables. Execute in a new build directory; stop if any check or command returns non-zero. When there is no full SDK, do not fill an SDK path with a small header package.

```bash
: "${DSH_IMAGE_SOURCE_ROOT:?set the assembled source root}"
: "${DSH_IMAGE_SDK_NATIVE:?set the complete SDK native directory}"
: "${DSH_IMAGE_NODE_HEADERS:?set exact Node 24.22.1 include/node}"
: "${DSH_IMAGE_LIBNODE:?set the actual OH arm64 libnode.so}"
: "${DSH_IMAGE_NODE_BUILD_JSON:?set its actual build-node.py build.json}"
: "${DSH_IMAGE_NODE_CXX_DRIVER:?set the matching clang++ invocation path}"
: "${DSH_IMAGE_NODE_CXX_RUNTIME:?set its matching build-runtimes.py output}"
: "${DSH_IMAGE_LIB_SOURCE:?set SDK arm64 libimage_source.so}"
: "${DSH_IMAGE_LIB_PIXELMAP:?set SDK arm64 libpixelmap.so}"
: "${DSH_IMAGE_LIB_PACKER:?set SDK arm64 libimage_packer.so}"
: "${DSH_IMAGE_LIB_COLORSPACE:?set SDK arm64 libnative_color_space_manager.so}"
: "${DSH_IMAGE_CMAKE:?set the SDK-compatible cmake executable}"
: "${DSH_IMAGE_NINJA:?set the Ninja executable}"
: "${DSH_IMAGE_BUILD_DIR:?set a new, separate build directory}"
test ! -e "$DSH_IMAGE_BUILD_DIR"

"$DSH_IMAGE_CMAKE" -S "$DSH_IMAGE_SOURCE_ROOT/runtime/ohos/image" \
  -B "$DSH_IMAGE_BUILD_DIR" -G Ninja \
  -DCMAKE_MAKE_PROGRAM="$DSH_IMAGE_NINJA" \
  -DCMAKE_TOOLCHAIN_FILE="$DSH_IMAGE_SDK_NATIVE/build/cmake/ohos.toolchain.cmake" \
  -DCMAKE_BUILD_TYPE=Release \
  -DOHOS_ARCH=arm64-v8a -DOHOS_PLATFORM=OHOS -DOHOS_STL=c++_static \
  -DDSH_REPOSITORY="$DSH_IMAGE_SOURCE_ROOT" \
  -DDSH_OHOS_SDK_NATIVE="$DSH_IMAGE_SDK_NATIVE" \
  -DDSH_NODE_HEADERS="$DSH_IMAGE_NODE_HEADERS" \
  -DDSH_NODE_NAPI_RENAME_HEADER="$DSH_IMAGE_SOURCE_ROOT/runtime/ohos/node/napi-rename.h" \
  -DDSH_NODE_LIBRARY="$DSH_IMAGE_LIBNODE" \
  -DDSH_NODE_BUILD_JSON="$DSH_IMAGE_NODE_BUILD_JSON" \
  -DDSH_NODE_CXX_DRIVER="$DSH_IMAGE_NODE_CXX_DRIVER" \
  -DDSH_NODE_CXX_RUNTIME="$DSH_IMAGE_NODE_CXX_RUNTIME" \
  -DDSH_IMAGE_SOURCE_LIBRARY="$DSH_IMAGE_LIB_SOURCE" \
  -DDSH_IMAGE_PIXELMAP_LIBRARY="$DSH_IMAGE_LIB_PIXELMAP" \
  -DDSH_IMAGE_PACKER_LIBRARY="$DSH_IMAGE_LIB_PACKER" \
  -DDSH_IMAGE_COLORSPACE_LIBRARY="$DSH_IMAGE_LIB_COLORSPACE" \
  -DDSH_IMAGE_DESTROY_COLORSPACE_GETTER=1

"$DSH_IMAGE_NINJA" -v -C "$DSH_IMAGE_BUILD_DIR" dsh_image_codec
```

`OHOS_STL=c++_static` is retained only as an SDK toolchain setting requirement; the Node link is actually determined by the independent clang++'s `-static-libstdc++` and the verified runtime paths. The old `DSH_NODE_CXX_OPTIONS` / `DSH_NODE_LINK_OPTIONS` are rejected if non-empty; they cannot substitute for pairing. v2 deterministically derives from the real inputs `--target=aarch64-linux-ohos`, sysroot, resource-dir, `-stdlib=libc++`, C++ includes, runtime library directory, and SDK ld.lld. The Node TU retains C++17, complete rename, NAPI8, PIC, hidden visibility, and the exceptions required by the bridge; no C++ / N-API objects cross the pure C boundary.

The final link explicitly references the four SDK libraries and the actual libnode, retaining `-z defs`, static-library symbol hiding, the two-entry version script, and SONAME; it passes only link-time rpath-link, and sets no runtime RPATH/RUNPATH. After linking, it re-checks that the inputs and configure receipt are unchanged and runs the original isolation gate and this recipe's ELF checks. Only after passing is `image-build-complete.stamp` created; a.so left by a failure is not a completed artifact.

## Output and Dual Configuration

- A successful build produces `libdsh_image_codec.so`, `image-build-elf.json`, and the completion stamp. The packaging entry point uses the prebuilt library; after changing C/C++ source (for example, the JPEG scan fix in [#2992](https://github.com/ccch1mneyyy/dsh-go/issues/2992)), you must rebuild and update the packaging inputs, and cannot use an unchanged `codecIdentity` to determine whether the library has been replaced.
- `image-build-inputs.json` records the selected SDK/Node/driver/runtime inputs and pairing relationships. During configure it reads files, invokes driver version/resource-directory queries and ELF tools, and does not load the target library.
- `compile_commands.json` is generated by CMake for the three NDK C TUs. The Node TU and final link are custom commands, and the real `ninja -v` commands/output must be retained; you cannot claim they automatically enter that JSON. Node compilation also generates a depfile, so later header-dependency changes trigger recompilation.
- The default getter macro is 1 (destroy); for 0 (borrow), you must choose another new build directory, and the recipe refuses to switch in the same directory. Use the same set of source/paired inputs and change only that macro; save the artifact SHA and receipt separately.

The `codecIdentity` published by the actual backend is `oh-image-ndk26-v1;decode=rgba8-sdr-srgb;resize=high-fit-inside;orient=explicit;quality=85,75,60;cap=52428800;verify=container+decode;getcolor=destroy`; the other compilation configuration's `colorGetterPolicy` and the last segment of the identity string are borrow. This string identifies compilation options, does not update automatically with changes in scanned source, and is not a source/binary digest. The two configurations do not mix libraries/caches/receipts; the owner choosing the default Destroy does not equal proven getter ownership.

## Verification Boundary and Sources

This round's host tests use the original SDK header declarations and their own fake implementations, without calling the system Image NDK. Target CMake configure, complete SDK pairing, actual compile/link/ELF, HAP loading, pixel/color/orientation/alpha/scaling, resource retirement, and phone behavior still need to be verified separately on the local machine. Host passing does not mean these target steps pass.

Repository references: `runtime/ohos/node/BUILD.md`, `runtime/ohos/node/build-node.py`, `runtime/ohos/node/build-runtimes.py`, `runtime/ohos/native/loader/build-loader.py`, and `runtime/ohos/native/build-hap-libs.py`, all read-only and unchanged. CMake 3.20 official documentation states support for using OBJECT lists, COMMAND_EXPAND_LISTS, and Ninja DEPFILE in OUTPUT custom commands; this documentation basis is not evidence from this round's configure:

- https://cmake.org/cmake/help/v3.20/command/add_custom_command.html
- https://cmake.org/cmake/help/v3.20/manual/cmake-buildsystem.7.html#object-libraries
