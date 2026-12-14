# Generating Remote Pairing records for KH Go on Windows

Verification date: 2026-11-07. This document checks the pinned source, official release metadata, and actually downloaded and verified the Windows CLI ZIP; **pairing was not performed on Windows or iPhone, so it cannot be marked as a real-device PASS**. After the operation, you still need to complete import and connection checks in KH Go.
The steps in KH Go target builds that have integrated the UI contract for this round's pairing import/save method; this document itself does not prove that the mainline settings page has completed this wiring, nor does it replace final App acceptance.

This CoreDevice / RSD route in KH Go accepts `RpPairingFile`, i.e. a **Remote Pairing** record. The **Lockdown** record created by clicking "Trust this computer" over USB is the prerequisite trust relationship for generating a remote record; they are not the same kind of file. Do not rename an ordinary `UDID.plist`, an iTunes backup file, or Apple ID credentials and treat it as a remote record. The pinned CLI's `rppairing pair` creates the required record via USB CoreDeviceProxy; the global `--pairing-file` is the input to another TCP/Lockdown provider route, not the output parameter here. [1], [2]

## 1. Prepare Windows and iPhone

1. On a trusted Windows computer, install Apple's iTunes and its mobile device components. This is the Windows prerequisite specified by the pinned `idevice_pair` README. Apple currently also provides the Apple Devices App; the fact that it can recognize the phone does not mean this guide has verified that combination's compatibility with third-party usbmuxd clients. If you encounter problems, first check against the prerequisites of the selected tool. [3], [4]
2. Connect with a USB cable that supports data transfer, unlock the iPhone, and stay on the Home screen. The user handles system confirmations such as the "Trust" prompt and device passcode on the computer and iPhone themselves. First confirm that the phone appears normally in Apple Devices / iTunes. Do not send the passcode, pairing PIN, or record contents to the model. [4]
3. On the computer, choose a temporary directory that only you manage and that does not have cloud sync actively enabled, and save the record there. The example later uses `%LOCALAPPDATA%\DSH-Pairing`. The record contains a private key; do not put it in code repositories, tickets, chat attachments, logs, screenshots, or diagnostic bundles. Importing into KH Go will not delete the original copies that already exist on the computer and in the file provider for you.

The Apple USB service here and the VPN / tunnel routing used by the phone itself are different prerequisites. A successfully generated file on Windows does not automatically configure the VPN on the iPhone, nor does it prove that DDI or input services are available.

## 2. Recommended steps: generate over USB with the pinned CLI

### Download and verify

Download [`idevice-tools-windows-v0.1.68.zip`][6] from the official [idevice v0.1.68 release][5]; do not get programs from unknown repackaging sites. The ZIP actually downloaded in this round is 4,379,786 bytes, and its SHA256 matches the digest of the GitHub release asset:

```text
1c15e627652db1bc7c68f3d32675be07238b75282b510cd5828e9f4bec692a2f
```

In PowerShell, verify the ZIP you downloaded yourself:

```powershell
Get-FileHash .\idevice-tools-windows-v0.1.68.zip -Algorithm SHA256
```

Extract to, for example, `C:\Tools\idevice-v0.1.68`. The official ZIP actually contains `idevice-tools.exe`, `idevice_id.exe`, `pair_host.exe`, `pair_apple_tv.exe`, and `iproxy.exe`; this guide only needs the first two. The release tag corresponds to commit `d32c8189c51c2789496b0768039419c3705498c3`. Among these, the CLI's `main.rs`, `rppairing.rs`, and `tools/Cargo.toml` have been compared byte-for-byte and are identical to these three files in KH Go's pinned dependency commit `3854a5df4a5a6dee71ffce4d8befc2ea356a8065`.
This comparison only proves that the command definitions and these files are identical; it is not verification of the entire dependency tree or of running on Windows.

### Select the device and specify the output file

Open PowerShell in the extracted directory:

```powershell
Set-Location C:\Tools\idevice-v0.1.68
$env:RUST_LOG = 'off'
.\idevice-tools.exe --version
.\idevice_id.exe
```

The last command lists the devices seen by usbmuxd; take the target iPhone's UDID from it yourself. `idevice_id.exe` without `-l` lists devices and then exits; in this version, `-l` keeps listening continuously rather than listing once. Turning off log levels only suppresses tracing; the tool itself may still output status and errors, so do not publish the entire output.

The following `Replace with the target device UDID` must be replaced by the user; the output must be a new file that **does not yet exist**, to prevent a file left over from last time from being mistaken for a successful pairing this time:

```powershell
$deviceUDID = 'Replace with the target device UDID'
$pairingDir = Join-Path $env:LOCALAPPDATA 'DSH-Pairing'
New-Item -ItemType Directory -Force -Path $pairingDir | Out-Null
$pairingOut = Join-Path $pairingDir 'dsh-remote-pairing.plist'
if (Test-Path -LiteralPath $pairingOut) {
  throw 'Output file already exists; choose a new file name and run again.'
}
& .\idevice-tools.exe --udid $deviceUDID rppairing pair 'DSH-Windows' $pairingOut
if (-not (Test-Path -LiteralPath $pairingOut -PathType Leaf)) {
  throw 'No new record was generated; do not continue with import.'
}
$pairingSize = (Get-Item -LiteralPath $pairingOut).Length
if ($pairingSize -le 0 -or $pairingSize -gt 65536) {
  throw 'The record size does not meet DSH's import limit.'
}
```

