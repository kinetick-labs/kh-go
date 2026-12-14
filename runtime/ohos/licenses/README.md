# Third-party notices for OpenHarmony pinned dependencies

This directory accompanies the root `THIRD_PARTY_NOTICES.md`. Below are the results of collecting original notices and license texts. **Two items are still explicitly BLOCKED, and this cannot be used to claim that the HAP license check has passed.** License fields are listed according to each package's actual declarations; extra declarations inside a package are registered separately and are not overridden by the top-level declaration.

## Pinned scope and versions

The runtime scope is computed from just-bash 3.6.0, isomorphic-git 1.44.9, and re2js 1.3.3 in `runtime/ohos/process/package-lock.json` along non-optional dependency and non-optional peer edges, for a total of 91 package paths. Optional edges are listed separately in `manifest.json`; esbuild 0.27.3 and @esbuild/linux-x64 0.27.3 used by the actual host build are listed separately and are not counted in the 91.

This time only the direct declaration of re2js 1.3.3 was added: the 119 existing resolved package records, versions, and integrity remain unchanged. It was already installed as a pinned dependency of just-bash before the private adaptation; the OHOS private Unicode adaptation was rebuilt from this package's pinned sourcemap, without globally rewriting the original package. See `../process/README.md` and `../process/regex-src/NOTICE.md` for its change description and attribution. This directory retains re2js's complete MIT notice.

See [manifest.json](manifest.json) for the byte count, SHA-256, source package/file, and extraction range of each original document. When the original package does not include a complete notice, authors, years, or licenses are not fabricated. AUTHORS, TypeScript ThirdPartyNoticeText, run embedded notices, dual-license texts, and license comments in source are retained according to their actual source.

## 91 runtime packages

