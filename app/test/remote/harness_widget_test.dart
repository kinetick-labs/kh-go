import 'package:dsh_app/remote/link_status.dart';
import 'package:dsh_app/remote/secret_store.dart';
import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/harness_hosts_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/ui/remote/remote_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/golden_harness.dart';

void main() {
  testWidgets('remote page lists Kinetick Harness hosts and opens the add form', (tester) async {
    SharedPreferences.setMockInitialValues({
      HarnessHostsController.prefsKey:
          '[{"id":"kh-home","name":"Home Harness","url":"http://192.168.1.20:3080"}]',
    });
    usePhoneSurface(tester);
    final overrides = <Override>[
      secretStoreProvider.overrideWithValue(MemorySecretStore()),
      networkKicksProvider.overrideWithValue(const Stream.empty()),
      hostLinkStatusProvider.overrideWith((ref, host) => Stream.value(HostLinkStatus.idle)),
      localRuntimeProvider.overrideWith(() => FakeRuntime(const LocalRuntimeState(loaded: true, status: runningStatus))),
    ];
    await tester.pumpWidget(goldenApp(home: const RemoteScreen(), brightness: Brightness.light, overrides: overrides));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Kinetick Harness'), findsWidgets);
    expect(find.text('Home Harness'), findsOneWidget);
    expect(find.text('http://192.168.1.20:3080'), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const ValueKey('add-harness-host')), 200);
    await tester.tap(find.byKey(const ValueKey('add-harness-host')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('harness-url')), findsOneWidget);
    expect(find.byKey(const ValueKey('harness-login')), findsOneWidget);
    expect(find.byKey(const ValueKey('harness-scan')), findsOneWidget);
    expect(find.byKey(const ValueKey('harness-save')), findsOneWidget);
  });
}
