// Do Not Disturb mode's channel picker against the versioned status block: what each
// channel says about itself, that only an explicit tap picks one (root only
// after its notice), that a failure shows its own reason, that Keep is the
// in-use channel's own switch, and that an old native module keeps the
// three-way page.

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/ui/phone/background_preview.dart';
import 'package:dsh_app/state/phone_state.dart';
import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/common/list_page_row.dart';
import 'package:dsh_app/ui/common/risk_notice.dart';
import 'package:dsh_app/ui/phone/dnd_mode_page.dart';
import 'package:dsh_app/ui/phone/phone_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';
import 'support.dart';

/// The row of channel [title].
Finder channel(String title) => find.ancestor(of: find.text(title), matching: find.byType(ListPageRow)).first;

/// [text] inside the row of channel [title].
Finder inRow(String title, String text) => find.descendant(of: channel(title), matching: find.text(text));

ButtonStyleButton button(WidgetTester tester, String label) => tester.widget<ButtonStyleButton>(
  find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>()).first,
);

/// Calls that would pick a channel, ask for a permission or start su.
const _acting = {'setBackgroundMode', 'prepareRoot', 'requestShizukuPermission', 'grantSecureSettings'};

Iterable<String> acting(FakePhoneNative native) => native.methods.where(_acting.contains);