| Package | Pinned version | Package-declared license | Included original text | Status |
|---|---|---|---|---|
| `@borewit/text-codec` | 0.2.3 | MIT | [LICENSE.txt](texts/borewit--text-codec-0.2.3/LICENSE.txt) | Recorded |
| `@mixmark-io/domino` | 2.2.0 | BSD-2-Clause; also MIT in source | [LICENSE](texts/mixmark-io--domino-2.2.0/LICENSE); [ANGULAR-LICENSE.txt](texts/mixmark-io--domino-2.2.0/ANGULAR-LICENSE.txt); [declaration in original source](texts/mixmark-io--domino-2.2.0/ANGULAR-STYLE-PARSER-NOTICE.txt) | Recorded both types of notices |
| `@nodable/entities` | 3.1.0 | MIT | [UPSTREAM-LICENSE.txt](texts/nodable--entities-3.1.0/UPSTREAM-LICENSE.txt) | Recorded |
| `@tokenizer/inflate` | 0.4.1 | MIT | [LICENSE](texts/tokenizer--inflate-0.4.1/LICENSE) | Recorded |
| `@tokenizer/token` | 0.3.0 | MIT | [README-LICENSE.txt](texts/tokenizer--token-0.3.0/README-LICENSE.txt) | Recorded |
| `abort-controller` | 3.0.0 | MIT | [LICENSE](texts/abort-controller-3.0.0/LICENSE) | Recorded |
| `anynum` | 1.0.1 | MIT | [LICENSE](texts/anynum-1.0.1/LICENSE) | Recorded |
| `async-lock` | 1.4.1 | MIT | [LICENSE](texts/async-lock-1.4.1/LICENSE); [AUTHORS](texts/async-lock-1.4.1/AUTHORS) | Recorded |
| `available-typed-arrays` | 1.0.7 | MIT | [LICENSE](texts/available-typed-arrays-1.0.7/LICENSE) | Recorded |
| `base64-js` | 1.5.1 | MIT | [LICENSE](texts/base64-js-1.5.1/LICENSE) | Recorded |
| `buffer` | 6.0.3 | MIT | [LICENSE](texts/buffer-6.0.3/LICENSE); [AUTHORS.md](texts/buffer-6.0.3/AUTHORS.md) | Recorded |
| `call-bind` | 1.0.9 | MIT | [LICENSE](texts/call-bind-1.0.9/LICENSE) | Recorded |
| `call-bind-apply-helpers` | 1.0.2 | MIT | [LICENSE](texts/call-bind-apply-helpers-1.0.2/LICENSE) | Recorded |
| `call-bound` | 1.0.4 | MIT | [LICENSE](texts/call-bound-1.0.4/LICENSE) | Recorded |
| `clean-git-ref` | 2.0.1 | Apache-2.0 | [official standard full text](texts/clean-git-ref-2.0.1/APACHE-2.0.txt); [actual author/license fields](texts/clean-git-ref-2.0.1/PACKAGE-DECLARATIONS.txt) | Declaration, standard terms, and actual attribution registered |
| `commander` | 6.2.1 | MIT | [LICENSE](texts/commander-6.2.1/LICENSE) | Recorded |
| `crc-32` | 1.2.2 | Apache-2.0 | [LICENSE](texts/crc-32-1.2.2/LICENSE) | Recorded |
| `debug` | 4.4.3 | MIT | [LICENSE](texts/debug-4.4.3/LICENSE) | Recorded |
| `decompress-response` | 6.0.0 | MIT | [license](texts/decompress-response-6.0.0/license) | Recorded |
| `define-data-property` | 1.1.4 | MIT | [LICENSE](texts/define-data-property-1.1.4/LICENSE) | Recorded |
| `diff` | 8.0.4 | BSD-3-Clause | [LICENSE](texts/diff-8.0.4/LICENSE) | Recorded |
| `diff3` | 0.0.3 | MIT | [diff3.js-LICENSE.txt](texts/diff3-0.0.3/diff3.js-LICENSE.txt); [onp.js-LICENSE.txt](texts/diff3-0.0.3/onp.js-LICENSE.txt) | Recorded |
| `dunder-proto` | 1.0.1 | MIT | [LICENSE](texts/dunder-proto-1.0.1/LICENSE) | Recorded |
| `es-define-property` | 1.0.1 | MIT | [LICENSE](texts/es-define-property-1.0.1/LICENSE) | Recorded |
| `es-errors` | 1.3.0 | MIT | [LICENSE](texts/es-errors-1.3.0/LICENSE) | Recorded |
| `es-object-atoms` | 1.1.2 | MIT | [LICENSE](texts/es-object-atoms-1.1.2/LICENSE) | Recorded |
| `event-target-shim` | 5.0.1 | MIT | [LICENSE](texts/event-target-shim-5.0.1/LICENSE) | Recorded |
| `events` | 3.3.0 | MIT | [LICENSE](texts/events-3.3.0/LICENSE) | Recorded |
| `fast-xml-builder` | 1.3.1 | MIT | [LICENSE](texts/fast-xml-builder-1.3.1/LICENSE) | Recorded |
| `fast-xml-parser` | 5.11.2 | MIT | [LICENSE](texts/fast-xml-parser-5.11.2/LICENSE) | Recorded |
| `file-type` | 21.3.4 | MIT | [license](texts/file-type-21.3.4/license) | Recorded |
| `for-each` | 0.3.5 | MIT | [LICENSE](texts/for-each-0.3.5/LICENSE) | Recorded |
| `function-bind` | 1.1.2 | MIT | [LICENSE](texts/function-bind-1.1.2/LICENSE) | Recorded |
| `get-intrinsic` | 1.3.0 | MIT | [LICENSE](texts/get-intrinsic-1.3.0/LICENSE) | Recorded |
| `get-proto` | 1.0.1 | MIT | [LICENSE](texts/get-proto-1.0.1/LICENSE) | Recorded |
| `gopd` | 1.2.0 | MIT | [LICENSE](texts/gopd-1.2.0/LICENSE) | Recorded |
| `guarded-fetch` | 0.1.3 | Apache-2.0 | [LICENSE](texts/guarded-fetch-0.1.3/LICENSE) | Recorded |
| `has-property-descriptors` | 1.0.2 | MIT | [LICENSE](texts/has-property-descriptors-1.0.2/LICENSE) | Recorded |
| `has-symbols` | 1.1.0 | MIT | [LICENSE](texts/has-symbols-1.1.0/LICENSE) | Recorded |
| `has-tostringtag` | 1.0.2 | MIT | [LICENSE](texts/has-tostringtag-1.0.2/LICENSE) | Recorded |
| `hasown` | 2.0.4 | MIT | [LICENSE](texts/hasown-2.0.4/LICENSE) | Recorded |
| `ieee754` | 1.2.1 | BSD-3-Clause | [LICENSE](texts/ieee754-1.2.1/LICENSE) | Recorded |
| `ignore` | 5.3.2 | MIT | [LICENSE-MIT](texts/ignore-5.3.2/LICENSE-MIT) | Recorded |
| `inherits` | 2.0.4 | ISC | [LICENSE](texts/inherits-2.0.4/LICENSE) | Recorded |
| `ini` | 6.0.0 | ISC | [LICENSE](texts/ini-6.0.0/LICENSE) | Recorded |
| `ipaddr.js` | 2.2.0 | MIT | [LICENSE](texts/ipaddr.js-2.2.0/LICENSE) | Recorded |
| `is-callable` | 1.2.7 | MIT | [LICENSE](texts/is-callable-1.2.7/LICENSE) | Recorded |
| `is-typed-array` | 1.1.15 | MIT | [LICENSE](texts/is-typed-array-1.1.15/LICENSE) | Recorded |
| `is-unsafe` | 2.0.2 | MIT | [LICENSE](texts/is-unsafe-2.0.2/LICENSE) | Recorded |
| `isarray` | 2.0.5 | MIT | [LICENSE](texts/isarray-2.0.5/LICENSE) | Recorded |
| `isomorphic-git` | 1.44.9 | MIT | [LICENSE.md](texts/isomorphic-git-1.44.9/LICENSE.md); [index.umd.min.js.LICENSE.txt](texts/isomorphic-git-1.44.9/models/index.umd.min.js.LICENSE.txt); [index.umd.min.js.LICENSE.txt](texts/isomorphic-git-1.44.9/managers/index.umd.min.js.LICENSE.txt); [IS-GIT-REF-NAME-VALID-NOTICE.txt](texts/isomorphic-git-1.44.9/IS-GIT-REF-NAME-VALID-NOTICE.txt); [ZENFS-NOTICE.txt](texts/isomorphic-git-1.44.9/ZENFS-NOTICE.txt) | Recorded; additionally contains an LGPL fragment |
| `just-bash` | 3.6.0 | Apache-2.0; actual bundle contains other licenses | [LICENSE](texts/just-bash-3.6.0/LICENSE); [Angular bundled notice](texts/just-bash-3.6.0/ANGULAR-BUNDLED-NOTICE.txt) | Recorded; CPython notice unresolved |
| `math-intrinsics` | 1.1.0 | MIT | [LICENSE](texts/math-intrinsics-1.1.0/LICENSE) | Recorded |
| `mimic-response` | 3.1.0 | MIT | [license](texts/mimic-response-3.1.0/license) | Recorded |
| `minimist` | 1.2.8 | MIT | [LICENSE](texts/minimist-1.2.8/LICENSE) | Recorded |
| `minimisted` | 2.0.1 | MIT declared | [actual author/license fields](texts/minimisted-2.0.1/PACKAGE-DECLARATIONS.txt) | Corresponding complete copyright/license notice still BLOCKED |
| `modern-tar` | 0.7.7 | MIT | [LICENSE](texts/modern-tar-0.7.7/LICENSE) | Recorded |
| `ms` | 2.1.3 | MIT | [license.md](texts/ms-2.1.3/license.md) | Recorded |
| `once` | 1.4.0 | ISC | [LICENSE](texts/once-1.4.0/LICENSE) | Recorded |
| `pako` | 1.0.11 | (MIT AND Zlib) | [LICENSE](texts/pako-1.0.11/LICENSE); [ZLIB-NOTICE.txt](texts/pako-1.0.11/ZLIB-NOTICE.txt) | Recorded |
| `papaparse` | 5.7.0 | MIT | [LICENSE](texts/papaparse-5.7.0/LICENSE) | Recorded |
| `path-expression-matcher` | 1.6.2 | MIT | [LICENSE](texts/path-expression-matcher-1.6.2/LICENSE) | Recorded |
| `pify` | 4.0.1 | MIT | [license](texts/pify-4.0.1/license) | Recorded |
| `possible-typed-array-names` | 1.1.0 | MIT | [LICENSE](texts/possible-typed-array-names-1.1.0/LICENSE) | Recorded |
| `process` | 0.11.10 | MIT | [LICENSE](texts/process-0.11.10/LICENSE) | Recorded |
| `re2js` | 1.3.3 | MIT | [LICENSE](texts/re2js-1.3.3/LICENSE) | Recorded |
| `readable-stream` | 4.8.0 | MIT | [LICENSE](texts/readable-stream-4.8.0/LICENSE) | Recorded |
| `run` | 2.1.3 | Apache-2.0 | [LICENSE](texts/run-2.1.3/LICENSE); [THIRD_PARTY_NOTICES.md](texts/run-2.1.3/THIRD_PARTY_NOTICES.md) | Recorded |
| `safe-buffer` | 5.2.1 | MIT | [LICENSE](texts/safe-buffer-5.2.1/LICENSE) | Recorded |
| `seek-bzip` | 2.0.0 | MIT | [LICENSE](texts/seek-bzip-2.0.0/LICENSE) | Recorded |
| `set-function-length` | 1.2.2 | MIT | [LICENSE](texts/set-function-length-1.2.2/LICENSE) | Recorded |
| `sha.js` | 2.4.12 | (MIT AND BSD-3-Clause) | [LICENSE](texts/sha.js-2.4.12/LICENSE); [SHA1-NOTICE.txt](texts/sha.js-2.4.12/SHA1-NOTICE.txt) | Recorded |
| `simple-concat` | 1.0.1 | MIT | [LICENSE](texts/simple-concat-1.0.1/LICENSE) | Recorded |
| `simple-get` | 4.0.1 | MIT | [LICENSE](texts/simple-get-4.0.1/LICENSE) | Recorded |
| `smol-toml` | 1.9.1 | BSD-3-Clause | [LICENSE](texts/smol-toml-1.9.1/LICENSE) | Recorded |
| `sprintf-js` | 1.1.3 | BSD-3-Clause | [LICENSE](texts/sprintf-js-1.1.3/LICENSE) | Recorded |
| `sql.js` | 1.15.2 | MIT | [LICENSE](texts/sql.js-1.15.2/LICENSE); [AUTHORS](texts/sql.js-1.15.2/AUTHORS) | Recorded |
| `string_decoder` | 1.3.0 | MIT | [LICENSE](texts/string_decoder-1.3.0/LICENSE) | Recorded |
| `strnum` | 2.5.1 | MIT | [LICENSE](texts/strnum-2.5.1/LICENSE) | Recorded |
| `strtok3` | 10.6.3 | MIT | [LICENSE.txt](texts/strtok3-10.6.3/LICENSE.txt) | Recorded |
| `to-buffer` | 1.2.2 | MIT | [LICENSE](texts/to-buffer-1.2.2/LICENSE) | Recorded |
| `token-types` | 6.1.2 | MIT | [LICENSE.txt](texts/token-types-6.1.2/LICENSE.txt) | Recorded |
| `turndown` | 7.2.4 | MIT | [LICENSE](texts/turndown-7.2.4/LICENSE) | Recorded |
| `typed-array-buffer` | 1.0.3 | MIT | [LICENSE](texts/typed-array-buffer-1.0.3/LICENSE) | Recorded |
| `typescript` | 5.9.3 | Apache-2.0 | [LICENSE.txt](texts/typescript-5.9.3/LICENSE.txt); [ThirdPartyNoticeText.txt](texts/typescript-5.9.3/ThirdPartyNoticeText.txt) | Recorded |
| `uint8array-extras` | 1.6.0 | MIT | [license](texts/uint8array-extras-1.6.0/license) | Recorded |
| `undici` | 7.29.0 | MIT | [LICENSE](texts/undici-7.29.0/LICENSE); [LICENSE](texts/undici-7.29.0/lib/web/fetch/LICENSE) | Recorded |
| `which-typed-array` | 1.1.24 | MIT | [LICENSE](texts/which-typed-array-1.1.24/LICENSE) | Recorded |
| `wrappy` | 1.0.2 | ISC | [LICENSE](texts/wrappy-1.0.2/LICENSE) | Recorded |
| `xml-naming` | 0.3.0 | MIT | [LICENSE](texts/xml-naming-0.3.0/LICENSE) | Recorded |
| `yaml` | 2.9.1 | ISC | [LICENSE](texts/yaml-2.9.1/LICENSE) | Recorded |

