// First run's 'What do you want KH Go to help you with' end to end with a fake phone: the
// pick (and what picking asks first), the walk (dialogs answer at once,
// pages on coming back, a maker's switch on the person's word, the
// restricted-settings steps), the summary, a walk resumed after the app was
// killed, and Settings › System permissions.

import 'dart:async';
import 'dart:convert';

import 'package:dsh_app/runtime/runtime_bridge.dart';
import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/access_state.dart';
import 'package:dsh_app/state/phone_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/ui/access/access_walk.dart';
import 'package:dsh_app/ui/onboarding/access_step.dart';
import 'package:dsh_app/ui/settings/system_access_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/golden_harness.dart';
import 'support.dart';

const _primary = ValueKey('access-primary');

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
}) async {
  usePhoneSurface(tester);
  await tester.pumpWidget(
    goldenApp(home: home, brightness: Brightness.light, overrides: [...accessOverrides(driver), ...overrides]),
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
    testWidgets('nothing picked to begin with; Skip goes on and writes nothing', (tester) async {
      var done = 0;
      await _pump(tester, AccessStepPage(onDone: () => done++), FakeAccessDriver(offPhone));
      expect(find.text('What would you like KH Go to do for you'), findsOneWidget);
      for (final name in ['Read and write files on your phone', 'Desktop pet and floating window', 'Phone control', 'Keep running in the background', 'Voice input']) {
        expect(find.text(name), findsOneWidget);
        expect(tester.getSemantics(find.text(name)), isSemantics(isChecked: false, hasCheckedState: true));
      }
      expect(tester.widget<FilledButton>(find.byKey(_primary)).onPressed, isNull);

      await _tapText(tester, 'Skip');
      expect(done, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(onboardingWantsVoiceKey), isFalse);
      expect(prefs.containsKey(AccessSetupController.prefsKey), isFalse);
    });

    testWidgets('voice says its download before it is picked', (tester) async {
      await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(offPhone));
      expect(find.text('Microphone permission needed'), findsOneWidget);
      expect(find.text('Offline recognition, needs a voice model download of about 241 MB'), findsOneWidget);
      expect(find.text('You are on mobile data; the download will use it'), findsNothing);
    });

    testWidgets('…and that it would use mobile data, when on it', (tester) async {
      await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(readingsWith(offPhone, metered: true)));
      expect(find.text('Offline recognition, needs a voice model download of about 241 MB'), findsOneWidget);
      expect(find.text('You are on mobile data; the download will use it'), findsOneWidget);
    });

    testWidgets('Phone control shows its disclosure first; Not now leaves it unpicked', (tester) async {
      final c = await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(offPhone));
      await _tapText(tester, 'Phone control');
      expect(find.text('Before turning on phone control'), findsOneWidget);
      await _tapText(tester, 'Not now');
      expect(tester.getSemantics(find.text('Phone control')), isSemantics(isChecked: false, hasCheckedState: true));
      expect(c.read(phoneProvider).disclosureAccepted, isFalse);

      await _tapText(tester, 'Phone control');
      await _tapText(tester, 'Agree and turn on');
      // Then how it confirms (test/access/phone_mode_test.dart).
      await _tapText(tester, 'Ask me first for key steps');
      await _tapText(tester, 'Continue');
      expect(tester.getSemantics(find.text('Phone control')), isSemantics(isChecked: true, hasCheckedState: true));
      expect(c.read(phoneProvider).disclosureAccepted, isTrue);
      // Accepted once: unpicking and picking again doesn't show it again.
      await _tapText(tester, 'Phone control');
      await _tapText(tester, 'Phone control');
      expect(find.text('Before turning on phone control'), findsNothing);
    });

    testWidgets('files says what AI may then do, without an engine restart to mention', (tester) async {
      await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(offPhone));
      await _tapText(tester, 'Read and write files on your phone');
      expect(find.text('Let the AI access files on your phone?'), findsOneWidget);
      expect(find.text('The AI can read and modify phone files such as photos, downloads and documents.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('risk-confirm')));
      await _frames(tester);
      expect(tester.getSemantics(find.text('Read and write files on your phone')), isSemantics(isChecked: true, hasCheckedState: true));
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
      await _tapText(tester, 'Voice input');
      await _tapText(tester, 'Keep running in the background');
      await _tapPrimary(tester);

      // 1 / 5: the microphone's dialog answers when the call returns.
      expect(find.text('Allow microphone access'), findsOneWidget);
      expect(find.text('1 / 5'), findsOneWidget);
      expect(find.text('Voice input needs this'), findsOneWidget);
      expect(_primaryLabel(tester), 'Go turn it on');
      await _tapPrimary(tester);
      expect(driver.opened, ['mic']);

      // 2 / 5: notifications' page; on when the person comes back with it on.
      expect(find.text('Allow notifications'), findsOneWidget);
      expect(find.text('2 / 5'), findsOneWidget);
      await _tapPrimary(tester);
      expect(find.text('Allow notifications'), findsOneWidget);
      await awayAndBack(tester);
      expect(driver.opened, ['mic', 'notifications']);

      // 3 / 5: dismissed: Not enabled yet, Retry asks again.
      expect(find.text('Allow background running'), findsOneWidget);
      await _tapPrimary(tester);
      expect(find.text('Not on yet'), findsOneWidget);
      expect(_primaryLabel(tester), 'Retry');
      await _tapPrimary(tester);
      expect(driver.opened.last, 'battery+');

      // 4 / 5: vivo's own switch, with where it lives; the person's word for it.
      expect(find.text('Allow high background battery use'), findsOneWidget);
      expect(find.text('Location: Battery › Background power management › KH Go'), findsOneWidget);
      expect(_primaryLabel(tester), 'Go to settings');
      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(driver.opened.last, 'vendorBackground');
      expect(find.text('Did you turn it on there?'), findsOneWidget);
      expect(_primaryLabel(tester), 'All set');
      expect(find.text('Go again'), findsOneWidget);
      await _tapPrimary(tester);
      expect(c.read(accessVisitedProvider), {AccessItem.vendorBackground});

      // 5 / 5: skipped.
      expect(find.text('Allow auto-start'), findsOneWidget);
      expect(find.text('5 / 5'), findsOneWidget);
      await _tapText(tester, 'Skip');
      expect(c.read(accessSetupProvider).skipped, {AccessItem.autostart});

      // Where everything ended up, and what voice does next.
      expect(find.text('1 item still off'), findsOneWidget);
      expect(find.text('You can turn it on later in Settings › General › System permissions'), findsOneWidget);
      for (final (title, state) in [
        ('Allow microphone access', 'On'),
        ('Allow notifications', 'On'),
        ('Allow background running', 'On'),
        ('Allow high background battery use', 'Went to settings'),
        ('Allow auto-start', 'Go to settings'),
      ]) {
        expect(
          find.descendant(of: find.ancestor(of: find.text(title), matching: find.byType(InkWell)), matching: find.text(state)),
          findsOneWidget,
          reason: title,
        );
      }
      expect(find.text('The voice model (about 241 MB) starts downloading once the engine is ready; check progress in Settings › General › Voice input'), findsOneWidget);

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

      expect(find.text('Turn on accessibility'), findsOneWidget);
      expect(find.text('First allow restricted settings'), findsOneWidget);
      expect(find.text('In accessibility, tap KH Go Phone Control; when Restricted settings appears, tap OK'), findsOneWidget);
      expect(find.text('In App info, tap the three dots at the top right and choose Allow restricted settings'), findsOneWidget);
      expect(find.text('See the illustration'), findsOneWidget);
      expect(_primaryLabel(tester), 'Go to accessibility');

      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(_primaryLabel(tester), 'Go to app info');

      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(driver.opened, ['accessibility', 'appInfo']);
      expect(_primaryLabel(tester), 'Go to accessibility');
      expect(find.text('First allow restricted settings'), findsOneWidget);

      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(driver.opened, ['accessibility', 'appInfo', 'accessibility+']);
      expect(find.text('All set'), findsOneWidget);
    });

    testWidgets('restriction unknown: the switch first; back without it, the way through App info', (tester) async {
      final driver = FakeAccessDriver(
        readingsWith(offPhone, clearVendor: true, notifications: true, clearRestricted: true),
      );
      final c = await _pump(tester, AccessStepPage(onDone: () {}), driver);
      await c.read(phoneProvider.notifier).acceptDisclosure();
      await c.read(accessSetupProvider.notifier).choose({AccessFeature.phone});
      await _frames(tester);

      expect(find.text('First allow restricted settings'), findsNothing);
      expect(_primaryLabel(tester), 'Go turn it on');
      await _tapPrimary(tester);
      await awayAndBack(tester);
      expect(find.text('First allow restricted settings'), findsOneWidget);
      expect(_primaryLabel(tester), 'Go to app info');
    });

    testWidgets('Xiaomi keeps the option under Advanced settings', (tester) async {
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
      expect(find.text('In App info › Advanced settings, turn on Allow restricted settings'), findsOneWidget);
      expect(_primaryLabel(tester), 'Go to app info');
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
      expect(find.text('Allow file access'), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
    });

    testWidgets('everything already on: straight to the summary', (tester) async {
      final on = readingsWith(offPhone, mic: true, storage: true);
      await _pump(tester, AccessStepPage(onDone: () {}), FakeAccessDriver(on));
      await _tapText(tester, 'Voice input');
      await _tapPrimary(tester);
      expect(find.text('All set'), findsOneWidget);
    });
  });

  group('Continue on the summary', () {
    /// Picks Read and write files on the phone (through its risk notice) and starts the walk.
    Future<void> pickFiles(WidgetTester tester) async {
      await _tapText(tester, 'Read and write files on your phone');
      await tester.tap(find.byKey(const ValueKey('risk-confirm')));
      await _frames(tester);
      await _tapPrimary(tester);
    }

    testWidgets('files skipped during the walk, then allowed from the summary: Phone file access goes on, the engine mounts them', (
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
      expect(find.text('Allow file access'), findsOneWidget);
      await _tapText(tester, 'Skip');
      expect(find.text('1 item still off'), findsOneWidget);

      // Its row: the same step, allowed this time, back on the summary.
      await _tapText(tester, 'Allow file access');
      expect(find.byType(AccessWalk), findsOneWidget);
      await _tapPrimary(tester);
      await _frames(tester);
      expect(find.byType(AccessWalk), findsNothing);
      expect(find.text('All set'), findsOneWidget);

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
      expect(find.text('All set'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('access-summary-done')));
      await _frames(tester);
      // Access phone files not written yet: killed now, the next launch comes back here.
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

  group('Settings › System permissions', () {
    testWidgets('by feature, each item\'s state; a row opens its step, which closes once on', (tester) async {
      SharedPreferences.setMockInitialValues({
        AccessVisitedController.prefsKey: ['autostart'],
      });
      final driver = FakeAccessDriver(
        readingsWith(offPhone, notifications: true),
        answer: (item, r) => item == AccessItem.mic ? readingsWith(r, mic: true) : r,
      );
      await _pump(tester, const SystemAccessPage(), driver);
      expect(find.text('System permissions'), findsWidgets);
      final list = find.byType(Scrollable).first;
      for (final feature in accessFeaturesFor('android')) {
        final section = find.byKey(ValueKey('access-section-${feature.name}'));
        await tester.scrollUntilVisible(section, 120, scrollable: list);
        expect(section, findsOneWidget, reason: feature.name);
      }
      for (final (feature, title) in [
        (AccessFeature.files, 'Read and write files on your phone'),
        (AccessFeature.pet, 'Desktop pet and floating window'),
        (AccessFeature.phone, 'Phone control'),
        (AccessFeature.background, 'Keep running in the background'),
        (AccessFeature.voice, 'Voice input'),
      ]) {
        await tester.scrollUntilVisible(find.byKey(ValueKey('access-section-${feature.name}')), -120, scrollable: list);
        expect(
          find.descendant(of: find.byKey(ValueKey('access-section-${feature.name}')), matching: find.text(title)),
          findsOneWidget,
          reason: title,
        );
      }
      // Notifications under both features that need it, one state.
      for (final feature in [AccessFeature.phone, AccessFeature.background]) {
        final section = find.byKey(ValueKey('access-section-${feature.name}'));
        await tester.scrollUntilVisible(section, -120, scrollable: list);
        expect(
          find.descendant(
            of: find.descendant(of: section, matching: find.byKey(const ValueKey('access-item-notifications'))),
            matching: find.text('On'),
          ),
          findsOneWidget,
        );
      }
      await tester.scrollUntilVisible(find.byKey(const ValueKey('access-item-autostart')), -120, scrollable: list);
      expect(find.byKey(const ValueKey('access-item-autostart')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const ValueKey('access-item-autostart')), matching: find.text('Went to settings')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(const ValueKey('access-item-popup')), matching: find.text('Go to settings')),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(find.byKey(const ValueKey('access-item-mic')), 120, scrollable: list);
      await _tapText(tester, 'Allow microphone access');
      expect(find.byType(AccessWalk), findsOneWidget);
      await _tapPrimary(tester);
      await _frames(tester);
      expect(find.byType(AccessWalk), findsNothing);
      expect(
        find.descendant(of: find.byKey(const ValueKey('access-item-mic')), matching: find.text('On')),
        findsOneWidget,
      );

      // A switch already visited opens again rather than closing at once.
      await tester.scrollUntilVisible(find.byKey(const ValueKey('access-item-autostart')), -120, scrollable: list);
      await tester.tap(find.byKey(const ValueKey('access-item-autostart')));
      await _frames(tester);
      expect(find.byType(AccessWalk), findsOneWidget);
      expect(_primaryLabel(tester), 'Go to settings');
    });
  });
}
