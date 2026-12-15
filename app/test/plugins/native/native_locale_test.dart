// The app ships one language, so the host is always told English: plugins get
// 'en' for titles and capabilities, and a system language change does not move
// it. A stream made while the app is away still closes after the background
// grace (the ping at 30 s keeps the silence timeout, also 60 s, from closing
// it first).

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/plugins/native/native_state.dart';
import 'package:dsh_app/state/plugins_state.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

final _answer = contributions([quickPlugin()]);
final _bilingualBundle = PluginBundle.fromJson({
  'name': 'locale-demo',
  'enabled': true,
  'installed': true,
  'meta': {
    'title': {'en': 'Bilingual plugin', 'zh': 'Bilingual plugin'},
  },
});

class _LocaleBridge extends FakeBridge {
  _LocaleBridge() : super(_answer);

  final asked = <String?>[];

  @override
  Future<DshGoContributions?> contributions(DshGoCaps caps, {DshGoContributions? previous}) {
    asked.add(caps.locale);
    return super.contributions(caps, previous: previous);
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => AppLocale.use(AppLocale.en));

  Future<void> closesAfterGrace(WidgetTester tester, _LocaleBridge bridge, DshGoStream stream) async {
    final held = stream.hold();
    await tester.pump();
    await held;
    await tester.pump(const Duration(seconds: 30));
    bridge.socket.push({'t': 'ping'});
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    expect(stream.link, DshGoLink.background);
    expect(bridge.socket.closedWith, 1000);
    stream.release();
  }

  const away = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.detached,
  ];
  for (final state in away.skip(1)) {
    testWidgets('a stream made while $state closes after the background grace', (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      for (final step in away.take(away.indexOf(state) + 1)) {
        tester.binding.handleAppLifecycleStateChanged(step);
      }
      final bridge = _LocaleBridge();
      final container = ProviderContainer(overrides: nativeOverrides(bridge));
      await closesAfterGrace(tester, bridge, container.read(nativeStreamProvider)!);
      container.dispose();
      await tester.pump();
    });
  }

  testWidgets('a stream made while paused closes after the grace', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    for (final step in away.take(3)) {
      tester.binding.handleAppLifecycleStateChanged(step);
    }
    final bridge = _LocaleBridge();
    final container = ProviderContainer(overrides: nativeOverrides(bridge));
    final stream = container.listen(nativeStreamProvider, (_, _) {});
    final first = stream.read()!;
    await tester.pump();
    await closesAfterGrace(tester, bridge, first);
    stream.close();
    container.dispose();
    await tester.pump();
  });

  test('the host is told English, whatever the system language is', () async {
    final binding = TestWidgetsFlutterBinding.instance;
    binding.platformDispatcher.localesTestValue = const [Locale('zh', 'CN')];
    addTearDown(binding.platformDispatcher.clearLocalesTestValue);
    final bridge = _LocaleBridge();
    final container = ProviderContainer(overrides: nativeOverrides(bridge));
    addTearDown(container.dispose);
    final stream = container.listen(nativeStreamProvider, (_, _) {});
    await container.read(installedPluginsProvider.future);
    await container.read(nativeRawContributionsProvider.future);
    await _settle();
    expect(container.read(nativeLocaleProvider), 'en');
    expect(container.read(nativeCapsProvider).locale, 'en');
    expect(bridge.asked.toSet(), {'en'});
    expect(AppLocale.isEnglish, isTrue);
    stream.close();
  });

  test('a system language change does not move the locale', () async {
    final binding = TestWidgetsFlutterBinding.instance;
    binding.platformDispatcher.localesTestValue = const [Locale('zh', 'CN')];
    addTearDown(binding.platformDispatcher.clearLocalesTestValue);
    final bridge = _LocaleBridge();
    final container = ProviderContainer(overrides: nativeOverrides(bridge));
    addTearDown(container.dispose);
    final locale = container.listen(nativeLocaleProvider, (_, _) {});
    expect(locale.read(), 'en');
    binding.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    binding.handleLocaleChanged();
    await _settle();
    expect(locale.read(), 'en');
    locale.close();
  });

  test('plugin title locale: the bundle falls back to its English title', () async {
    final bridge = FakeBridge(contributions([]));
    final container = ProviderContainer(overrides: [
      ...nativeOverrides(bridge, bundles: [_bilingualBundle]),
    ]);
    addTearDown(container.dispose);
    final title = container.listen(nativePluginTitleProvider(_bilingualBundle.name), (_, _) {});
    await container.read(installedPluginsProvider.future);
    await container.read(nativeRawContributionsProvider.future);
    await _settle();
    expect(title.read(), 'Bilingual plugin');
    title.close();
  });

  test('plugin title locale: a native contribution keeps precedence', () async {
    final bridge = FakeBridge(contributions([plugin(_bilingualBundle.name, title: '  Native title  ')]));
    final container = ProviderContainer(overrides: [
      ...nativeOverrides(bridge, bundles: [_bilingualBundle]),
    ]);
    addTearDown(container.dispose);
    final title = container.listen(nativePluginTitleProvider(_bilingualBundle.name), (_, _) {});
    await container.read(installedPluginsProvider.future);
    await container.read(nativeRawContributionsProvider.future);
    await _settle();
    expect(title.read(), 'Native title');
    title.close();
  });
}