## Build tools

| Component | Version | Source and full text | Scope |
|---|---|---|---|
| esbuild | 0.27.3 | [texts/esbuild-0.27.3/LICENSE.md](texts/esbuild-0.27.3/LICENSE.md); Copyright (c) 2020 Evan Wallace; MIT | Used by host build |
| @esbuild/linux-x64 | 0.27.3 | MIT from the same esbuild release; reuse the complete text in the row above | Platform binary actually installed for this Linux x64 host; does not claim that all optional platform packages or the final HAP contain it |

## Content embedded in packages

`@mixmark-io/domino@2.2.0/lib/style_parser.js` retains a Google LLC / MIT-style license header and explicitly points to Angular commit `92e41e9cb417223d9888a4c23b4c0e73188f87d0`. just-bash's `dist/bin/chunks/chunk-DTGQQKI2.js` also actually contains this declaration. Here we include the original license blocks of the two distribution files and the [full MIT text](texts/mixmark-io--domino-2.2.0/ANGULAR-LICENSE.txt) for that exact Angular commit; its Copyright (c) 2010-2022 Google LLC. comes from the upstream original text. The complete source summary, byte ranges, and versions are in the manifest; the top-level BSD declaration of domino is not used to override the MIT in the source.

This inventory verifies pinned upstream packages and identified embedded sources, and does not claim to have exhausted the licenses of all source files. If an OH private build modifies just-bash, that build must separately pin inputs/outputs, retain the original LICENSE and bundled notices, and mark the modifications; the original package digest here does not purport to be the digest of the modified artifact.

