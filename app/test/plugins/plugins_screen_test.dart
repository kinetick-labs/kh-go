import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/ui/plugins/installed_tab.dart';
import 'package:kh_app/ui/plugins/plugins_screen.dart';
import 'package:kh_app/ui/theme/theme.dart';
import 'package:kh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_plugin_host.dart';

void main() {
  testWidgets('插件页只列出本机已安装插件，不含市场入口', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final carrier = FakePluginCarrier();
    final client = DshClient.withCarrier(carrier);
    await tester.pumpWidget(
      ProviderScope(
        overrides: pluginOverrides(fakeHost(client)),
        child: MaterialApp(
          theme: buildLightTheme(),
          locale: const Locale('en'),
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: L10n.localizationsDelegates,
          home: const PluginsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(InstalledPluginsSliver), findsOneWidget);
    expect(find.textContaining('市场'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
