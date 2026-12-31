// 本机引擎 → Linux 环境 (iOS): what the section offers in each state, and what it asks the
// installer to do.

import 'dart:async';

import 'package:kh_app/runtime/ios_guest.dart';
import 'package:kh_app/runtime/runtime_bridge.dart';
import 'package:kh_app/runtime/runtime_state.dart';
import 'package:kh_app/state/ios_guest_state.dart';
import 'package:kh_app/ui/engine/linux_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../safe_mode/support.dart';
import '../shell/golden_harness.dart';

IosGuestStatus _status(
  String phase, {
  bool available = true,
  bool installed = false,
  bool busy = false,
  bool suspended = false,
}) => IosGuestStatus(
  phase: phase,
  available: available,
  installed: installed,
  usable: installed && available && !busy && !suspended,
  busy: busy,
  suspended: suspended,
  suspendedReason: suspended ? 'crashed' : null,
  version: installed ? '3.24.4' : null,
);

class _Installer implements GuestInstaller {
  _Installer(this.current);

  IosGuestStatus current;
  final calls = <String>[];
  final _events = StreamController<Map<Object?, Object?>>.broadcast();
  Completer<IosGuestStatus>? installing;
  PlatformException? failure;

  void emit(Map<Object?, Object?> event) => _events.add(event);

  @override
  Stream<Map<Object?, Object?>> get events => _events.stream;
  @override
  Future<IosGuestStatus> status() async => current;
  @override
  Future<IosGuestStatus> install() async {
    calls.add('install');
    if (failure case final error?) throw error;
    installing = Completer();
    return installing!.future;
  }

  @override
  Future<IosGuestStatus> uninstall() async {
    calls.add('uninstall');
    return current = _status('notInstalled');
  }

  @override
  Future<IosGuestStatus> resume() async {
    calls.add('resume');
    if (failure case final error?) throw error;
    return current = _status('installed', installed: true);
  }

  @override
  Future<bool> cancel() async {
    calls.add('cancel');
    return true;
  }

  @override
  Future<Map<String, int>> usage() async => {'totalBytes': 9 * 1024 * 1024};
}

