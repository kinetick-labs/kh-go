import 'package:dsh_app/app.dart';
import 'package:dsh_app/launch/launch_state.dart';
import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/onboarding_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/ui/shell/root_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../safe_mode/support.dart';
import '../shell/golden_harness.dart';
import 'support.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => LaunchController.active.value = null);

  testWidgets('real DshApp root builds a first frame without a test home', (tester) async {
    usePhone(tester);
    final runtime = RecordingRuntime(const LocalRuntimeState());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localConnectionProvider.overrideWith(FakeConnection.new),
          onboardingPrefsProvider.overrideWith(FakeOnboardingPrefs.new),
          localRuntimeProvider.overrideWith(() => runtime),
          settingsProvider.overrideWith(() => FakeSettings(const AppSettings(loaded: true))),
        ],
        child: const DshApp(),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(RootGate), findsOneWidget);
  });
}
