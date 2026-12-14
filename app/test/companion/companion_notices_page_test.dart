import 'package:dsh_app/companion/companion_notice_channel.dart';
import 'package:dsh_app/l10n/gen/app_localizations.dart';
import 'package:dsh_app/ui/companion/companion_notices_page.dart';
import 'package:dsh_app/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'companion_notice_triage_test.dart' show FakeCompanionNotices;

/// The native owner as the page sees it: starts off, with one recent app.
class _Notices extends FakeCompanionNotices {
  _Notices() {
    enabled = false;
    levels.clear();
  }

  final enables = <bool>[];
  final apps = <CompanionNoticeApp>[(pkg: 'com.tencent.mm', name: 'WeChat', count: 3, icon: null)];

  @override
  Future<CompanionNoticeStatus> setEnabled(bool value) {
    enables.add(value);
    return super.setEnabled(value);
  }

  @override
  Future<List<CompanionNoticeApp>> recentApps() async => enabled && granted ? apps : [];
}

void main() {
  Future<void> pump(WidgetTester tester, _Notices notices) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [companionNoticesProvider.overrideWithValue(notices)],
        child: MaterialApp(
          theme: buildDarkTheme(),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          locale: const Locale('zh'),
          home: const CompanionNoticesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('turning it on asks the listener, and asks for the grant while it is missing', (tester) async {
    final notices = _Notices()..granted = false;
    await pump(tester, notices);
    expect(find.text('After enabling, apps that have sent notifications will appear here'), findsOneWidget);
    expect(find.text('One step left: allow KH Go to read notifications'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('notices-switch')));
    await tester.pumpAndSettle();
    expect(notices.enables, [true]);
    expect(find.text('One step left: allow KH Go to read notifications'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('notices-allow')));
    await tester.pumpAndSettle();
    expect(notices.enables, [true, true]);

    // Back from the system page with the grant: the page reads it again.
    notices.granted = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('One step left: allow KH Go to read notifications'), findsNothing);
    expect(find.text('WeChat'), findsOneWidget);
  });

  testWidgets('choosing a level for an app sends it to the listener', (tester) async {
    final notices = _Notices()
      ..enabled = true
      ..received = 5
      ..said = 1;
    await pump(tester, notices);
    expect(find.text('5 received today · She said it 1 time'), findsOneWidget);
    expect(find.text('Do not look'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('notice-app-com.tencent.mm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notice-level-remember')));
    await tester.pumpAndSettle();

    expect(notices.levels, {'com.tencent.mm': CompanionNoticeLevel.remember});
    expect(find.text('Will remember'), findsOneWidget);
  });
}
