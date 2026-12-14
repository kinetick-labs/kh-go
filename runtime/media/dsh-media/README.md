# @ccch1mneyyy/dsh-media

KH Go host-side media generation plugin (`0.3.3`, compatible with KH Go `0.2.1-rc.4`, `0.2.2-rc.1`, and `0.3.x`, starting from `0.3.0-alpha.1`): provides image generation, one-sentence image editing, background video generation, and task recovery; secrets are kept in Host credentials, original files are written to the current workspace, and the namespace is fixed as `dsh-media`. See [docs/design/media-generation.md](../../../docs/design/media-generation.md) for the design overview and [CHANGELOG.md](CHANGELOG.md) for the changelog.

## Tools and supported scope

- Registered tools: `generate_image`, `edit_image`, `generate_video`, `get_media_result`, `resume_media`; results follow the frozen `tool/result.meta["dsh-go/media"]` v1.
- Cost protection and cancellation are constrained by the actual capabilities of upstream services; services that do not support remote cancellation do not fake successful cancellation.

## Parameter header syntax (v1)

- A generation instruction is recognized only at the **beginning of the first line** of the current user message: the prefix `〔GenerateImage` or `〔GenerateVideo`, and the immediately following character must be `〕`, `·`, whitespace, or end of line; otherwise `null` is returned.
- Authoritative shared test fixtures: `app/test/media/fixtures/header_grammar_v1.json`. `src/header.js` and `src/config.js` share the same catalog model label/ID, ratios, and qualities validation; errors are shown as brief Chinese messages and do not echo sensitive input.

## Catalog exposure contract (`dsh-go/media/catalog` v1)

- The app reads the outer `services` field metadata from the parsed Schemastery schema structure (it must not hardcode the JSON uid, nor read only `services.effective.meta.extra`):
  `schema.fields["services"].meta.extra["dsh-go/media/catalog"]`
- Contains `v: 1`, `revision`, `capabilities`, `limits` (`maxN: 4`, `promptUtf8Bytes: 4096`), `models` (including optional video fields `durations`/`resolutions`/`videoSizes`/`defaultSize`/`requiresRef` and `editOnly`), `presets`, and `profiles` (for Host adaptation only; models must not pass through arbitrary fields).

## Validation and publishing process

```sh
# Unit tests
(cd runtime/media/dsh-media && npm test)
```

`test/headless-v2/prepare.mjs --out <new-absolute-path>` prepares an isolated test directory from the repository's `0.3.0-rc.1` lock, only adding the same-version mock-server and image-size without re-resolving the original runtime entries. `--dsh-version 0.2.1-rc.4` or `0.2.2-rc.1` retains the old host baseline. After installing the locked dependencies for that directory, make the test package use its `node_modules` and run `TZ=Asia/Shanghai node test/headless-v2/run.mjs --out <new-result-directory>`; the image and video flows use real CLI, tools, approval, task, and session services, while model and provider responses are provided by local services. `DSH_PREFIX=<test-directory> npm test` additionally enables task ownership, cancellation, and reclamation tests against real services.

The 0.3 host uses `tool-registry-native` to select the native tool root; 0.2.2 uses `tool-executor-native`, and 0.2.1 uses the original `tools.mode`. The plugin's tool registration stays consistent with the media result protocol; the declared compatibility range does not mean every intermediate version has been runtime-verified.

Publishing goes through `.github/workflows/publish-dsh-media.yml` and uses the repository Secret `NPM_TOKEN` (a fine-grained npm token that allows skipping two-factor authentication) for publishing, with no manual verification. When the token expires, regenerate it on npm and replace it with `gh secret set NPM_TOKEN --repo ccch1mneyyy/dsh-Go`.
1. In the PR, change the `version` in `package.json` and `CHANGELOG.md`. This PR lists the package contents (`npm pack --dry-run`) to verify that it contains only the `files` allowlist (no tests, credentials, or dev dependencies); also confirm all tests are green before merging into main.
2. On main, run `gh workflow run publish-dsh-media.yml --ref main`, or manually run "Publish dsh-media" on the Actions page. This version on npm will include provenance pointing to the commit that built it.
3. Only after npm publication verification is complete, update the `version` in `market/plugins/@ccch1mneyyy__dsh-media.json` and rebuild the marketplace index (see [market/README.md](../../../market/README.md)).
