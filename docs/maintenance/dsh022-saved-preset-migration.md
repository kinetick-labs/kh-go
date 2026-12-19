# Full presets saved from 0.2.1-rc.4: upgrade to 0.2.2-rc.1

Scope: full presets copied from the official rc4 `standard` or `ptc` and saved in a custom bundle or profile `config.plugins`. Configurations that only reference built-in presets and do not override the entire `plugins` array will use the new official declarations and do not need to be rewritten according to this document.

## Why the original copy cannot start directly

rc1's `@deepseek-ai/dsh-tool-subagent-control` main plugin now registers `list_agents` directly and no longer exports the old `/list-agents` subpath. The old full copy contains both plugin lines; loading the old subpath causes `agent-preset/invalid`.

Also, the subagent model configuration has changed from `modelSelectionSettings` to `modelSelection` and `modelDiscovery`. Fixing only the loading error is not enough to retain the model selection/discovery entry points. The old `dsh-agent-tool-presentation` `mode: ptc` still has official compatibility support, and this path retains it.

## Automatic compatibility with the original file unchanged

At preset registration time, the App runtime can provide compatibility for the **complete, unmodified delegation subtree** of old official standard/PTC presets: including the original six-line declaration, the main control, the old list-agents, the old true configuration, and the official group/isolate fields. PTC's two workflow lines with disabled:true must also remain in the official shape. Matching compares the entire subtree, including fields, array order, and values; adding fields, changing to false, adding new model fields, adding/removing child lines, or adjusting scopes will not apply.

Compatibility only creates an in-memory copy, removes the redundant old declaration, and maps two model fields; the original profile/bundle file is not written, and persona and other custom configurations outside the group are preserved. The preset's 'View configuration' reads the compatible declaration effective for this run; the on-disk original still retains the old form; reverting the patch restores the old loading behavior. It will not rewrite sessions, migrate arbitrary plugins, or turn unknown loading errors into retries.

`runtime/tests/preset-legacy-delegation-live.py` uses locked official rc4 input and an actual rc1 Host to verify two old full presets, the new official positive control, six unmatched shapes continuing to fail, unchanged bytes of the original file, native/PTC executors, model parameters, and read-only subagent tools. Model generation or Android was not verified. Other configurations still need to be judged item by item according to the manual steps below; the plugins array must not be overridden as a whole.

## Minimal manual changes

First back up the file that actually owns the preset. Confirm no other program is editing it, and check the following prerequisites:

- The same `delegation` composition already has an enabled `@deepseek-ai/dsh-tool-subagent-control` main plugin.
- The old `tool-subagent-list-agents` line has only the following `id` and `name`, with no custom configuration, injection, isolation, or disabling conditions.
- The old fields of `tool-subagent` are explicitly `modelSelectionSettings: true`, and there are no existing `modelSelection` / `modelDiscovery` new fields.

If the prerequisites are met, remove only this redundant declaration:

```yaml
- id: tool-subagent-list-agents
  name: '@deepseek-ai/dsh-tool-subagent-control/list-agents'
```

In the original `tool-subagent` `config`, change:

```yaml
modelSelectionSettings: true
```

to:

```yaml
modelSelection: true
modelDiscovery: true
```

Keep the remaining content, including tool order, persona, provider, limits, user-defined fields, disabled expressions, and the old PTC selector. Do not overwrite the user array with the entire new official `plugins` array, and do not add a second executor in the same scope.

If the old value is `false`, the new fields already exist, the main control is missing, the old line has custom fields, or it is in a different scope, stop applying this path and evaluate the configuration separately. This document does not verify these cases and does not provide a general automatic migrator.

## Verification and actual coverage

The test `runtime/tests/preset-manual-migration-live.py` uses the actual official rc4 standard/PTC files, adds a custom persona to a temporary copy, and then performs only the two mappings above, verifying that other bytes and ordering remain unchanged. The actual rc1 Host verifies:

- Both presets can be created through the real `session/create`.
- The scoped executors are native and PTC respectively; the old PTC selector is retained.
- The Agent scope can see `list_agents`, `subagent`, and `list_subagent_models`.
- The public `subagent` schema retains the `provider`, `model`, and `reasoning_effort` parameters.
- Directly calling the real registered read-only list tools: `list_agents` returns an empty subagent list, and `list_subagent_models` returns the providers allowed for the parent session. Tool results were not faked.

```bash
python3 runtime/tests/preset-manual-migration-live.py \
  --prefix /absolute/patched-rc1-prefix \
  --old-prefix /absolute/rc4-prefix \
  --out /absolute/disposable-evidence-directory \
  --port 39422
```

The test does not touch the user profile and does not start real model subtasks; actual subagent model generation, full PTC program transport, or Android UI was not verified. Do not expand the passing scope to mean that any third-party preset can be migrated. The raw logs of a newly created Host contain temporary tokens and should not be shared; share only `result.json` and the security audit summary.

## Rollback

Restoring the original preset file only rolls back this configuration change; it does not roll back data already upgraded by the engine. In particular, the schedule domain writes v2 after the first update in rc1, and rc4 will reject that version. When rolling back the engine, use configuration and data backups from a consistent point in time before the upgrade; do not merely replace the executable, and do not overwrite configuration changes newly made by users after the upgrade.