Future<void> open(WidgetTester tester, String title) => openPhoneChannel(tester, title);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Map<String, Object?> previewStatus(int revision) {
    final status = privilegedStatus(mode: 'shizuku', ready: true, provider: 'shizuku', running: true, granted: true);
    return {
      ...status,
      'statusRevision': revision,
      'task': {'id': 7, 'active': true},
      'background': {
        ...(status['background'] as Map).cast<String, Object?>(),
        'preview': {'v': 1, 'enabled': true},
      },
    };
  }

  testWidgets('a root risk confirmation cannot dispatch after status becomes unavailable', (tester) async {
    final native = FakePhoneNative(status: {...privilegedStatus(), 'statusRevision': 1});
    await pumpPhone(tester, const PhoneDndPage(), native: native);
    await open(tester, 'Root');
    await tester.tap(find.text('Enable with Root'));
    await tester.pumpAndSettle();
    expect(find.byType(RiskNoticeSheet), findsOneWidget);
    native.onStatus = () async => throw PlatformException(code: 'offline');
    expect(await containerOf(tester).read(phoneProvider.notifier).refreshStatus(), isFalse);
    await tester.tap(find.byKey(const ValueKey('risk-confirm')));
    await tester.pumpAndSettle();
    expect(acting(native), isEmpty);
  });

  testWidgets('unavailable retained DND status disables device controls and a queued preview entry', (tester) async {
    final native = FakePhoneNative(status: previewStatus(1));
    await pumpPhone(tester, const PhoneDndPage(), native: native);
    final previewRow = channel(appL10n.phonePreviewOpen);
    expect(previewRow, findsOneWidget);
    final queuedPreview = tester.widget<ListPageRow>(previewRow).onTap!;
    final close = button(tester, appL10n.commonClose).onPressed!;
    native.onStatus = () async => throw PlatformException(code: 'offline');
    expect(await containerOf(tester).read(phoneProvider.notifier).refreshStatus(), isFalse);
    await settlePhone(tester);
    expect(phoneOf(tester).status.task.id, 7);
    expect(tester.widget<ListPageRow>(previewRow).onTap, isNull);
    expect(button(tester, appL10n.commonClose).onPressed, isNull);
    final previewSwitch = find.descendant(of: channel(appL10n.phonePreviewTitle), matching: find.byType(Switch));
    expect(tester.widget<Switch>(previewSwitch).onChanged, isNull);
    native.calls.clear();
    queuedPreview();
    close();
    await settlePhone(tester);
    expect(find.byType(PhoneBackgroundPreviewDialog), findsNothing);
    expect(native.calls, isEmpty);
    native.onStatus = null;
    native.push(previewStatus(2));
    await settlePhone(tester);
    expect(tester.widget<ListPageRow>(previewRow).onTap, isNotNull);
    expect(button(tester, appL10n.commonClose).onPressed, isNotNull);
  });

  testWidgets('an open preview follows status availability without rebinding its task', (tester) async {
    const events = EventChannel('dsh/phone/preview');
    final calls = <String>[];
    final arguments = <Object?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (args, sink) {
          calls.add('listen');
          arguments.add(args);
        },
        onCancel: (_) {
          calls.add('cancel');
        },
      ),
    );
    void resume() {
      if (tester.binding.lifecycleState == AppLifecycleState.paused) {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      }
      if (tester.binding.lifecycleState == AppLifecycleState.hidden) {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }

    resume();
    try {
      final native = FakePhoneNative(status: previewStatus(1));
      await pumpPhone(tester, const PhoneDndPage(), native: native);
      await tester.tap(find.text(appL10n.phonePreviewOpen));
      await tester.pumpAndSettle();
      expect(calls, ['listen']);
      expect(arguments, [
        {'taskId': 7},
      ]);
      native.onStatus = () async => throw PlatformException(code: 'offline');
      expect(await containerOf(tester).read(phoneProvider.notifier).refreshStatus(), isFalse);
      await tester.pumpAndSettle();
      expect(calls, ['listen', 'cancel']);
      expect(find.byType(PhoneBackgroundPreviewDialog), findsOneWidget);
      native.onStatus = null;
      native.push({
        ...previewStatus(2),
        'task': {'id': 8, 'active': true},
      });
      await tester.pumpAndSettle();
      expect(calls, ['listen', 'cancel', 'listen']);
      expect(arguments, [
        {'taskId': 7},
        {'taskId': 7},
      ]);
      await tester.tap(
        find.descendant(of: find.byType(PhoneBackgroundPreviewDialog), matching: find.text(appL10n.commonClose)),
      );
      await tester.pumpAndSettle();
      expect(calls, ['listen', 'cancel', 'listen', 'cancel']);
    } finally {
      resume();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('common connections are concise and expanding never chooses a channel', (tester) async {
    final h = await pumpPhone(
      tester,
      const PhoneDndPage(),
      native: FakePhoneNative(
        status: privilegedStatus(
          recommended: 'shizuku',
          shizukuApp: true,
          provider: 'shizuku',
          running: true,
          granted: true,
        ),
      ),
    );
    expect(channel('Shizuku'), findsOneWidget);
    expect(channel('Self-connect ADB'), findsOneWidget);
    expect(find.text('Root'), findsNothing);
    expect(find.text('Sui'), findsNothing);
    expect(find.text('A phone with the Shizuku app installed'), findsNothing);
    expect(acting(h.native!), isEmpty);
    await open(tester, 'Shizuku');
    expect(find.text('Shizuku is started and authorized; next, connect to the background screen.'), findsOneWidget);
    expect(acting(h.native!), isEmpty);
    await tester.tap(find.text('Enable with Shizuku'));
    await tester.pumpAndSettle();
    expect(h.native!.callsOf('setBackgroundMode').single.arguments, {'mode': 'shizuku'});
    expect(find.text('Using: Shizuku'), findsOneWidget);
    expect(find.text('Shizuku is started and authorized; next, connect to the background screen.'), findsNothing);
    expect(find.text('Self-connect ADB'), findsNothing);
  });

  testWidgets('root not tried yet is Not checked, and opening or refreshing never runs su', (tester) async {
    final h = await pumpPhone(tester, const PhoneDndPage(), native: FakePhoneNative(status: privilegedStatus()));
    expect(PhoneStatus.fromMap(h.native!.status).background.root.available, isNull);
    expect(find.text('Root'), findsNothing);
    expect(find.text('Not connected'), findsNothing);
    expect(find.byType(PhoneNote), findsNothing);

    h.native!.push(privilegedStatus(recommended: 'adb', paired: true));
    await settlePhone(tester);
    await leaveAndResume(tester);
    await open(tester, 'Root');
    expect(find.textContaining('Root commands are first executed only after you actively select them'), findsOneWidget);
    expect(acting(h.native!), isEmpty);
  });

  testWidgets('root is picked only after its notice, then the root manager asks', (tester) async {
    final h = await pumpPhone(tester, const PhoneDndPage(), native: FakePhoneNative(status: privilegedStatus()));
    await open(tester, 'Root');

    // Closing the notice picks nothing.
    await tester.tap(find.text('Enable with Root'));
    await tester.pumpAndSettle();
    expect(find.byType(RiskNoticeSheet), findsOneWidget);
    expect(find.textContaining('Magisk, KernelSU, or APatch will show an authorization prompt'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(SheetHeader), matching: find.byType(SheetIconButton)));
    await tester.pumpAndSettle();
    expect(acting(h.native!), isEmpty);

    await tester.tap(find.text('Enable with Root'));
    await tester.pumpAndSettle();
    expect(acting(h.native!), isEmpty);
    await tester.tap(find.byKey(const ValueKey('risk-confirm')));
    await tester.pumpAndSettle();
    expect(h.native!.callsOf('setBackgroundMode').single.arguments, {'mode': 'root'});
    expect(h.native!.callsOf('prepareRoot'), isEmpty);
  });

  testWidgets('waiting for the root manager is not a failure, and Close still cancels it', (tester) async {
    final h = await pumpPhone(
      tester,
      const PhoneDndPage(),
      native: FakePhoneNative(
        status: privilegedStatus(mode: 'root', reason: 'Waiting for root authorization', root: {'checked': true, 'starting': true}),
      ),
    );
    expect(find.text('Waiting for root authorization'), findsOneWidget);
    expect(inRow('Root', 'Waiting for authorization'), findsOneWidget);
    expect(find.byType(PhoneNote), findsNothing);
    expect(find.text('Request root authorization again'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();
    expect(h.native!.callsOf('setBackgroundMode').single.arguments, {'mode': 'off'});
  });

  testWidgets('a failing channel shows its own reason and stays picked', (tester) async {
    const reason = 'The root channel has been disconnected; please select again to connect';
    final h = await pumpPhone(
      tester,
      const PhoneDndPage(),
      native: FakePhoneNative(
        status: privilegedStatus(
          mode: 'root',
          reason: reason,
          root: {'checked': true, 'available': true, 'reasonCode': 'rootDisconnected'},
          provider: 'shizuku',
          shizukuApp: true,
          running: true,
          granted: true,
        ),
      ),
    );
    expect(find.text('Currently using: Root'), findsOneWidget);
    expect(find.widgetWithText(PhoneNote, reason), findsOneWidget);
    expect(inRow('Root', 'Not ready'), findsOneWidget);
    // Unfolded on its own to the one fix, which is asked for, not taken.
    expect(find.text('Request root authorization again'), findsOneWidget);
    // A working Shizuku is not slipped in instead.
    expect(find.text('Shizuku'), findsNothing);
    expect(acting(h.native!), isEmpty);

    // A refused choice shows the native reason too, once.
    h.native!.results['setBackgroundMode'] = {'ok': false, 'reason': reason};
    await tester.tap(find.text('Request root authorization again'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('risk-confirm')));
    await tester.pumpAndSettle();
    expect(h.native!.callsOf('setBackgroundMode').single.arguments, {'mode': 'root'});
    expect(find.text(reason), findsOneWidget);
  });

  testWidgets('Sui answering the Shizuku interface: Shizuku says so, Sui asks through its own dialog', (tester) async {
    final h = await pumpPhone(
      tester,
      const PhoneDndPage(),
      native: FakePhoneNative(
        status: privilegedStatus(recommended: 'sui', provider: 'sui', shizukuApp: true, running: true),
      ),
    );
    expect(find.text('Sui'), findsNothing);

    await open(tester, 'Shizuku');
    expect(find.text('The Shizuku interface on this phone is provided by Sui; please use Sui instead.'), findsOneWidget);
    expect(find.text('Enable with Shizuku'), findsNothing);

    await open(tester, 'Sui');
    expect(find.text('Sui API available'), findsNothing);
    expect(find.text('Authorize for KH Go'), findsOneWidget);
    await tester.tap(find.text('Authorize for KH Go'));
    await tester.pumpAndSettle();
    expect(h.native!.callsOf('requestShizukuPermission').single.arguments, {'provider': 'sui'});
    expect(h.native!.callsOf('setBackgroundMode'), isEmpty);
  });

  testWidgets('neither installed and Sui missing read differently', (tester) async {
    await pumpPhone(tester, const PhoneDndPage(), native: FakePhoneNative(status: privilegedStatus()));
    expect(find.text('Root'), findsNothing);
    expect(find.text('Sui'), findsNothing);
    await open(tester, 'Sui');
    expect(find.textContaining('Sui not detected'), findsOneWidget);
    expect(find.text('Authorize for KH Go'), findsNothing);
    await open(tester, 'Shizuku');
    expect(find.text('Open Shizuku website'), findsOneWidget);
  });

  testWidgets('an old native module keeps the three-way page, with nothing for Sui or root', (tester) async {
    final h = await pumpPhone(
      tester,
      const PhoneDndPage(),
      native: FakePhoneNative(
        status: phoneStatus(shizukuInstalled: true, shizukuRunning: true, shizukuGranted: true, paired: true),
      ),
    );
    expect(channel('Shizuku'), findsOneWidget);
    expect(channel('Self-connect ADB'), findsOneWidget);
    expect(find.text('Sui'), findsNothing);
    expect(find.text('Root'), findsNothing);
    await open(tester, 'Shizuku');
    await tester.tap(find.text('Enable with Shizuku'));
    await tester.pumpAndSettle();
    // The same wire as before: the old method with an old mode.
    expect(h.native!.callsOf('setBackgroundMode').single.arguments, {'mode': 'shizuku'});
    expect(h.native!.methods, isNot(contains('prepareRoot')));
  });

  testWidgets('switching from a working channel names the switch', (tester) async {
    await pumpPhone(
      tester,
      const PhoneDndPage(),
      native: FakePhoneNative(
        status: privilegedStatus(
          mode: 'adb',
          ready: true,
          provider: 'sui',
          running: true,
          granted: true,
          wirelessDebugging: true,
          paired: true,
          adbConnected: true,
        ),
      ),
    );
    await open(tester, 'Sui');
    expect(find.text('Switch to Sui'), findsOneWidget);
    expect(button(tester, 'Switch to Sui').onPressed, isNotNull);
  });

  testWidgets('Keep is off by default and only its switch writes it, for the channel in use', (tester) async {
    final native = FakePhoneNative(
      status: privilegedStatus(mode: 'root', ready: true, root: {'checked': true, 'connected': true}),
    );
    await pumpPhone(tester, const PhoneDndPage(), native: native);
    expect(find.text('Keep the root channel'), findsNothing);
    await openPhoneFold(tester, 'phone-dnd-options');
    final keep = find.widgetWithText(ListPageRow, 'Keep the root channel');
    expect(find.descendant(of: keep, matching: find.textContaining('The manager still decides whether to grant it')), findsOneWidget);
    expect(tester.widget<Switch>(find.descendant(of: keep, matching: find.byType(Switch))).value, isFalse);
    expect(native.callsOf('setBackgroundKeep'), isEmpty);

    await tester.tap(find.descendant(of: keep, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect(native.callsOf('setBackgroundKeep').map((c) => c.arguments), [
      {'mode': 'root', 'enabled': true},
    ]);
    expect(acting(native), isEmpty);
  });

  testWidgets('with Keep on, the line under it says how reconnecting goes', (tester) async {
    await pumpPhone(
      tester,
      const PhoneDndPage(),
      native: FakePhoneNative(
        status: privilegedStatus(
          mode: 'adb',
          paired: true,
          keep: {'enabled': true, 'mode': 'adb', 'phase': 'waiting', 'reasonCode': 'networkUnavailable'},
        ),
      ),
    );
    expect(find.widgetWithText(PhoneNote, 'Connect after Wi‑Fi is connected'), findsOneWidget);
    await openPhoneFold(tester, 'phone-dnd-options');
    final keep = find.widgetWithText(ListPageRow, 'Keep the self-connected ADB channel');
    expect(tester.widget<Switch>(find.descendant(of: keep, matching: find.byType(Switch))).value, isTrue);
  });

  test('the main page line follows the channel actually in use', () {
    PhoneBackgroundStatus bg(Map<String, Object?> status) => PhoneStatus.fromMap(status).background;
    expect(dndSummary(bg(privilegedStatus(mode: 'sui', ready: true, provider: 'sui'))), 'Sui · ready to use');
    expect(
      dndSummary(bg(privilegedStatus(mode: 'root', reason: 'root failed to start; please check the root manager and authorization'))),
      'Root · root failed to start; check the root manager and authorization',
    );
    expect(dndSummary(bg(privilegedStatus())), 'Operate on an invisible screen');
  });
}