`DSH-Windows` is the computer's display name, and the last **positional argument** is the full output path; do not change it to a
nonexistent `--output` argument. Keep the phone unlocked, and have the user confirm according to the on-screen prompt. The success path
will show a saved-successfully status. The above size check only prevents empty files or obviously incorrect input; the actual
format, key correspondence, and connection validity are still verified by the KH Go import and connection checks.[1]

**Two limitations already confirmed from the source code:** In this version, several failure branches of `rppairing pair` only print
an error and then return, so `$LASTEXITCODE == 0` alone is not sufficient to prove success; in this version,
`rppairing tunnel <file>` ignores that optional file argument and establishes a USB tunnel,
so it cannot be used to prove that the exported Remote Pairing record is valid. Do not use these results in place of real pairing verification after import.[1], [2]

## 3. Optional graphical tool: first understand the fixed version's automatic actions

Official [`idevice_pair v1.1.0`][7] provides a Windows x86_64 executable; the pinned source commit is
`0f8b8d1d1e3b5afba6e5961f3af6872b2b98d8d0`. The GitHub release API gives
`idevice_pair--windows-x86_64.exe` as 40,419,840 bytes, with digest:

```text
a47bc9ef999d086b402fb2c9b3bd9cbed6fceb8718ad36b098b5ed32abbbe53b
```

What is recorded here is official release metadata; **this round did not download or execute this EXE**. The Windows ARM64 and x86_64 emulation combinations have also not been verified.

Before starting, you should know: after selecting a device, this pinned version automatically attempts to enable wireless debugging over the USB connection; if it queries and finds no developer image, it also automatically attempts to mount its built-in Personalized DDI. When there is only one device, the app automatically selects it. These actions occur in the `Inspect` path, so do not treat it as a purely read-only check; it also does not follow KH Go's rule for this round that "the user must explicitly click mount." If you do not want these automatic actions, use the CLI USB steps earlier. [8], [9]

If you accept these automatic actions, the GUI steps are:

1. Download from the official release and run it, connect and unlock the phone, and select the correct device.
2. In **Pairing file**, select **Remote pairing**, and for the USB path click **Create**. Do not select Lockdown. Necessary trust prompts must be confirmed by the user on the device.
3. Click **Validate**; in this pinned version, the Remote path actually calls pair-verify, and only when it shows **Works** does it mean the tool has completed this check. It still does not prove that KH Go's VPN route is reachable.
4. Click **Save to file...** and manually choose the private directory mentioned above. The default Remote file name is `pairingFile.plist`; you can change it to a new, easily identifiable file name.
5. Use KH Go's import entry point to complete the next section. The third-party tool's "Send to an app" list is not KH Go's import contract; do not stuff files into the KH Go container yourself. The tool's **Contents** displays the raw record, so do not screenshot or copy that area into diagnostic materials. [3], [10], [11]

## 4. Import into this iPhone and choose the save method yourself

Using a trusted file transfer method you already have, send the `.plist` to a location accessible to the iPhone system file picker; this guide does not add an upload service or transfer credentials on the user's behalf. Open KH Go's phone control settings, use the entry point for importing a pairing record, select this file, and then let the user explicitly choose: [12]

| Option | Save semantics implemented in this round |
| --- | --- |
| Remember on this phone | Use `WhenPasscodeSetThisDeviceOnly` with sync disabled; requires the device to have a passcode and does not sync with backups or iCloud Keychain. If there is no device passcode or writing fails, do not silently downgrade. |
| Use only once | Keep it only within the current App process; after the process exits, it must be imported again; it will not secretly leave behind an old "remembered" record that can be restored on the next launch. |

The original file accepted by the App is at most 64 KiB; it checks the plist format, 32-byte public/private keys, key correspondence, identifier, and optional `alt_irk`, then normalizes it. **A successful import only means the record structure is valid**. Keep the phone unlocked, run connection checks in KH Go, and inspect the actual status of VPN/pairing/Lockdown/developer services separately; when DDI is needed, explicitly approve download and mount. Ordinary checks do not automatically mount.
This step also does not authorize taps, input, photo library, or file access; those still require their respective switches and actual invocation approval.

Apple explains, for the specific `WhenPasscodeSetThisDeviceOnly` category, the semantics of not being backed up, not syncing, and becoming invalid after the device passcode is removed; you cannot call every category whose name contains `ThisDeviceOnly` "not included in backups." [13] KH Go's revoke entry point deletes the record held by this App and invalidates its current use, which is not the same as revoking USB trust on the computer side; management of computer trust follows Apple's system steps. [4]

## 5. Boundaries of iOS 26.x / 27 and DDI

