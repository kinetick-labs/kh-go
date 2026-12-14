# Native Protocol JSON Schema Snapshots

Source: private dsh-app repository `4f03e98e`, `sdk/plugin-kit/schema/*.json`, SDK version 0.1.0, MIT (LICENSE in the same directory). Keep the original file contents for use by the standalone marketplace repository after extraction, without depending on private repository paths.

The checker uses only the manifest schema to determine the structure of `package.json.dshGo` inside the package; the other schemas are its referenced dependencies. adapted is granted only when the manifest passes and the source protocol identifier is present at the same time; this is a static declaration check and does not mean runtime adaptation tests pass. When the protocol is upgraded, sync from the SDK and rerun the marketplace tests.
