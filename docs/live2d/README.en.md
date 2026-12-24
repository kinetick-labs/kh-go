# Tavern · Live2D model packs

> For authors importing a Live2D model for a Tavern character. When a character has a Live2D pack, the visual-novel stage draws that pack.

## Support

| Item | Result | Source |
|---|---|---|
| Runtime | Official Cubism Web runtime, digest pinned in the app; authors cannot replace it | `live2dRuntimeDigest` in `app/lib/tavern/live2d_pack.dart` |
| Model format | **.moc3 only**; Cubism 3 and later exports use this path | `live2d_pack.dart` |
| Cubism 2 | **Not supported**. `.moc` + `model.json` is rejected | `Live2dPackProblem.legacyModel` |
| Pack layout | A zip may be a full pack with `runtime/` and `character/`, or a bare model folder | `live2d_pack.dart` |

**Do not modify the runtime.** If the pack includes `runtime/`, its SHA-256 digest must match the one pinned in the app, or the whole pack is rejected.

## Minimal pack

Zip one model folder. The zip root may be the model files themselves, or a single top-level folder (the installer strips it):

```
my-model.zip
├─ my.model3.json
├─ my.moc3
├─ textures/ …
└─ optional: *.exp3.json, *.motion3.json, *.physics3.json, *.pose3.json, *.wav, *.mp3
```

Rules (enforced in `live2d_pack.dart`):

- A `.model3.json` is **required**.
- `character/` accepts only: `.json .moc3 .png .jpg .jpeg .webp .wav .mp3 .txt .md`.
- Paths must be relative and must not escape the pack.
- Unpacked size and file count are capped (400 MiB, 4000 files).

A full pack needs `runtime/live2dcubismcore.min.js` and `character/index.json`. A bare model zip is installed under `character/`, with `character.json` and `index.json` filled in.

## Import

Pick a Live2D pack on the Tavern character page. Packs are stored per character under the app support directory `tavern/live2d/`. A character card may also point at an imported pack with `extensions.dshgo.live2d` (see [docs/design/roleplay.md](../design/roleplay.md)).
