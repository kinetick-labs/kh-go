// First run's 「想让 KH Go 帮你做哪些事」 end to end with a fake phone: the
// pick (and what picking asks first), the walk (dialogs answer at once,
// pages on coming back, a maker's switch on the person's word, the
// restricted-settings steps), the summary, a walk resumed after the app was
// killed, and 设置 › 系统权限.

import 'dart:async';
import 'dart:convert';

import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/runtime/runtime_bridge.dart';
import 'package:kh_app/runtime/runtime_state.dart';
import 'package:kh_app/state/access_state.dart';
import 'package:kh_app/state/phone_state.dart';
import 'package:kh_app/state/settings_state.dart';
import 'package:kh_app/ui/access/access_walk.dart';
import 'package:kh_app/ui/onboarding/access_step.dart';
import 'package:kh_app/ui/settings/system_access_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/golden_harness.dart';
import 'support.dart';

const _primary = ValueKey('access-primary');
final _ja = lookupL10n(AppLocale.ja);

Future<void> _frames(WidgetTester tester, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Widget home,
  FakeAccessDriver driver, {
  List<Override> overrides = const [],
  bool english = false,
}) async {
  AppLocale.use(english ? AppLocale.en : AppLocale.ja);
  addTearDown(() => AppLocale.use(AppLocale.en));
  usePhoneSurface(tester);
  await tester.pumpWidget(
    goldenApp(
      home: home,
      brightness: Brightness.light,
      locale: english ? AppLocale.en : AppLocale.ja,
      overrides: [...accessOverrides(driver), ...overrides],
    ),
  );
  await _frames(tester);
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

String _primaryLabel(WidgetTester tester) =>
    (tester.widget<FilledButton>(find.byKey(_primary)).child! as Text).data!;

Future<void> _tapPrimary(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(_primary));
  await tester.tap(find.byKey(_primary));
  await _frames(tester);
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await _frames(tester);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the pick', () {
    testWidgets('nothing picked to begin with; 跳过 goes on and writes nothing', (tester) async {
      var done = 0;
      await _pump(tester, AccessStepPage(onDone: () => done++), FakeAccessDriver(offPhone));
      expect(find.text(_ja.accessPickTitle), findsOneWidget);
      for (final name in [
        _ja.accessFeatureFiles,
        _ja.accessFeaturePet,
        _ja.accessFeaturePhone,
        _ja.accessFeatureBackground,
        _ja.accessFeatureVoice,
      ]) {
        expect(find.text(name), findsOneWidget);
        expect(tester.getSemantics(find.text(name)), isSemantics(isChecked: false, hasCheckedState: true));
      }
      expect(tester.widget<FilledButton>(find.byKey(_primary)).onPressed, isNull);

      await _tapText(tester, _ja.accessSkip);
      expect(done, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(onboardingWantsVoiceKey), isFalse);
      expect(prefs.containsKey(AccessSetupController.prefsKey), isFalse);
    });

    testWidgets('voice says its download before it is picked', (tester) async {
      await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(offPhone));
      expect(find.text(_ja.accessFeatureVoiceNeeds), findsOneWidget);
      expect(find.text(_ja.accessVoiceModel(voiceModelApproxMb)), findsOneWidget);
      expect(find.text(_ja.accessVoiceMetered), findsNothing);
    });

    testWidgets('…and that it would use mobile data, when on it', (tester) async {
      await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(readingsWith(offPhone, metered: true)));
      expect(find.text(_ja.accessVoiceModel(voiceModelApproxMb)), findsOneWidget);
      expect(find.text(_ja.accessVoiceMetered), findsOneWidget);
    });

    testWidgets('手机操控 shows its disclosure first; not now leaves it unpicked', (tester) async {
      final c = await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(offPhone));
      await _tapText(tester, _ja.accessFeaturePhone);
      expect(find.text(_ja.phoneDisclosureTitle), findsOneWidget);
      await _tapText(tester, _ja.phoneDisclosureNotNow);
      expect(tester.getSemantics(find.text(_ja.accessFeaturePhone)), isSemantics(isChecked: false, hasCheckedState: true));
      expect(c.read(phoneProvider).disclosureAccepted, isFalse);

      await _tapText(tester, _ja.accessFeaturePhone);
      await _tapText(tester, _ja.phoneDisclosureAgreeEnable);
      // Then how it confirms (test/access/phone_mode_test.dart).
      await _tapText(tester, _ja.phoneModeAsk);
      await _tapText(tester, _ja.commonContinue);
      expect(tester.getSemantics(find.text(_ja.accessFeaturePhone)), isSemantics(isChecked: true, hasCheckedState: true));
      expect(c.read(phoneProvider).disclosureAccepted, isTrue);
      // Accepted once: unpicking and picking again doesn't show it again.
      await _tapText(tester, _ja.accessFeaturePhone);
      await _tapText(tester, _ja.accessFeaturePhone);
      expect(find.text(_ja.phoneDisclosureTitle), findsNothing);
    });

    testWidgets('files says what AI may then do, without an engine restart to mention', (tester) async {
      await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(offPhone));
      await _tapText(tester, _ja.accessFeatureFiles);
      expect(find.text(_ja.hubSettingsStorageTitle), findsOneWidget);
      expect(find.text(_ja.accessFilesRiskBody), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('risk-confirm')));
      await _frames(tester);
      expect(tester.getSemantics(find.text(_ja.accessFeatureFiles)), isSemantics(isChecked: true, hasCheckedState: true));
    });
  });

  group('the walk', () {
    testWidgets('voice and background on vivo: dialog, page, retry, a maker\'s switch, a skip, the summary', (
      tester,
    ) async {
      var batteryAsks = 0;
      final driver = FakeAccessDriver(
        offPhone,
        answer: (item, r) => switch (item) {
          AccessItem.mic => readingsWith(r, mic: true),
          AccessItem.notifications => readingsWith(r, notifications: true),
          // Dismissed the first time, allowed the second.
          AccessItem.battery => readingsWith(r, battery: ++batteryAsks > 1),
          _ => r,
        },
      );
      var done = 0;
      final c = await _pump(tester, AccessStepPage(onDone: () => done++), driver);
      await _tapText(tester, _ja.accessFeatureVoice);
      await _tapText(tester, _ja.accessFeatureBackground);
      await _tapPrimary(tester);

      // 1 / 5: the microphone's dialog answers when the call returns.
      expect(find.text(_ja.accessMicTitle), findsOneWidget);
      expect(find.text('1 / 5'), findsOneWidget);
      expect(find.text(_ja.accessMicWhy), findsOneWidget);
      expect(_primaryLabel(tester), _ja.accessTurnOn);
      await _tapPrimary(tester);
      expect(driver.opened, ['mic']);

      // 2 / 5: notifications' page; on when the person comes back with it on.
      expect(find.text(_ja.accessNotifyTitle), findsOneWidget);
      expect(find.text('2 / 5'), findsOneWidget);
      await _tapPrimary(tester);
      expect(find.text(_ja.accessNotifyTitle), findsOneWidget);
      await awayAndBack(tester);
      expect(driver.opened, ['mic', 'notifications']);

      // 3 / 5: dismissed: 还没开启, 重试 asks again.
      expect(find.text(_ja.accessBatteryTitle), findsOneWidget);
      await _tapPrimary(tester);
      expect(find.text(_ja.accessNotOnYet), findsOneWidget);
      expect(_primaryLabel(tester), _ja.commonRetry);
      await _tapPrimary(tester);
      expect(driver.opened.last, 'battery+');

      // 4 / 5: vivo's own switch, with where it lives; the person's word for it.
      expect(find.text(_ja.pluginsAllowHighPower), findsOneWidget);
      expect(find.text(_ja.accessWhere(_ja.pluginsVivoBatteryPath('KH Go'))), findsOneWidget);
      expect(_primaryLabel(tester), _ja.accessOpenSettings);
      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(driver.opened.last, 'vendorBackground');
      expect(find.text(_ja.accessDidYouSet), findsOneWidget);
      expect(_primaryLabel(tester), _ja.accessItsSet);
      expect(find.text(_ja.accessOpenAgain), findsOneWidget);
      await _tapPrimary(tester);
      expect(c.read(accessVisitedProvider), {AccessItem.vendorBackground});

      // 5 / 5: skipped.
      expect(find.text(_ja.accessAutostartTitle), findsOneWidget);
      expect(find.text('5 / 5'), findsOneWidget);
      await _tapText(tester, _ja.accessSkip);
      expect(c.read(accessSetupProvider).skipped, {AccessItem.autostart});

      // Where everything ended up, and what voice does next.
      expect(find.text(_ja.accessSummaryLeft(1)), findsOneWidget);
      expect(find.text(_ja.accessSummaryMessage), findsOneWidget);
      for (final (title, state) in [
        (_ja.accessMicTitle, _ja.accessStateOn),
        (_ja.accessNotifyTitle, _ja.accessStateOn),
        (_ja.accessBatteryTitle, _ja.accessStateOn),
        (_ja.pluginsAllowHighPower, _ja.accessStateVisited),
        (_ja.accessAutostartTitle, _ja.accessStateUnknown),
      ]) {
        expect(
          find.descendant(of: find.ancestor(of: find.text(title), matching: find.byType(InkWell)), matching: find.text(state)),
          findsOneWidget,
          reason: title,
        );
      }
      expect(find.text(_ja.accessVoiceDownload(voiceModelApproxMb)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('access-summary-done')));
      await _frames(tester);
      expect(done, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(onboardingWantsVoiceKey), isTrue);
      expect(prefs.containsKey(AccessSetupController.prefsKey), isFalse);
      expect(prefs.getStringList(AccessVisitedController.prefsKey), ['vendorBackground']);
    });

    testWidgets('restricted: tap the switch once, allow it on App info, then turn it on', (tester) async {
      final driver = FakeAccessDriver(
        readingsWith(offPhone, clearVendor: true, notifications: true, restricted: RestrictedSettingsState.guarded),
        answer: (item, r) => item != AccessItem.accessibility
            ? r
            : switch (r.restricted) {
                RestrictedSettingsState.guarded => readingsWith(r, restricted: RestrictedSettingsState.acknowledged),
                RestrictedSettingsState.acknowledged => readingsWith(r, restricted: RestrictedSettingsState.clear),
                _ => readingsWith(r, accessibility: true),
              },
      );
      final c = await _pump(tester, AccessStepPage(onDone: () {}), driver);
      c.read(phoneProvider.notifier);
      await c.read(phoneProvider.notifier).acceptDisclosure();
      await c.read(accessSetupProvider.notifier).choose({AccessFeature.phone});
      await _frames(tester);

      expect(find.text(_ja.accessA11yTitle), findsOneWidget);
      expect(find.text(_ja.accessRestrictedTitle), findsOneWidget);
      expect(find.text(_ja.accessRestrictedTap), findsOneWidget);
      expect(find.text(_ja.accessRestrictedMenu), findsOneWidget);
      expect(find.text(_ja.accessRestrictedHelp), findsOneWidget);
      expect(_primaryLabel(tester), _ja.accessOpenA11y);

      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(_primaryLabel(tester), _ja.accessOpenAppInfo);

      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(driver.opened, ['accessibility', 'appInfo']);
      expect(_primaryLabel(tester), _ja.accessOpenA11y);
      expect(find.text(_ja.accessRestrictedTitle), findsOneWidget);

      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(driver.opened, ['accessibility', 'appInfo', 'accessibility+']);
      expect(find.text(_ja.accessSummaryAllSet), findsOneWidget);
    });

    testWidgets('restriction unknown: the switch first; back without it, the way through App info', (tester) async {
      final driver = FakeAccessDriver(
        readingsWith(offPhone, clearVendor: true, notifications: true, clearRestricted: true),
      );
      final c = await _pump(tester, AccessStepPage(onDone: () {}), driver);
      await c.read(phoneProvider.notifier).acceptDisclosure();
      await c.read(accessSetupProvider.notifier).choose({AccessFeature.phone});
      await _frames(tester);

      expect(find.text(_ja.accessRestrictedTitle), findsNothing);
      expect(_primaryLabel(tester), _ja.accessTurnOn);
      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(find.text(_ja.accessRestrictedTitle), findsOneWidget);
      expect(_primaryLabel(tester), _ja.accessOpenAppInfo);
    });

    testWidgets('Xiaomi keeps the option under 高级设置', (tester) async {
      final driver = FakeAccessDriver(
        readingsWith(
          offPhone,
          vendor: 'xiaomi',
          manufacturer: 'Xiaomi',
          notifications: true,
          restricted: RestrictedSettingsState.acknowledged,
        ),
      );
      final c = await _pump(tester, AccessStepPage(onDone: () {}), driver);
      await c.read(phoneProvider.notifier).acceptDisclosure();
      await c.read(accessSetupProvider.notifier).choose({AccessFeature.phone});
      await _frames(tester);
      expect(find.text(_ja.accessRestrictedAdvanced), findsOneWidget);
      expect(_primaryLabel(tester), _ja.accessOpenAppInfo);
    });

    testWidgets('killed in system settings: back on the same walk, past what was done and skipped', (tester) async {
      SharedPreferences.setMockInitialValues({
        AccessSetupController.prefsKey: jsonEncode({
          'features': ['voice', 'files'],
          'skipped': ['mic'],
        }),
      });
      await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(offPhone));
      expect(find.byType(AccessWalk), findsOneWidget);
      expect(find.text(_ja.accessStorageTitle), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
    });

    testWidgets('everything already on: straight to the summary', (tester) async {
      final on = readingsWith(offPhone, mic: true, storage: true);
      await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(on));
      await _tapText(tester, _ja.accessFeatureVoice);
      await _tapPrimary(tester);
      expect(find.text(_ja.accessSummaryAllSet), findsOneWidget);
    });
  });

  group('继续 on the summary', () {
    /// Picks 读写手机里的文件 (through its risk notice) and starts the walk.
    Future<void> pickFiles(WidgetTester tester) async {
      await _tapText(tester, _ja.accessFeatureFiles);
      await tester.tap(find.byKey(const ValueKey('risk-confirm')));
      await _frames(tester);
      await _tapPrimary(tester);
    }

    testWidgets('files skipped on the walk, then allowed from the summary: 访问手机文件 goes on, the engine mounts them', (
      tester,
    ) async {
      final driver = FakeAccessDriver(
        offPhone,
        answer: (item, r) => item == AccessItem.storage ? readingsWith(r, storage: true) : r,
      );
      // Running, started before any of this: without the phone's files.
      final engine = FakeEngine(RuntimePhase.running);
      var done = 0;
      final c = await _pump(
        tester,
        AccessStepPage(onDone: () => done++),
        driver,
        overrides: [
          settingsProvider.overrideWith(StorageSettings.new),
          localRuntimeProvider.overrideWith(() => engine),
        ],
      );
      await pickFiles(tester);
      expect(find.text(_ja.accessStorageTitle), findsOneWidget);
      await _tapText(tester, _ja.accessSkip);
      expect(find.text(_ja.accessSummaryLeft(1)), findsOneWidget);

      // Its row: the same step, allowed this time, back on the summary.
      await _tapText(tester, _ja.accessStorageTitle);
      expect(find.byType(AccessWalk), findsOneWidget);
      await _tapPrimary(tester);
      await _frames(tester);
      expect(find.byType(AccessWalk), findsNothing);
      expect(find.text(_ja.accessSummaryAllSet), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('access-summary-done')));
      await _frames(tester);
      expect(done, 1);
      expect(c.read(settingsProvider).phoneStorage, isTrue);
      // Restarted once, and this start has them.
      expect(engine.stops, 1);
      expect(engine.starts, [true]);
      expect(engine.storageMounted, isTrue);
    });

    testWidgets('the step is over only once what it turns on is written', (tester) async {
      final settings = StorageSettings()..hold = Completer<void>();
      var done = 0;
      final c = await _pump(
        tester,
        AccessStepPage(onDone: () => done++),
        FakeAccessDriver(readingsWith(offPhone, storage: true)),
        overrides: [
          settingsProvider.overrideWith(() => settings),
          localRuntimeProvider.overrideWith(() => FakeEngine(RuntimePhase.installed)),
        ],
      );
      await pickFiles(tester);
      expect(find.text(_ja.accessSummaryAllSet), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('access-summary-done')));
      await _frames(tester);
      // 访问手机文件 not written yet: killed now, the next launch comes back here.
      expect(done, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(AccessSetupController.prefsKey), isTrue);

      settings.hold!.complete();
      await _frames(tester);
      expect(c.read(settingsProvider).phoneStorage, isTrue);
      expect(prefs.containsKey(AccessSetupController.prefsKey), isFalse);
      expect(done, 1);
    });
  });

  group('设置 › 系统权限', () {
    testWidgets('by feature, each item\'s state; a row opens its step, which closes once on', (tester) async {
      SharedPreferences.setMockInitialValues({
        AccessVisitedController.prefsKey: ['autostart'],
      });
      final driver = FakeAccessDriver(
        readingsWith(offPhone, notifications: true),
        answer: (item, r) => item == AccessItem.mic ? readingsWith(r, mic: true) : r,
      );
      await _pump(tester, const SystemAccessPage(), driver, english: false);
      expect(find.text(_ja.accessPageTitle), findsWidgets);
      final list = find.byType(Scrollable).first;
      for (final feature in accessFeaturesFor('android')) {
        final section = find.byKey(ValueKey('access-section-${feature.name}'));
        await tester.scrollUntilVisible(section, 120, scrollable: list);
        expect(section, findsOneWidget, reason: feature.name);
      }
      for (final (feature, title) in [
        (AccessFeature.files, _ja.accessFeatureFiles),
        (AccessFeature.pet, _ja.accessFeaturePet),
        (AccessFeature.phone, _ja.accessFeaturePhone),
        (AccessFeature.background, _ja.accessFeatureBackground),
        (AccessFeature.voice, _ja.accessFeatureVoice),
      ]) {
        await tester.scrollUntilVisible(find.byKey(ValueKey('access-section-${feature.name}')), -120, scrollable: list);
        expect(
          find.descendant(of: find.byKey(ValueKey('access-section-${feature.name}')), matching: find.text(title)),
          findsOneWidget,
          reason: title,
        );
      }
      // 通知 under both features that need it, one state.
      for (final feature in [AccessFeature.phone, AccessFeature.background]) {
        final section = find.byKey(ValueKey('access-section-${feature.name}'));
        await tester.scrollUntilVisible(section, -120, scrollable: list);
        expect(
          find.descendant(
            of: find.descendant(of: section, matching: find.byKey(const ValueKey('access-item-notifications'))),
            matching: find.text(_ja.accessStateOn),
          ),
          findsOneWidget,
        );
      }
      await tester.scrollUntilVisible(find.byKey(const ValueKey('access-item-autostart')), -120, scrollable: list);
      expect(find.byKey(const ValueKey('access-item-autostart')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const ValueKey('access-item-autostart')), matching: find.text(_ja.accessStateVisited)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(const ValueKey('access-item-popup')), matching: find.text(_ja.accessStateUnknown)),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(find.byKey(const ValueKey('access-item-mic')), 120, scrollable: list);
      await _tapText(tester, _ja.accessMicTitle);
      expect(find.byType(AccessWalk), findsOneWidget);
      await _tapPrimary(tester);
      await _frames(tester);
      expect(find.byType(AccessWalk), findsNothing);
      expect(
        find.descendant(of: find.byKey(const ValueKey('access-item-mic')), matching: find.text(_ja.accessStateOn)),
        findsOneWidget,
      );

      // A switch already visited opens again rather than closing at once.
      await tester.scrollUntilVisible(find.byKey(const ValueKey('access-item-autostart')), -120, scrollable: list);
      await tester.tap(find.byKey(const ValueKey('access-item-autostart')));
      await _frames(tester);
      expect(find.byType(AccessWalk), findsOneWidget);
      expect(_primaryLabel(tester), _ja.accessOpenSettings);
    });
  });
}
