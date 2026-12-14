# Incremental updates (DSHDLT01 patches)

A new APK often changes only a few zip entries (Dart code `libapp.so`, `classes.dex`, a few resources) compared with the old version. At release time, create one patch for each of the most recent old versions; an App that has one of those versions installed downloads only the patch, uses the old APK on the phone to assemble the new APK, and installs it as usual once the SHA-256 matches. If it cannot be assembled or does not match, it always falls back to the full package.

| Part | Location |
|---|---|
| Format and reference implementation (generate with `make`, apply with `apply`) | `tooling/apk_delta.py`, tests `tooling/test_apk_delta.py` |
| Generated at release time and written into the manifest | `tooling/release_assets.py --delta-from N` (default 3), tests `tooling/test_release_assets.py` |
| Uploaded to each route and downloaded back for verification | `services/share-worker/scripts/publish-release.sh` (uploads every file listed in `SHA256SUMS`) |
| App-side patch selection, download, assembly, fallback | `app/lib/update/`, implemented according to the contract in this document |

## Format

Big-endian. A patch = an 80-byte header + a sequence of operations; the operations write out the target file in order from first to last:
```text
Header "DSHDLT01" (8 bytes) old APK SHA-256 (32) new APK SHA-256 (32) u64 new APK length
0x01 COPY u64 offset in old APK u64 length copy this segment from the old APK
0x02 DATA u64 length followed by that many bytes write out as-is
0x00    END
```

- COPY ranges in the old APK can be in any order and can repeat; adjacent operations of the same kind are already merged (there will not be two consecutive DATA operations, nor two COPY operations that are contiguous in the old APK).
- Nothing after END is read.
- The result must be **exactly** the length and SHA-256 in the header, otherwise the entire result is discarded.

## How to generate (`apk_delta.py make BASE NEW OUT`)

Works by zip entry and uses only the standard library (runs under `python3 -I`):

1. Read the central directories of the two APKs; where each entry's compressed data starts is determined by the local file header (zipalign pads the extra field in the local header, which differs from the central directory).
2. For each entry in the new APK: if the old APK has an entry with the same name, and the CRC-32, compressed size, and compression method are all the same, **then compare the compressed data byte by byte**; if identical, COPY that segment from the old APK.
3. Everything else in the new APK is DATA: local file headers, changed entries, the APK Signing Block, the central directory, the EOCD, and gaps between entries.
4. Before writing the patch, apply it once; write to disk only if the result matches the new APK's SHA-256.

COPY's correctness does not depend on understanding the zip structure: as long as that segment of the old APK and this segment of the new APK are byte-identical, the result will be correct; the structure is only used to find candidate ranges.

When `release_assets.py` generates `dist/`:

- `gh release list` takes the latest N published releases (excluding drafts and this release), and `gh release download` downloads each release's arm64 APK and `SHA256SUMS` to `~/.cache/dshgo-release/apk/<tag>/`; the APK must match the `SHA256SUMS` published for that release (if the cached copy does not match, download it again). The first time, it must download N full packages (about 200 MB each, several minutes each on the release machine); after that it uses the cache. `fromVersion` is read from the old APK using `aapt2`.
- Generate `dsh-go-<new-version>-from-<old-version>-arm64.dshdelta` one by one; **keep only those below 60% of the full package**, delete the rest. The traffic saved by a patch that is 60% or more of the full package is not worth an extra path that must be maintained and can go wrong.
- Write the retained patches into `dist/`, `SHA256SUMS`, and `update.json`:
```json
"patches": {
  "arm64": [
    { "from": "<1.1.0 APK's SHA-256>", "fromVersion": "1.1.0+10201200",
      "name": "dsh-go-1.2.0-from-1.1.0-arm64.dshdelta", "size": 13278848, "sha256": "<patch's SHA-256>" }
  ]
}
```

- When there are no patches, there is no `patches` field; `--delta-from 0` does not access the network and produces no patches. Older App versions do not recognize this field and download the full package as usual.

