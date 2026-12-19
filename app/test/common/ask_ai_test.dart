//  "Ask AI"  (state/ask_ai.dart, ui/common/ask_ai.dart): what goes into the new
// conversation's composer on each kind of host, that every entry closes the
// pages above the chat and queues its own question, that the bar key mirrors
// the back key, and that Web mode shows no entry at all.

import 'dart:convert';
import 'dart:io';

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/ask_ai.dart';
import 'package:dsh_app/state/compose_inbox.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/common/ask_ai.dart';
import 'package:dsh_app/ui/common/list_page_row.dart';
import 'package:dsh_app/ui/common/risk_notice.dart';
import 'package:dsh_app/ui/features/permission_page.dart';
import 'package:dsh_app/ui/settings/settings_screen.dart';
import 'package:dsh_app/ui/settings/settings_widgets.dart';
import 'package:dsh_app/ui/shell/page_frame.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../phone/support.dart' show FixedActiveHost;
import '../plugins/support/fake_plugin_host.dart';
import '../shell/golden_harness.dart';

/// The bundled guide pages, as a map (tests don't read the asset bundle).
Future<String> _pages(String asset) async => switch (asset) {
  'assets/skills/dsh-go-guide/zh-04-phone-control.md' => '# Phone control\nLet KH Go see the screen.',
  'assets/skills/dsh-go-guide/en-04-phone-control.md' => '# Phone control\nLet KH Go read the screen.',
  'assets/skills/dsh-go-guide/zh-03-engine-hosts.md' => '# Local engine and remote host',
  'assets/skills/dsh-go-guide/en-03-engine-hosts.md' => '# Local engine and remote host',
  _ => throw StateError('no asset $asset'),
};

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('what the composer gets', () {
    test('the route follows the host', () {
      expect(guideRouteFor(local: true, filesAllowed: false), GuideRoute.skill);
      expect(guideRouteFor(local: false, filesAllowed: true), GuideRoute.attachment);
      expect(guideRouteFor(local: false, filesAllowed: false), GuideRoute.none);
    });

    test("this phone's engine: the skill's /name and the question", () async {
      final request = await askAiRequest(AskAiTopic.phoneControl, route: GuideRoute.skill, read: _pages);
      expect(request.text, '/dsh-go-guide How does phone control work, and what are the risks?');
      expect(request.attachments, isEmpty);
      expect(request.note, isNull);
    });

    test('a remote host that takes files: the matching guide page rides along', () async {
      final request = await askAiRequest(AskAiTopic.phoneControl, route: GuideRoute.attachment, read: _pages);
      expect(request.text, 'About the KH Go app: How does phone control work, and what are the risks?\nPlease answer from the attached guide.');
      final file = request.attachments.single;
      expect(file.name, 'dsh-go-guide-phone-control.md');
      expect(file.isImage, isFalse);
      expect(utf8.decode(file.bytes), '# Phone control\nLet KH Go read the screen.');
      expect(request.note, isNull);
    });

    test('English picks the English page', () async {
      final request = await askAiRequest(
        AskAiTopic.phoneControl,
        route: GuideRoute.attachment,
        read: _pages,
        english: true,
      );
      expect(utf8.decode(request.attachments.single.bytes), startsWith('# Phone control'));
    });

    test('a host without files, or a page that cannot be read: the question and a note', () async {
      for (final request in [
        await askAiRequest(AskAiTopic.remote, route: GuideRoute.none, read: _pages),
        await askAiRequest(AskAiTopic.plugins, route: GuideRoute.attachment, read: _pages),
      ]) {
        expect(request.text, startsWith('About the KH Go app:'));
        expect(request.attachments, isEmpty);
        expect(request.note, 'This host doesn’t have the KH Go guide, so answers may be off');
      }
    });

    test('every topic names a guide page that ships with the app', () {
      final manifest = jsonDecode(
        // Read from disk: the same file the asset bundle carries.
        File('assets/skills/dsh-go-guide/manifest.json').readAsStringSync(),
      );
      final files = (manifest as Map)['files'] as Map;
      for (final topic in AskAiTopic.values) {
        for (final english in [false, true]) {
          final asset = guidePageAsset(topic.guidePage, english: english);
          final manifestName = asset.split('/').last.replaceFirst(RegExp(r'^(zh|en)-'), '');
          expect(files.keys, contains(manifestName), reason: '$topic → $asset');
        }
        expect(topic.question, isNotEmpty);
      }
    });
  });

  group('the bar key', () {
    Future<void> pumpPage(
      WidgetTester tester, {
      HostRef host = const HostRef.ssh('pc'),
      List<Override> overrides = const [],
    }) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        goldenApp(
          brightness: Brightness.light,
          overrides: [
            activeHostProvider.overrideWith(() => FixedActiveHost(host)),
            activeConnectionProvider.overrideWithValue(const AsyncValue.data(null)),
            guidePageReaderProvider.overrideWithValue(_pages),
            ...overrides,
          ],
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AppPage.list(
                        title: 'Remote host',
                        actions: const [AskAiButton(AskAiTopic.remote)],
                        children: const [SizedBox(height: 400)],
                      ),
                    ),
                  ),
                  child: const Text('Enter'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Enter'));
      await tester.pumpAndSettle();
    }

    testWidgets('mirrors the back key: same 44 circle, same distance from its edge', (tester) async {
      await pumpPage(tester);
      final back = tester.getRect(find.byTooltip('Back'));
      final ask = tester.getRect(find.byTooltip('Ask AI'));
      final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(ask.size, const Size(44, 44));
      expect(ask.size, back.size);
      expect(ask.top, back.top);
      expect(width - ask.right, moreOrLessEquals(back.left, epsilon: .01));
      expect(find.descendant(of: find.byTooltip('Ask AI'), matching: find.byIcon(AppIcons.askAi)), findsOneWidget);
    });

    testWidgets('closes the page and queues the question with the guide page for an SSH host', (tester) async {
      await pumpPage(tester);
      await tester.tap(find.byTooltip('Ask AI'));
      await tester.pumpAndSettle();
      expect(find.byType(AppPage), findsNothing, reason: 'back at the chat');
      final request = _container(tester).read(composeInboxProvider).single;
      expect(
        request.text,
        startsWith('About the KH Go app: How do I connect my own computer or server, and how is that different from this phone?'),
      );
      expect(request.attachments.single.name, 'dsh-go-guide-engine-hosts.md');
    });

    testWidgets('on KH Go Remote, which takes no files: the question and the note', (tester) async {
      await pumpPage(tester, host: const HostRef.relay('r'));
      await tester.tap(find.byTooltip('Ask AI'));
      await tester.pumpAndSettle();
      final request = _container(tester).read(composeInboxProvider).single;
      expect(request.attachments, isEmpty);
      expect(request.note, isNotNull);
    });

    testWidgets('not in web mode', (tester) async {
      await pumpPage(tester, overrides: [askAiAvailableProvider.overrideWithValue(false)]);
      expect(find.byTooltip('Ask AI'), findsNothing);
      // The title stays centred on the bar.
      final title = tester.getRect(find.descendant(of: find.byType(NavigationToolbar), matching: find.text('Remote host')));
      expect(title.center.dx, moreOrLessEquals(195, epsilon: .5));
    });
  });

  group('Settings', () {
    Future<FakeSettings> pumpSettings(WidgetTester tester, {List<Override> overrides = const []}) async {
      usePhoneSurface(tester);
      final settings = FakeSettings(const AppSettings(loaded: true));
      await tester.pumpWidget(
        goldenApp(
          home: const SettingsScreen(),
          brightness: Brightness.light,
          overrides: [
            activeHostProvider.overrideWith(() => FixedActiveHost(HostRef.local)),
            localRuntimeProvider.overrideWith(
              () => FakeRuntime(const LocalRuntimeState(loaded: true, status: runningStatus)),
            ),
            settingsProvider.overrideWith(() => settings),
            ...overrides,
          ],
        ),
      );
      await tester.pumpAndSettle();
      return settings;
    }

    testWidgets('About › Help asks the overview question', (tester) async {
      await pumpSettings(tester);
      await tester.scrollUntilVisible(find.text('Help'), 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      final row = find.widgetWithText(SettingsTile, 'Help');
      expect(find.descendant(of: row, matching: find.text('Ask AI')), findsOneWidget);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(_container(tester).read(composeInboxProvider).single.text, '/dsh-go-guide What can KH Go do, and where should I start?');
    });

    testWidgets('Usage Help is not there in web mode', (tester) async {
      await pumpSettings(tester, overrides: [askAiAvailableProvider.overrideWithValue(false)]);
      await tester.scrollUntilVisible(find.text('Community'), 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(SettingsTile, 'Community'), findsOneWidget);
      expect(find.widgetWithText(SettingsTile, 'Help'), findsNothing);
    });
  });

  group('Permissions', () {
    late FakePluginCarrier carrier;
    late DshClient client;

    setUp(() {
      carrier = FakePluginCarrier();
      client = DshClient.withCarrier(carrier);
      const options = [
        {'value': 'workspace-write', 'name': 'workspace-write'},
        {'value': 'danger-full-access', 'name': 'danger-full-access'},
      ];
      carrier.handlers['settings/describe'] = (_) => {
        'writable': true,
        'namespaces': [
          {
            'ns': 'permission',
            'value': {'defaultPreset': 'workspace-write'},
            'revision': 7,
          },
        ],
      };
      carrier.handlers['permissionPresets/catalog'] = (_) => {
        'options': options,
        'defaultOptions': options,
        'defaultPreset': 'workspace-write',
      };
    });
    tearDown(() => client.close());

    Future<void> pumpPermission(WidgetTester tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        goldenApp(
          home: const PermissionPage(),
          brightness: Brightness.light,
          overrides: [
            activeHostProvider.overrideWith(() => FixedActiveHost(HostRef.local)),
            activeConnectionProvider.overrideWithValue(AsyncData(fakeHost(client))),
            localRuntimeProvider.overrideWith(
              () => FakeRuntime(const LocalRuntimeState(loaded: true, status: runningStatus)),
            ),
            settingsProvider.overrideWith(() => FakeSettings(const AppSettings(loaded: true))),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Full permissions for new conversations asks every time; × leaves it off', (tester) async {
      await pumpPermission(tester);
      Future<void> pick() async {
        final row = find.text('Full access');
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
      }

      await pick();
      final notice = tester.widget<RiskNoticeSheet>(find.byType(RiskNoticeSheet)).notice;
      expect(notice.id, 'permission.full-access');
      expect(find.text('Turn on Full access?'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(SheetHeader), matching: find.byType(SheetIconButton)));
      await tester.pumpAndSettle();
      expect(_container(tester).read(settingsProvider).autoApproveCommands, isFalse);

      await pick();
      await tester.tap(find.byKey(const ValueKey('risk-confirm')));
      await tester.pumpAndSettle();
      // On this phone, Full permissions for new conversations is the app's own switch.
      expect(_container(tester).read(settingsProvider).autoApproveCommands, isTrue);
    });

    testWidgets('Access Phone Files names what AI may touch before asking the system', (tester) async {
      await pumpPermission(tester);
      final row = find.widgetWithText(ListPageRow, 'Access phone files');
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(find.text('Let AI access phone files?'), findsOneWidget);
      expect(find.text('AI can read and change your photos, downloads and documents. The engine restarts once.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Allow access'), findsOneWidget);
      // Ask AI from here: the switch stays off, the question goes to the chat.
      await tester.tap(find.text('Not sure? Ask AI'));
      await tester.pumpAndSettle();
      expect(find.byType(RiskNoticeSheet), findsNothing);
      expect(
        _container(tester).read(composeInboxProvider).single.text,
        '/dsh-go-guide With “Access phone files” on, which files can AI read and change, and how do I turn it off?',
      );
    });
  });

  test('English questions exist for every topic', () {
    AppLocale.use(AppLocale.en);
    addTearDown(() => AppLocale.use(AppLocale.en));
    for (final topic in AskAiTopic.values) {
      expect(RegExp(r'\?').allMatches(topic.question).length, 1, reason: '$topic');
      expect(topic.question, endsWith('?'));
    }
  });
}
