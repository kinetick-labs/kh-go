# app

The KH Go Flutter app: shared Dart UI and Riverpod state (`lib/`), plus native hosts for Android (`android/` Kotlin), iOS (`ios/` Swift/WidgetKit), and HarmonyOS (`ohos/` ArkTS).

- Global architecture and file-finding matrix by feature: [docs/architecture.md](../docs/architecture.md)
- Build, validation, and contribution contract: [README.md](../README.md), [CONTRIBUTING.md](../CONTRIBUTING.md)
- iOS / HarmonyOS project notes: [ios/README.md](ios/README.md), [ohos/README.md](ohos/README.md)

## Common checks

```sh
(cd app && flutter pub get && flutter analyze && flutter test)
python3 app/tool/l10n_merge.py --check
python3 app/tool/guide_sync.py --check
```

## Manual social visit text evaluation (`tool/social_visit_eval.dart`)

Not part of regular CI; uses real models to generate outing cards and social visit dialogue for manual scoring (output written to `app/build/social-visit-eval/<UTC timestamp>.md`; comparison mode additionally produces `-reveal.md`):

```sh
cd app && flutter pub get
DEEPSEEK_API_KEY=... SOCIAL_VISIT_CASE=rain-tea dart tool/social_visit_eval.dart
DEEPSEEK_API_KEY=... SOCIAL_VISIT_CASE=rain-tea SOCIAL_VISIT_COMPARE=1 dart tool/social_visit_eval.dart
```

- `DEEPSEEK_API_KEY`: Required (if absent, prints skipped and exits with 0).
- `SOCIAL_VISIT_CASE`: Exact match for `id` in `test/companion/social/fixtures/visit_cases.json` (if omitted, runs all).
- `SOCIAL_VISIT_COMPARE=1`: A/B blind evaluation of full-segment and turn-by-turn generation (the script calls `flutter test --no-pub tool/social_visit_eval_test.dart` under the hood).