`publish-release.sh` uploads every file listed in `SHA256SUMS` (APKs and patches) to each route and downloads each one back for verification; all three manifests (R2 `beta/update.json`, public bucket `dl.chimneys.ai/update.json`, GitHub's `update.json`) carry the same `patches`. The GitHub Release body states that `*.dshdelta` files do not need to be downloaded manually.

## App-side rules (contract)

1. **Select**: the entry in the local flavor's `patches` whose `from` equals the SHA-256 of the installed APK (`ApplicationInfo.sourceDir`). If none exists, download the full package.
2. **Address**: patches have no `url`. On every route they are in the same directory as the APK (public bucket `download/<version>/`, R2 `beta/<version>/`, GitHub Release, Hong Kong bucket `<version>/`), and are derived the same way as the APK address: replace the filename in the APK address with the patch's `name`; when the APK in the manifest also has no `url`, it is the GitHub tag + filename.
3. **Download**: resume and switch sources like the APK; after download, verify the patch itself against the manifest's `size` and `sha256`.
4. **Before applying**: the header magic is `DSHDLT01`; compute the old APK's SHA-256 now and check it equals the one in the header; check that the target SHA-256 and length in the header equal the `sha256` and `size` of the APK in the manifest.
5. **Apply**: stream-read the patch, read the old APK according to COPY, and write to a temporary file; stop immediately if the total written exceeds the target length. Only one copy buffer is needed (the reference implementation uses 1 MiB).
6. **After applying**: if both length and SHA-256 equal the target, treat it as a fully downloaded package and proceed as usual with signature pre-check and PackageInstaller installation.
7. **Fallback**: if any step above fails (not found, download failure, verification failure, cannot read old APK, unknown op, out of bounds, result mismatch), delete the patch and the partial output, **switch this update to downloading the full package**, and do not try other patches. Patches save traffic; they are not the source of correctness.
8. **Space**: both the patch and the assembled APK must fit; if they do not fit, download the full package directly.

Security is unchanged: the assembled file must equal the SHA-256 of the APK in the manifest, and the subsequent signature pre-check and system verification are not skipped at all. A tampered patch can only produce a mismatching file, which then falls back to the full package; `from` is only used to select a patch and is not trusted.

## Measured and expected sizes

Measured on the release machine (arm64 package from 1.0.7 → 1.0.8, full package 205,180,162 bytes; the 1.0.7 downloaded from GitHub matches the local copy, and the patch is the same):

| | Bytes | Share of full package |
|---|---|---|
| **Patch 1.0.7 → 1.0.8** | 175,478,829 (167.3 MiB) | 85.5%: over 60%, will not be published |
| of which runtime `assets/runtime/rootfs-arm64-v8a.tar.xz` (1.0.8 changed the runtime) | 158,284,672 | 90.2% of the patch |
| of which `lib/arm64-v8a/libapp.so` | 13,108,813 | |
| of which `classes.dex` | 3,536,553 | |
| of which `resources.arsc`, `libdartjni.so` ×3, `META-INF/` signatures, a few resources (27 entries total) | 433,798 | |
| of which local headers, Signing Block, central directory (structure) | 99,121 | |
| of which operation headers (607 COPYs) | 15,872 | |
| 607 entries copied as-is | 29,717,205 | |
| **Estimate: only Dart code changed (only `libapp.so` changed)** | ≈ 13,278,848 (12.7 MiB) | ≈ 6.5% |
| Estimate: `libapp.so` + `classes.dex` (plugins or Kotlin changed) | ≈ 16,815,401 | ≈ 8.2% |

- Estimate = compressed data of `libapp.so` (and `classes.dex`) + v1 signature files that change every time (`META-INF/MANIFEST.MF`, `CERT.SF`, about 55 KB) + structure + operation headers. Actual releases usually also include a few resources, adding tens to hundreds of KB.
- Time and memory: `make` 0.7 s, `apply` 0.3 s (files in page cache), peak memory 22 MB; reads and writes are streaming and independent of APK size.
- The runtime is **one** whole compressed `.tar.xz` (stored in the APK): if a little inside changes, the xz output differs for the entire segment, so this entry can only be retransmitted in full. Therefore, versions that change the runtime always use the full package; to make runtime updates use small patches in the future, the runtime must be split into several entries (separating the base system from frequently changing packages), which is a separate matter.

## Why use zip entries instead of bsdiff / zstd

- **Most of an APK is already compressed data** (deflate-compressed `.so` and `.dex`, and the xz runtime). If the content changes a little, almost all compressed bytes change, and running bsdiff / `zstd --patch-from` directly on the APK finds little in common; doing it well requires first decompressing, diffing the original content, then recompressing with exactly the same parameters as at build time to get a byte-for-byte identical result (this is what Google's archive-patcher does). If recompression differs by even one byte, the signature will not match; it is complex and fragile.
- **Unchanged entries are byte-identical**: for the same input, the built compressed data is identical (1.0.7 → 1.0.8 had 607 entries copied as-is). Per-entry COPY already captures the main benefit; a typical Dart release is only 6–8% of the full package.
- **No native dependency on the App side**: only two operations, COPY / DATA, in about a hundred lines of Dart or Kotlin; bsdiff needs bzip2 and JNI, while zstd requires a native library.
- **Streaming, low memory**: read the patch sequentially and read the old APK by offset; only one buffer is needed; `zstd --patch-from` must load the entire old file into memory as a dictionary, so a 200 MB APK requires a window of hundreds of MB and will be killed on low-end phones.
- **Small error surface**: it has already been applied and verified at generation time, and the App side ultimately only trusts SHA-256; the simpler the format, the less likely it is to be assembled incorrectly.
- **Cost**: when changes fall inside a large entry (such as the runtime), the patch is about as large as the full package. This is exactly the case handled by the 60% threshold: do not publish a patch; use the full package.

## Tests

`python3 -m unittest discover -s tooling -p 'test_*.py'`

- `test_apk_delta.py` (temporarily generated zip): unchanged entries → COPY, changed entries → DATA, entries reordered and then COPYed out of order according to old positions, stored vs deflated (same name and CRC but changed compression method → DATA), same header fields but different bytes → DATA, round-trip in both directions byte-for-byte identical, layout of the header and operation stream, wrong old APK rejected, corrupted / truncated / out-of-bounds / bad-magic patches error out and leave no files.
- `test_release_assets.py` (fake `gh`, no network): patch naming and manifest fields, patches at 60% or above are discarded, fetch the latest few published versions (excluding this version), use cache after one download, re-download if cache is corrupted, APK not matching that version's `SHA256SUMS` is rejected, and prompt `--delta-from 0` when `gh` fails.
- `npm run smoke:publish` (`services/share-worker`): the fake dist contains one patch; confirm it is uploaded to each route like the APK, downloaded back for verification, and appears in all three manifests.