| Situation | Source-supported practice and limitations |
| --- | --- |
| First-time record generation on iOS 26.x | Use the USB route above; the pinned `idevice_pair` README states the USB Remote Pairing minimum as iOS 17.4. This document has not verified individual 26.x minor versions. |
| iOS 27 device actively initiates first-time pairing on the local network | The pinned GUI's **Pair over Wi-Fi** and the CLI's `pair_host.exe` have this route; the computer and device must be on the same network and able to discover mDNS. The device selects the computer and enters the PIN displayed by the tool; this must be done by the user themselves. Windows firewall/network conditions and the real-device flow have not been tested, so USB remains this guide's preferred option. |
| Device is seen over Wi-Fi after USB trust has already been established | This is a different situation from "first-time pairing with no USB at all"; it cannot be used to claim that 26.x supports the iOS 27 device-initiated pairing flow. |
| Pairing succeeds but developer services are unavailable | Separately check Developer Mode, routing, DDI, and device version/chip matching; re-exporting the file is not a general fix for these problems. |
| XCTest enhancement | This document only covers pairing file generation; it does not generate, sign, or install xctrunner; for enhancement mode, prepare according to its own installation guide. |

If maintainers want to verify iOS 27 CLI device-initiated pairing, the command shape corresponding to the pinned source is:

```powershell
.\pair_host.exe --name 'DSH-Windows' --out $pairingOut
```

Continue to follow the earlier constraint that "the output file must not exist." It listens for and advertises a pairable computer, and displays the PIN after the device selects it. The current program generates a new host identity on each start; do not claim that the same discovery state is retained after closing the program. GUI wireless onboarding records are kept within the tool process and must be saved to a file before exit. The above is a capability description from the pinned source/README, **not a record of actual testing on Windows 27**. [3], [14]

This round's KH Go DDI policy is also not equivalent to "after iOS 17, everything uses one kind of image": only when the iOS major is at least 27 and the service explicitly provides `CryptexInstall` should the pinned Cryptex asset be selected; other routes require the Personalized manifest to match the board/chip, and if the service or identity does not support it, it is rejected. This is a conservative source-code policy, not a compatibility commitment for all 26.x / 27 devices. Windows GUI v1.1.0's built-in Personalized mount logic cannot replace this judgment. [9], [12]

## 6. Evidence still needed for mainline acceptance

The acceptance status of this document is **source and release artifacts checked; Windows / iPhone real-device testing pending**. The next round of real verification should at least record: Windows version/architecture, pinned tool version, Apple driver or service version, iPhone/iOS version; generate a new file and complete KH Go import and actual pairing checks; separately verify the process-restart behavior of "Remember" and "Use only once." Record only the phase, stable error codes, and success/failure; do not collect pairing contents, private keys, PINs, clipboard data, or complete tool debug logs.

## References

- CLI commands, providers, and the iOS 27 host route: pinned source [1], [2], [14].
- Windows official release and the actually verified CLI ZIP: [5], [6], [7].
- GUI requirements, automatic actions, validation, and saving: [3], [8], [9], [10], [11].
- Apple's device trust and keychain category descriptions: [4], [13].
- This round's KH Go native contract and unverified scope: [12].

[1]: https://github.com/jkcoxson/idevice/blob/3854a5df4a5a6dee71ffce4d8befc2ea356a8065/tools/src/rppairing.rs
[2]: https://github.com/jkcoxson/idevice/blob/3854a5df4a5a6dee71ffce4d8befc2ea356a8065/tools/src/main.rs
[3]: https://github.com/jkcoxson/idevice_pair/blob/0f8b8d1d1e3b5afba6e5961f3af6872b2b98d8d0/README.md
[4]: https://support.apple.com/en-gb/109054
[5]: https://github.com/jkcoxson/idevice/releases/tag/v0.1.68
[6]: https://github.com/jkcoxson/idevice/releases/download/v0.1.68/idevice-tools-windows-v0.1.68.zip
[7]: https://github.com/jkcoxson/idevice_pair/releases/tag/v1.1.0
[8]: https://github.com/jkcoxson/idevice_pair/blob/0f8b8d1d1e3b5afba6e5961f3af6872b2b98d8d0/src/backend/worker.rs
[9]: https://github.com/jkcoxson/idevice_pair/blob/0f8b8d1d1e3b5afba6e5961f3af6872b2b98d8d0/src/backend/ddi.rs
[10]: https://github.com/jkcoxson/idevice_pair/blob/0f8b8d1d1e3b5afba6e5961f3af6872b2b98d8d0/src/backend/pairing.rs
[11]: https://github.com/jkcoxson/idevice_pair/blob/0f8b8d1d1e3b5afba6e5961f3af6872b2b98d8d0/src/ui/device_page.rs
[12]:../phone-self-runner/README.md
[13]: https://support.apple.com/en-nz/guide/security/secb0694df1a/web
[14]: https://github.com/jkcoxson/idevice/blob/3854a5df4a5a6dee71ffce4d8befc2ea356a8065/tools/src/pair_host.rs