isomorphic-git 1.44.9's Node entry `index.cjs` explicitly contains a fragment copied from @zenfs/core/path, with SPDX `LGPL-3.0-or-later` and copyright line James Prevett and other ZenFS contributors; this code is not only in a browser fallback file. Here we retain the original notice, the upstream Windows adaptation note, and the full texts of GNU official [LGPL 3.0](texts/GNU-LGPL-3.0/LGPL-3.0.txt) and the [GPL 3.0](texts/GNU-GPL-3.0/GPL-3.0.txt) it references. The corresponding source is located at `src/utils/join.js` in isomorphic-git release commit `86df2db391962c8690a7550c6887ca0e87798542`, with SHA-256 `748dfaa1d7b2871912c447b0cd8616d083d22e52a0c62d43de81c5b45096c242`. These facts cannot be replaced by the top-level `MIT` field; source provision for the final distribution and other applicable requirements still need to be checked against the actual artifacts.

The original comment on `isValidRef` in the same package also declares `is-git-ref-name-valid`, MIT, Copyright © Vincent Weevers; the notice is included as-is, without inferring a year. pako is MIT **and** Zlib; sha.js is MIT **and** BSD-3-Clause; the respective author notices in the two source files of diff3 are both retained, and it is not acceptable to show only one license or one author.

