// 「Cordis」: the native mirror of the official Cordis panel. Grouping and
// states, the plugin sheet and its Remote calls, the KH Go Web hand-off, and
// goldens (light + dark). Regenerate the goldens with
// `flutter test --update-goldens test/cordis`.

import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/cordis_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/ui/cordis/cordis_page.dart';
import 'package:dsh_app/ui/cordis/cordis_plugin_sheet.dart';
import 'package:dsh_app/ui/web/web_target.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../plugins/support/fake_plugin_host.dart';
import '../shell/golden_harness.dart';
import 'support.dart';

Future<void> _pump(WidgetTester tester, List<Override> overrides) async {
  usePhoneSurface(tester);
  await tester.pumpWidget(goldenApp(home: const CordisPage(), brightness: Brightness.light, overrides: overrides));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _openSheet(WidgetTester tester, String name) async {
  await tester.tap(find.text(name));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// A Host serving the sample inventory through the real providers.
class _Host {
  _Host() : carrier = FakePluginCarrier() {
    client = DshClient.withCarrier(carrier);
    carrier.handlers['dynamicCordisRunner/inventory'] = (_) => rows;
    carrier.handlers['dynamicCordisRunner/stopFromPanel'] = (_) => {'ok': true};
    carrier.handlers['dynamicCordisRunner/undefineFromPanel'] = (_) => {'ok': true, 'wasRunning': true};
  }

  final FakePluginCarrier carrier;
  late final DshClient client;
  List<Object?> rows = [...sampleCordisRows];

  List<Override> get overrides => [
    activeConnectionProvider.overrideWithValue(AsyncData(fakeHost(client))),
    sessionsProvider.overrideWith(() => FakeSessions(cordisSessions)),
    currentSessionProvider.overrideWith(() => FakeCurrentSession('s1')),
  ];
}

class _RelayCarrier extends FakePluginCarrier {
  @override
  bool allowsEndpoint(String endpoint) => !endpoint.startsWith('dynamicCordisRunner/');
}

void main() {
  group('state', () {
    test('groups: this conversation first, waiting rows first in each', () {
      final groups = cordisGroups(samplePlugins, 's1');
      expect(groups.current.map((p) => p.name), ['Build notifications', 'Desktop clock']);
      expect(groups.others.map((p) => p.name), ['Translation assistant', 'Weather card']);
      final none = cordisGroups(samplePlugins, null);
      expect(none.current, isEmpty);
      expect(none.others, hasLength(4));
    });

    test('labels and failure lines', () {
      expect(samplePlugins.map((p) => cordisStatusLabel(p.status)), ['Running', 'Pending confirmation', 'Run failed', 'Not running']);
      expect(cordisFailureText(samplePlugins[2].failure!), 'Background part failed to start');
      expect(cordisMakeup(samplePlugins[0].shown!), 'Background & UI');
      expect(cordisMakeup(samplePlugins[2].shown!), 'Background only');
      expect(cordisMakeup(samplePlugins[3].shown!), 'UI only');
    });

    test('the inventory is read again on cordis/* announcements', () async {
      final host = _Host();
      addTearDown(host.client.close);
      final container = ProviderContainer(overrides: host.overrides);
      addTearDown(container.dispose);
      container.listen(cordisInventoryProvider, (_, _) {});
      await host.client.mux.ready(timeout: const Duration(seconds: 2));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect((await container.read(cordisInventoryProvider.future))!, hasLength(4));
      final before = host.carrier.argsOf('dynamicCordisRunner/inventory').length;

      host.rows = [sampleCordisRows.first];
      host.carrier.emit('cordis/dynamic-retract', {'pluginId': 'notify-c3d4'});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(host.carrier.argsOf('dynamicCordisRunner/inventory').length, before + 1);
      expect((await container.read(cordisInventoryProvider.future))!.single.pluginId, 'clock-a1b2');

      // Other announcements leave it alone.
      host.carrier.emit('plugin-manager/changed', {'reason': 'install'});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(host.carrier.argsOf('dynamicCordisRunner/inventory').length, before + 1);
    });

    test('the relay tunnel cannot reach Cordis', () {
      final client = DshClient.withCarrier(_RelayCarrier());
      addTearDown(client.close);
      final container = ProviderContainer(
        overrides: [activeConnectionProvider.overrideWithValue(AsyncData(fakeHost(client, kind: HostKind.relay)))],
      );
      addTearDown(container.dispose);
      expect(container.read(cordisReachProvider), CordisReach.unsupported);
    });
  });

  group('page', () {
    testWidgets('both groups, with names, purposes and states', (tester) async {
      await _pump(tester, cordisOverrides());
      expect(find.text('Current chat'), findsOneWidget);
      expect(find.text('Other chats'), findsOneWidget);
      for (final text in ['Desktop clock', 'Show time and date in the sidebar', 'Build notifications', 'Translation assistant', 'Weather card']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      for (final label in ['Running', 'Pending confirmation', 'Run failed', 'Not running']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // Waiting for an answer comes first in its group.
      expect(tester.getTopLeft(find.text('Build notifications')).dy, lessThan(tester.getTopLeft(find.text('Desktop clock')).dy));
    });

    testWidgets('one group needs no titles', (tester) async {
      await _pump(tester, cordisOverrides(plugins: samplePlugins.where((p) => p.agentId != 's1').toList()));
      expect(find.text('Current chat'), findsNothing);
      expect(find.text('Other chats'), findsNothing);
      expect(find.text('Translation assistant'), findsOneWidget);
    });

    testWidgets('empty and unreachable states', (tester) async {
      await _pump(tester, cordisOverrides(plugins: const []));
      expect(find.text('No dynamic plugins yet'), findsOneWidget);
      await _pump(tester, cordisOverrides(reach: CordisReach.unsupported));
      expect(find.text('This connection cannot see Cordis'), findsOneWidget);
    });
  });

  group('sheet', () {
    testWidgets('facts, and Open in web version lands on the panel in its conversation', (tester) async {
      final opened = <DshWebTarget>[];
      await _pump(tester, [
        ...cordisOverrides(),
        cordisWebOpenerProvider.overrideWithValue((context, ref, target) => opened.add(target)),
      ]);
      await _openSheet(tester, 'Desktop clock');
      final sheet = find.byType(CordisPluginSheet);
      Finder inSheet(String text) => find.descendant(of: sheet, matching: find.text(text));
      expect(inSheet('Show time and date in the sidebar'), findsOneWidget);
      expect(inSheet('Running'), findsOneWidget);
      expect(inSheet('Make a desktop clock plugin'), findsOneWidget);
      expect(inSheet('2'), findsOneWidget);
      expect(inSheet('Background & UI'), findsOneWidget);

      await tester.tap(inSheet('Open in web version'));
      await tester.pump();
      expect(opened, [const DshWebTarget(sessionId: 's1', panel: DshWebPanel.cordis)]);
    });

    testWidgets('a stopped plugin cannot be stopped again', (tester) async {
      await _pump(tester, cordisOverrides());
      await _openSheet(tester, 'Weather card');
      final stop = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Stop'));
      expect(stop.onPressed, isNull);
      final remove = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Remove'));
      expect(remove.onPressed, isNotNull);
    });

    testWidgets('a failure reads in words; the Host message is behind Details', (tester) async {
      await _pump(tester, cordisOverrides());
      await _openSheet(tester, 'Translation assistant');
      expect(find.text('Background part failed to start'), findsOneWidget);
      final message = find.textContaining('TypeError');
      expect(message, findsNothing);
      await tester.tap(find.text('Details'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(message, findsOneWidget);
      expect(find.text('Collapse'), findsOneWidget);
    });

    testWidgets('Stop calls stopFromPanel with the owner and the plugin', (tester) async {
      final host = _Host();
      addTearDown(host.client.close);
      await _pump(tester, host.overrides);
      await _openSheet(tester, 'Desktop clock');
      host.rows = [
        {...sampleCordisRows.first, 'activeRun': null, 'latestRun': attempt('pkg-2', 'stopped')},
        ...sampleCordisRows.skip(1),
      ];
      await tester.tap(find.widgetWithText(OutlinedButton, 'Stop'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(host.carrier.argsOf('dynamicCordisRunner/stopFromPanel'), [
        {'agentId': 's1', 'pluginId': 'clock-a1b2'},
      ]);
      // The sheet follows the inventory read after it.
      expect(find.descendant(of: find.byType(CordisPluginSheet), matching: find.text('Not running')), findsOneWidget);
    });

    testWidgets('Remove confirms, calls undefineFromPanel, closes and says so', (tester) async {
      final host = _Host();
      addTearDown(host.client.close);
      await _pump(tester, host.overrides);
      await _openSheet(tester, 'Desktop clock');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Remove'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Remove "Desktop clock"?'), findsOneWidget);
      expect(find.text('Will stop it and delete all 2 versions.'), findsOneWidget);
      host.rows = [...sampleCordisRows.skip(1)];
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(host.carrier.argsOf('dynamicCordisRunner/undefineFromPanel'), [
        {'agentId': 's1', 'pluginId': 'clock-a1b2'},
      ]);
      expect(find.byType(CordisPluginSheet), findsNothing);
      expect(find.text('Removed'), findsOneWidget);
    });

    testWidgets('a failed stop says so inside the sheet', (tester) async {
      final host = _Host();
      addTearDown(host.client.close);
      host.carrier.handlers['dynamicCordisRunner/stopFromPanel'] = (_) =>
          throw const DshRemoteException('session/not-found', 'session "s1" not found');
      await _pump(tester, host.overrides);
      await _openSheet(tester, 'Desktop clock');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Stop'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Failed to stop: this conversation no longer exists'), findsOneWidget);
    });
  });

  group('goldens', () {
    goldenBoth('cordis', () => const CordisPage(), overrides: cordisOverrides);
    goldenBoth('cordis_empty', () => const CordisPage(), overrides: () => cordisOverrides(plugins: const []));
    goldenBoth(
      'cordis_sheet',
      () => const CordisPage(),
      overrides: cordisOverrides,
      before: (tester) async {
        await _openSheet(tester, 'Translation assistant');
        await tester.tap(find.text('Details'));
        await tester.pump(const Duration(milliseconds: 600));
      },
    );
  });
}
