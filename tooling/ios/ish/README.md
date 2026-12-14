# tooling/ios/ish

Build the optional iOS Linux guest kernel `DshGuest.framework` (pinned upstream `OpenMinis/ish-arm64`; for attribution and license files, see [LICENSE.txt](LICENSE.txt) and [SOURCE.txt](SOURCE.txt) in the same directory; **both are packaged and verified by the build script and must not be deleted**). For the N-API bridge contract, see [../../../runtime/ios/guest/native/README.md](../../../runtime/ios/guest/native/README.md).

## Build command (macOS + Xcode)

```sh
brew install meson ninja llvm lld
export PATH="$(brew --prefix llvm)/bin:$(brew --prefix lld)/bin:$PATH"

tooling/ios/build-ish.sh iphoneos app/ios/Engine/build/iphoneos/guest
tooling/ios/build-ish.sh iphonesimulator app/ios/Engine/build/iphonesimulator/guest

# Run tooling/ios/prepare-engine.sh first to prepare NodeMobile headers
tooling/ios/build-guest-addon.sh iphoneos app/ios/Engine/build/iphoneos/guest
tooling/ios/build-guest-addon.sh iphonesimulator app/ios/Engine/build/iphonesimulator/guest
```

- `build.py` first validates the archive path before extracting (only regular files/directories allowed), applies `build.patch` and `job-runtime.patch` in sequence, and outputs an unsigned `DshGuest.framework` (including `LICENSE.txt`, `SOURCE.txt`, `iSH-LICENSE.md`, `iSH-LICENSE.IOS`, and copies of the patches).

## Guest DNS preparation boundaries

- The pinned Alpine minirootfs includes CA certificates but has no `/etc/resolv.conf`. Before each serial task starts and before mounting the workspace, the Apple-side C backend snapshots the numeric IPv4/IPv6 nameservers of the current system default resolver via the public `libresolv` API (linked with `-lresolv`), and writes them to `resolv.conf` through fakefs (preserving database metadata).
- It only reflects the default resolver, does not cover split-DNS/VPN fine-grained routing, scoped IPv6, or non-standard ports, and does not hardcode public DNS; when no server is available, it writes a comment placeholder and allows offline tasks to continue running.

## Offline regression verification

```sh
python3 tooling/ios/ish/test-build.py
python3 tooling/ios/ish/test-extract.py
python3 tooling/ios/ish/test-host-path-bounds.py
```
