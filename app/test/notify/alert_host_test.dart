// The in-app half: banner over any page, tap routing (notification or banner),
// and the "is the chat on screen" signal (lib/ui/notify/chat_alert_host.dart).

import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/bots_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/state/notify_state.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/state/workspaces_state.dart';
import 'package:dsh_app/ui/common/discard_guard.dart';
import 'package:dsh_app/ui/notify/chat_alert_host.dart';
import 'package:dsh_app/ui/shell/home_shell.dart';
import 'package:dsh_app/ui/shell/sessions_drawer.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';
import '../shell/golden_harness.dart' as shell;
import 'support.dart';

class _Local extends LocalConnectionController {
  _Local(this.connection);

  final HostConnection connection;

  @override
  Future<HostConnection?> build() async => connection;
}

/// The drawer's workspace switcher would open a socket on the fake host.
class _Workspaces extends WorkspacesController {
  @override
  WorkspacesState build() => const WorkspacesState();
}

class _Sessions extends SessionsController {
  @override
  Future<List<SessionSummary>> build() async => const [];

  @override
  Future<void> archive(String sessionId) async {
    ref.read(currentSessionProvider.notifier).select(null);
    state = const AsyncData([]);
  }
}

void main() {
  late FakeNotifyChannel channel;
  late FakeAlertSource source;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    channel = FakeNotifyChannel();
    source = FakeAlertSource()..sessions = [session('s1', title: 'Fix login button'), session('s2', title: 'Dark mode')];
  });

  Future<ProviderContainer> pumpHome(
    WidgetTester tester, {
    NotifySystemStatus? system,
    Widget? page,
    bool drawer = false,
  }) async {
    if (system != null) channel.system = system;
    final conn = fakeHostConnection();
    await tester.pumpWidget(
      testApp(
        drawer
            ? HomeShell(initiallyOpen: true, chatBuilder: (_) => const SizedBox.expand())
            : Scaffold(
                body: Builder(
                  builder: (context) => Column(
                    children: [
                      const ChatAlertHost(),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => page ?? const Scaffold(body: Center(child: Text('Settings page'))),
                          ),
                        ),
                        child: const Text('Open settings'),
                      ),
                    ],
                  ),
                ),
              ),
        overrides: [
          localRuntimeProvider.overrideWith(StaticRuntime.new),
          settingsProvider.overrideWith(() => shell.FakeSettings(const AppSettings(loaded: true))),
          sessionsProvider.overrideWith(_Sessions.new),
          workspacesProvider.overrideWith(_Workspaces.new),
          dsBotApiFactoryProvider.overrideWithValue((_) => null),
          notifyChannelProvider.overrideWithValue(channel),
          alertSourceFactoryProvider.overrideWithValue((_) => source),
          alertTimingProvider.overrideWithValue((announce: Duration.zero, reconcile: const Duration(seconds: 1))),
          localConnectionProvider.overrideWith(() => _Local(conn)),
          activeConnectionProvider.overrideWithValue(AsyncData(conn)),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    return ProviderScope.containerOf(tester.element(find.byType(ChatAlertHost)));
  }

  Future<void> openPage(WidgetTester tester) async {
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings page'), findsOneWidget);
  }

  testWidgets('a pushed page means the chat is not on screen', (tester) async {
    final container = await pumpHome(tester);
    expect(container.read(chatOnScreenProvider), isTrue);
    await openPage(tester);
    expect(container.read(chatOnScreenProvider), isFalse);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(container.read(chatOnScreenProvider), isTrue);
  });

  testWidgets('a notification tap pops back to the chat and opens the session', (tester) async {
    final container = await pumpHome(tester);
    await openPage(tester);
    channel.tapController.add(const NotifyTap(host: HostRef.local, sessionId: 's2', kind: 'done'));
    await tester.pumpAndSettle();
    expect(find.text('Settings page'), findsNothing);
    expect(container.read(currentSessionProvider), 's2');
    expect(container.read(activeHostProvider), HostRef.local);
  });

  testWidgets('the banner shows over a pushed page and opens its conversation', (tester) async {
    final container = await pumpHome(tester);
    await openPage(tester);
    source.emit(approval('e1', 's1'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Fix login button'), findsOneWidget);
    expect(find.text('Needs approval: Run command'), findsOneWidget);

    await tester.tap(find.text('Fix login button'));
    await tester.pumpAndSettle();
    expect(find.text('Settings page'), findsNothing);
    expect(container.read(currentSessionProvider), 's1');
    expect(find.text('Needs approval: Run command'), findsNothing);
    expect(channel.cancelledGroups, contains('local:local|s1'));
  });

  testWidgets('the banner hides by itself after a few seconds', (tester) async {
    await pumpHome(tester);
    source.outcomes['s2'] = outcome(9, 'completed', reply: 'Done');
    source.emit(const SessionStatusEvent('s2', true));
    source.emit(const SessionStatusEvent('s2', false));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Completed · Done'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Completed · Done'), findsNothing);
    expect(channel.shown, isEmpty, reason: 'foreground: banner only');
  });

  testWidgets('swiping the banner up dismisses it', (tester) async {
    await pumpHome(tester);
    source.emit(question('q1', 's1', ['Which database should be used?']));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Question for you: Which database should be used?'), findsOneWidget);
    await tester.drag(find.text('Question for you: Which database should be used?'), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(find.text('Question for you: Which database should be used?'), findsNothing);
  });

  testWidgets('Notification asks first: Cancel keeps the form, host, and conversation; only Discard switches', (tester) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    final container = await pumpHome(
      tester,
      page: DiscardGuard(
        listenable: text,
        isDirty: () => text.text.isNotEmpty,
        child: Scaffold(
          body: Column(
            children: [
              const Text('Settings page'),
              TextField(controller: text),
            ],
          ),
        ),
      ),
    );
    await openPage(tester);
    await tester.enterText(find.byType(TextField), 'Draft');
    final beforeSession = container.read(currentSessionProvider);
    final beforeHost = container.read(activeHostProvider);
    const target = HostRef.ssh('lab');
    channel.tapController.add(const NotifyTap(host: target, sessionId: 's2', kind: 'done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Settings page'), findsOneWidget);
    expect(text.text, 'Draft');
    expect(container.read(currentSessionProvider), beforeSession);
    expect(container.read(activeHostProvider), beforeHost);
    channel.tapController.add(const NotifyTap(host: target, sessionId: 's2', kind: 'done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Settings page'), findsNothing);
    expect(container.read(currentSessionProvider), 's2');
    expect(container.read(activeHostProvider), target);
  });

  testWidgets('A normal PopScope doesn’t intercept the banner going back to home', (tester) async {
    final container = await pumpHome(
      tester,
      page: const PopScope(
        canPop: false,
        child: Scaffold(body: Center(child: Text('Settings page'))),
      ),
    );
    await openPage(tester);
    source.emit(approval('e1', 's1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix login button'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.text('Settings page'), findsNothing);
    expect(container.read(currentSessionProvider), 's1');
  });

  bool drawerVisible(WidgetTester tester) => tester
      .widget<Visibility>(
        find
            .ancestor(
              of: find.byType(SessionsDrawer, skipOffstage: false),
              matching: find.byType(Visibility, skipOffstage: false),
            )
            .first,
      )
      .visible;

  testWidgets('After the banner opens a conversation, the drawer closes with animation', (tester) async {
    final container = await pumpHome(tester, drawer: true);
    expect(drawerVisible(tester), isTrue);
    source.emit(approval('e1', 's1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix login button'));
    await tester.pumpAndSettle();
    expect(drawerVisible(tester), isFalse);
    expect(container.read(currentSessionProvider), 's1');
  });

  testWidgets('A system notification collapses the drawer directly without animation', (tester) async {
    final container = await pumpHome(tester, drawer: true);
    channel.tapController.add(const NotifyTap(host: HostRef.local, sessionId: 's2', kind: 'done'));
    // The handler resumes after its (empty) discard check, then one frame.
    await tester.pump();
    await tester.pump();
    expect(drawerVisible(tester), isFalse);
    expect(container.read(currentSessionProvider), 's2');
  });

  testWidgets('Switching hosts and archiving the current conversation don’t close the drawer', (tester) async {
    final container = await pumpHome(tester, drawer: true);
    container.read(activeHostProvider.notifier).select(const HostRef.ssh('lab'));
    await tester.pumpAndSettle();
    expect(drawerVisible(tester), isTrue);
    container.read(currentSessionProvider.notifier).select('s1');
    await container.read(sessionsProvider.notifier).archive('s1');
    await tester.pumpAndSettle();
    expect(drawerVisible(tester), isTrue);
  });

  testWidgets('The banner’s screen reader offers tap and close actions', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHome(tester);
    source.emit(approval('e1', 's1'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(AlertBanner)),
      matchesSemantics(
        label: 'Fix login button，Needs approval: Run command',
        isButton: true,
        isLiveRegion: true,
        hasTapAction: true,
        hasDismissAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('A screen-reader approval doesn’t auto-dismiss; a completion notification stays for twelve seconds', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      accessibleNavigation: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final container = await pumpHome(tester);
    source.emit(approval('e1', 's1'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Needs approval: Run command'), findsOneWidget);
    container.read(chatAlertsProvider.notifier).dismissBanner(container.read(chatAlertsProvider)!);
    await tester.pumpAndSettle();
    source.outcomes['s2'] = outcome(9, 'completed', reply: 'Done');
    source.emit(const SessionStatusEvent('s2', true));
    source.emit(const SessionStatusEvent('s2', false));
    await tester.pumpAndSettle();
    expect(find.text('Completed · Done'), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
    expect(find.text('Completed · Done'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Completed · Done'), findsNothing);
  });

  testWidgets('without the native module nothing starts', (tester) async {
    await pumpHome(tester, system: const NotifySystemStatus.unavailable());
    source.emit(approval('e1', 's1'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Fix login button'), findsNothing);
    expect(source.listCalls, 0);
  });

  testWidgets('failed banner stays for 6 seconds before hiding', (tester) async {
    await pumpHome(tester);
    source.outcomes['s2'] = outcome(12, 'error', error: const LlmFailure(message: 'rate limit', code: 'RATE_LIMIT'));
    source.emit(const SessionStatusEvent('s2', true));
    source.emit(const SessionStatusEvent('s2', false));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('出错了 · 请求太频繁，稍后再试'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('出错了 · 请求太频繁，稍后再试'), findsOneWidget, reason: 'failed banners stay 6s, not 4s');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('出错了 · 请求太频繁，稍后再试'), findsNothing);
  });
}