run 2.1.3's complete THIRD_PARTY_NOTICES contains the authors and full MIT text for devalue 5.8.2, quickjs-wasi 3.6.0, and QuickJS; TypeScript's complete ThirdPartyNoticeText is also retained. Disabling these commands or not calling them does not prove that the actually distributed bytes no longer exist.

## Standard terms and actual attribution

The exact `package.json` of clean-git-ref has declared Apache-2.0; this time the unmodified standard full text was collected from the [Apache official site](https://www.apache.org/licenses/LICENSE-2.0.txt), and the author field `Eli White <github@eli-white.com>` and the license field were retained verbatim. The three actually distributed files README, lib/index.js, and package.json were each checked against their digests and existing declarations; the distributed package does not include a NOTICE. Apache §4(a) requires providing a copy of the license with distribution, §4(c) requires retaining applicable existing notices; the NOTICE retention obligation in §4(d) is conditioned on the original work including a NOTICE. The source of the standard terms and the source of the actual package attribution are recorded separately in the inventory; no copyright line or year is created that is not in the original text.

The first version directly listed the absence of a standalone LICENSE/NOTICE as a registration blocker for that package, which was too broad; this version removes that item after adding the full text and actual attribution. Obligations for the final artifact and modified files still need to be checked against actual content.

## Evidence not yet closed

| Item | Evidence obtained | Missing evidence and conditions for conclusion |
|---|---|---|
| minimisted 2.0.1 | MIT declaration, README, and actual author/license fields retained; file tree of exact gitHead `95fdfb8d6efb9546c1117854fe3a58105f6332ce` | Corresponding complete copyright/license notice has not yet been obtained; do not say the license name is unknown, and do not turn the author field into a speculative copyright line. Obtain the corresponding original text, or have the mainline explicitly register an alternative basis, or approve exclusion/replacement and then verify the final artifact. |
| just-bash's CPython/Emscripten vendor | `just-bash@3.6.0`, commit `7537a260e38648e8998db7a95504102ad80b0194`; the Git blobs for python.cjs/python313.zip are identical, the LFS SHA-256 for python.wasm is identical; the binary is observably 3.13.2-dirty | The actual dirty source revision, toolchain, and complete license compilation of embedded components are still missing. The generic CPython 3.13.2 LICENSE cannot stand in for the complete notice of this custom build. The corresponding materials need to be obtained, or O2 must exclude these files and prove the final HAP does not contain them. |

## Distribution and trimming boundaries

No final HAP was created or run this time. The as-is license files and inclusion inventory do not equal fulfillment of applicable source code obligations such as GPL/LGPL; nor do they mean that the license UI in APK/HAP already includes these files. Android assets and UI were not modified this time. O2 should use this directory as input for OHOS release verification, record actual packaging paths/digests, and stop the conclusion of `licenses complete` for items that are still unresolved.

The independent shadow trimming experiment only proved that one set of tests for the existing registration commands can run after removing TypeScript/sql.js/CPython; it did not modify shared node_modules or packaging configuration; a real query with the original ESM sqlite3 succeeds, and after trimming it will clearly fail due to missing sql.js. Therefore these deletions can only be candidates under the current feature-disabled configuration and cannot be unconditionally applied to all just-bash APIs.