void main() {
  late _Installer installer;
  late RecordingRuntime runtime;
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

  Future<void> show(WidgetTester tester, {RuntimePhase engine = RuntimePhase.installed}) async {
    usePhoneSurface(tester);
    runtime = RecordingRuntime(LocalRuntimeState(loaded: true, status: RuntimeStatus(phase: engine)));
    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        home: const Scaffold(body: SingleChildScrollView(child: LinuxSection())),
        overrides: [
          guestInstallerProvider.overrideWithValue(installer),
          localRuntimeProvider.overrideWith(() => runtime),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('an app built without Linux offers nothing', (tester) async {
    installer = _Installer(_status('notInstalled', available: false));
    await show(tester);
    expect(find.text('Linux environment'), findsNothing);
  }, variant: ios);

  testWidgets('not installed: one tap starts it, the steps show, and it can be stopped', (tester) async {
    installer = _Installer(_status('notInstalled'));
    await show(tester);
    expect(find.text('Linux environment'), findsOneWidget);
    await tester.tap(find.text('Install the Linux environment'));
    await tester.pump();
    expect(installer.calls, ['install']);

    installer.emit({
      'type': 'status',
      'status': {'phase': 'downloading', 'available': true, 'busy': true},
    });
    installer.emit({'type': 'progress', 'step': 'download', 'done': 1, 'total': 2});
    await tester.pump();
    await tester.pump();
    expect(find.text('Downloading · 50%'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(installer.calls, ['install', 'cancel']);

    // Past the point of no return there's nothing to cancel.
    installer.emit({'type': 'progress', 'step': 'publish', 'done': 0, 'total': 1});
    await tester.pump();
    await tester.pump();
    expect(find.text('Finishing · 0%'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
  }, variant: ios);

  testWidgets('installed: what it is, its size, and a confirmed uninstall', (tester) async {
    installer = _Installer(_status('installed', installed: true));
    await show(tester);
    expect(find.text('Alpine 3.24.4'), findsOneWidget);
    expect(find.text('9.0 MB'), findsOneWidget);
    await tester.tap(find.text('Uninstall the Linux environment'));
    await tester.pumpAndSettle();
    expect(installer.calls, isEmpty);
    await tester.tap(find.text('Uninstall').last);
    await tester.pumpAndSettle();
    expect(installer.calls, ['uninstall']);
    expect(find.text('Install the Linux environment'), findsOneWidget);
  }, variant: ios);

  testWidgets('installed while the engine runs: it says the engine has to restart', (tester) async {
    installer = _Installer(_status('notInstalled'));
    await show(tester, engine: RuntimePhase.running);
    await tester.tap(find.text('Install the Linux environment'));
    await tester.pump();
    installer.installing!.complete(installer.current = _status('installed', installed: true));
    await tester.pump();
    await tester.pump();
    expect(find.text('Installed. Restart the engine on this phone for commands to use it.'), findsOneWidget);
    await runtime.stop();
    runtime.emit(const LocalRuntimeState(loaded: true, status: RuntimeStatus(phase: RuntimePhase.running)));
    await tester.pump();
    expect(find.text('Installed. Restart the engine on this phone for commands to use it.'), findsNothing);
  }, variant: ios);

  testWidgets('installing before first start does not ask for a redundant restart', (tester) async {
    installer = _Installer(_status('notInstalled'));
    await show(tester);
    await tester.tap(find.text('Install the Linux environment'));
    await tester.pump();
    installer.installing!.complete(installer.current = _status('installed', installed: true));
    await tester.pump();
    runtime.emit(const LocalRuntimeState(loaded: true, status: RuntimeStatus(phase: RuntimePhase.running)));
    await tester.pump();
    expect(find.textContaining('Restart the engine'), findsNothing);
    expect(find.text('Alpine 3.24.4'), findsOneWidget);
  }, variant: ios);

  testWidgets('a failed download says why; a cancelled one says nothing', (tester) async {
    installer = _Installer(_status('notInstalled'))..failure = PlatformException(code: 'ios_guest_network');
    await show(tester);
    await tester.tap(find.text('Install the Linux environment'));
    await tester.pump();
    await tester.pump();
    expect(find.text('The download didn\'t work. Check the connection and try again.'), findsOneWidget);

    installer.failure = PlatformException(code: 'ios_guest_cancelled');
    await tester.tap(find.text('Install the Linux environment'));
    await tester.pump();
    await tester.pump();
    expect(find.text('The download didn\'t work. Check the connection and try again.'), findsNothing);
  }, variant: ios);

  testWidgets('paused after a run that did not finish: it says why, and one tap turns it back on', (tester) async {
    installer = _Installer(_status('installed', installed: true, suspended: true));
    await show(tester, engine: RuntimePhase.running);
    expect(find.text('Paused'), findsOneWidget);
    expect(find.textContaining('Linux is paused to prevent repeat crashes'), findsOneWidget);
    await tester.tap(find.text('Turn Linux back on'));
    await tester.pump();
    await tester.pump();
    expect(installer.calls, ['resume']);
    expect(find.text('Paused'), findsNothing);
    expect(find.text('Turn Linux back on'), findsNothing);
    expect(find.text('Turned back on. Restart the local engine for commands to use it.'), findsOneWidget);
    await runtime.stop();
    runtime.emit(const LocalRuntimeState(loaded: true, status: RuntimeStatus(phase: RuntimePhase.running)));
    await tester.pump();
    expect(find.text('Turned back on. Restart the local engine for commands to use it.'), findsNothing);
  }, variant: ios);

  testWidgets('turning it back on while Linux is still busy says to wait', (tester) async {
    installer = _Installer(_status('installed', installed: true, suspended: true))
      ..failure = PlatformException(code: 'ios_guest_busy');
    await show(tester);
    await tester.tap(find.text('Turn Linux back on'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Linux is still in use. Try again once the command stops, or reopen the app.'), findsOneWidget);
    expect(find.text('Turn Linux back on'), findsOneWidget);
  }, variant: ios);
}
