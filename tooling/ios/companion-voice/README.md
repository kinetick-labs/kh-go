# tooling/ios/companion-voice

Native implementation boundaries and test notes for iOS companion voice (`MethodChannel('dsh/companion_voice')`, minimum iOS 15). Follows the Dart contract of disabled by default, voice source selection, and system speech fallback, without adding microphone permission declarations.

## Channel contract (`dsh/companion_voice`)

| Method | Parameters | Behavior and constraints |
|---|---|---|
| `ready` | `{language: "zh-CN"}` | Only queries available system voices; does not configure the audio session or play anything; returns `bool`; on failure, keeps the previous selection |
| `speak` | `{id, text, flush?, pitch?, rate?}` | Requires `ready` first; enqueues into the TTS queue; `flush=true` clears only the TTS domain; parameter rejection does not clear the old queue |
| `play` | `{id, path}` | Reads/decodes in the background and verifies duration; returns `true` only if the actual `AVAudioPlayer.play()` succeeds; replaces the old clip and preserves the TTS domain |
| `stop` | None | Settles both the TTS and clip output domains and any pending load requests; returns `null` |

## Audio session and local boundaries

- **Dual output domain isolation**: Retains separate TTS / clip domains consistent with Android, and neither clears the other's queue.
- **Audio session handover**: Shares the same audio coordinator with pet PiP (see [../pet-overlay-tests/README.md](../pet-overlay-tests/README.md)); each holds an independent member token. Before leaving, the coordinator hands over the session according to the currently active member, without overwriting the other with a stale snapshot.
- **Privacy and file boundaries**: Only reads temporary audio files within the agreed cache directory, and does not echo text or paths to logs.
