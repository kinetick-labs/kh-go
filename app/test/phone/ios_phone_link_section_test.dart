// Phone control → This device connection (iOS): what each state offers, what each tap asks the native side for, and
// that a failure is said as it came back while saying no stays quiet.

import 'dart:async';

import 'package:dsh_app/phone/ios_phone_link.dart';
import 'package:dsh_app/state/ios_phone_link_state.dart';
import 'package:dsh_app/ui/phone/ios_phone_link_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../shell/golden_harness.dart';

class _Link implements PhoneLinkApi {
  _Link(this.current);

  PhoneLinkStatus current;
  final calls = <String>[];
  final _events = StreamController<PhoneLinkStatus>.broadcast();

  /// What the next step comes back with; OK with [current] by default.
  String nextCode = 'OK';
  PhoneLinkStatus? next;

  void emit(PhoneLinkStatus status) => _events.add(current = status);

  Future<PhoneLinkResult> _step(String name) async {
    calls.add(name);
    final code = nextCode;
    nextCode = 'OK';
    if (next case final status?) current = status;
    next = null;
    return PhoneLinkResult(code == 'OK', code, current);
  }

  @override
  Stream<PhoneLinkStatus> get events => _events.stream;
  @override
  Future<PhoneLinkStatus> status() async => current;
  @override
  Future<PhoneLinkResult> importPairing() => _step('importPairing');
  @override
  Future<PhoneLinkResult> migrateLegacyPairing() => _step('migrateLegacyPairing');
  @override
  Future<PhoneLinkResult> clearPairing() => _step('clearPairing');
  @override
  Future<PhoneLinkResult> setEnabled(bool enabled) => _step('setEnabled:$enabled');
  @override
  Future<PhoneLinkResult> setXCTestEnabled(bool enabled) => _step('setXCTestEnabled:$enabled');
  @override
  Future<PhoneLinkResult> checkConnection() => _step('checkConnection');
  @override
  Future<PhoneLinkResult> downloadDDI() => _step('downloadDDI');
  @override
  Future<PhoneLinkResult> mountDDI() => _step('mountDDI');
  @override
  Future<PhoneLinkResult> cancelPreparation() => _step('cancelPreparation');
  @override
  Future<PhoneLinkResult> restoreClipboard({bool overwriteChanged = false}) =>
      _step('restoreClipboard:$overwriteChanged');
  @override
  Future<PhoneLinkResult> discardSavedClipboard() => _step('discardSavedClipboard');
}

PhoneLinkStatus _status({
  bool available = true,
  bool paired = false,
  PhoneLinkStorage storage = PhoneLinkStorage.none,
  bool enabled = false,
  bool legacy = false,
  bool pending = false,
  int downloaded = 0,
  int total = 0,
  bool clipboard = false,
  String? lastCheckCode,
  Map<String, bool> lastCheckChecks = const {},
  Map<String, bool> capabilities = const {},
  bool ddiCached = false,
  PhoneLinkPhase phase = PhoneLinkPhase.idle,
}) => PhoneLinkStatus(
  buildAvailable: available,
  pairingPresent: paired,
  storage: storage,
  enabled: enabled,
  legacyPairing: legacy,
  operationPending: pending,
  downloaded: downloaded,
  downloadTotal: total,
  clipboardPending: clipboard,
  lastCheck: lastCheckCode == null ? null : DateTime(2026, 11, 8),
  lastCheckCode: lastCheckCode,
  lastCheckChecks: lastCheckChecks,
  lastCheckCapabilities: capabilities,
  ddiCached: ddiCached,
  phase: phase,
);

void main() {
  late _Link link;
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

  Future<void> show(WidgetTester tester) async {
    usePhoneSurface(tester);
    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [PhoneLinkClipboardCard(), PhoneLinkSection(), PhoneLinkExtrasSection()]),
          ),
        ),
        overrides: [phoneLinkApiProvider.overrideWithValue(link)],
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a limited connection does not promise tapping or typing', (tester) async {
    link = _Link(
      _status(paired: true, enabled: true, lastCheckCode: 'OK', capabilities: {'screenshot': true, 'touch': false}),
    );
    await show(tester);
    expect(find.text('Connected; screen reading and opening apps work; tapping, scrolling and typing need the XCTest enhancement'), findsOneWidget);
  }, variant: ios);

  testWidgets('an older iOS says what it needs and offers nothing else', (tester) async {
    link = _Link(_status(available: false));
    await show(tester);
    expect(find.text('Requires iOS 17 or later.'), findsOneWidget);
    expect(find.text('Import pairing credentials'), findsNothing);
    expect(find.text('XCTest enhancement'), findsNothing);
  }, variant: ios);

  testWidgets('nothing set up: import is the one step to take, the switch waits for a record', (tester) async {
    link = _Link(_status());
    await show(tester);
    expect(find.text('Import pairing credentials'), findsOneWidget);
    expect(find.text('The remote pairing file (.plist) generated on a Mac or Windows PC'), findsOneWidget);
    expect(find.text('Import pairing credentials first.'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch).first).onChanged, isNull);
    expect(find.text('Developer image'), findsNothing);
    expect(find.text('Clear pairing credentials'), findsNothing);

    link.next = _status(paired: true, storage: PhoneLinkStorage.session);
    await tapAndSettle(tester, find.text('Import'));
    expect(link.calls, ['importPairing']);
    expect(find.text('Use it once, cleared after you quit the app'), findsOneWidget);
    expect(find.text('Replace'), findsOneWidget);
  }, variant: ios);

  testWidgets('saying no to a native question shows nothing; a real failure says why', (tester) async {
    link = _Link(_status());
    await show(tester);
    link.nextCode = 'ERR_PHONE_CANCELLED';
    await tapAndSettle(tester, find.text('Import'));
    expect(find.text('The remote pairing file (.plist) generated on a Mac or Windows PC'), findsOneWidget);

    link.nextCode = 'ERR_PHONE_PAIRING_INVALID';
    await tapAndSettle(tester, find.text('Import'));
    expect(find.text('This file is not a usable remote pairing credential.'), findsOneWidget);
  }, variant: ios);

  testWidgets('paired: the switch asks the native side, then check and the disk image open up', (tester) async {
    link = _Link(_status(paired: true, storage: PhoneLinkStorage.device));
    await show(tester);
    expect(find.text('Remembered on this phone'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Check')).onPressed, isNull);

    link.next = _status(paired: true, storage: PhoneLinkStorage.device, enabled: true);
    await tapAndSettle(tester, find.byType(Switch).first);
    expect(link.calls, ['setEnabled:true']);
    expect(find.text('Developer image'), findsOneWidget);

    link.nextCode = 'ERR_PHONE_TUNNEL';
    await tapAndSettle(tester, find.text('Check'));
    expect(link.calls.last, 'checkConnection');
    expect(find.textContaining('LocalDevVPN is connected'), findsOneWidget);

    await tapAndSettle(tester, find.text('Check'));
    expect(find.text('Connected'), findsOneWidget);

    await tapAndSettle(tester, find.text('Prepare'));
    expect(link.calls.last, 'mountDDI');
  }, variant: ios);

  testWidgets('reused device DDI shows mounted right after check and hides cache download', (tester) async {
    link = _Link(_status(paired: true, enabled: true));
    await show(tester);
    expect(find.text('Download the image cache first'), findsOneWidget);

    link.next = _status(
      paired: true,
      enabled: true,
      lastCheckCode: 'OK',
      lastCheckChecks: const {'vpnReachable': true, 'pairingVerified': true, 'lockdownReady': true, 'ddiMounted': true},
    );
    await tapAndSettle(tester, find.text('Check'));
    expect(link.calls.last, 'checkConnection');
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Mounted'), findsOneWidget);
    expect(find.text('A developer image was found on this machine, no need to download it again.'), findsOneWidget);
    expect(find.text('Prepare'), findsNothing);
    expect(find.text('Download the image cache first'), findsNothing);
  }, variant: ios);

  testWidgets('split download caches first without VPN, then offers mount and shows row-local errors', (tester) async {
    link = _Link(_status(paired: true, enabled: true));
    await show(tester);
    expect(find.text('Download the image cache first'), findsOneWidget);
    expect(find.text('Prepare'), findsOneWidget);

    link.nextCode = 'ERR_PHONE_DDI_DOWNLOAD';
    link.next = _status(paired: true, enabled: true, ddiCached: true);
    await tapAndSettle(tester, find.text('Download'));
    expect(link.calls.last, 'downloadDDI');
    expect(find.text('Download the image cache first'), findsOneWidget);
    expect(find.text('The image download didn’t succeed. Check your network and try again.'), findsOneWidget);

    link.next = _status(paired: true, enabled: true, ddiCached: true);
    await tapAndSettle(tester, find.text('Download'));
    expect(link.calls.last, 'downloadDDI');
    expect(find.text('Download the image cache first'), findsNothing);
    expect(find.text('Mount'), findsOneWidget);
    expect(find.textContaining('The image is cached on this machine'), findsOneWidget);

    link.nextCode = 'ERR_PHONE_DDI_MOUNT';
    await tapAndSettle(tester, find.text('Mount'));
    expect(link.calls.last, 'mountDDI');
    expect(find.text('Mounting didn’t succeed. Other images already in use won’t be replaced.'), findsOneWidget);

    link.next = _status(
      paired: true,
      enabled: true,
      ddiCached: true,
      lastCheckCode: 'OK',
      lastCheckChecks: const {'ddiMounted': true},
    );
    await tapAndSettle(tester, find.text('Mount'));
    expect(find.text('Mounted'), findsOneWidget);
    expect(find.text('Mount'), findsNothing);
  }, variant: ios);

  testWidgets('a connection that never confirmed it closed: check waits, and restarting is the way back', (
    tester,
  ) async {
    link = _Link(_status(paired: true, enabled: true, lastCheckCode: 'OK', phase: PhoneLinkPhase.faulted));
    await show(tester);
    expect(find.text('Couldn’t confirm that the last connection was closed'), findsOneWidget);
    expect(find.textContaining('Swipe the app away from the app switcher'), findsOneWidget);
    expect(find.text('Connected'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Check')).onPressed, isNull);
    expect(tester.widget<Switch>(find.byType(Switch).first).onChanged, isNotNull, reason: 'turning it off still works');
  }, variant: ios);

  testWidgets('a step under way: buttons wait, the download shows, and it can be cancelled', (tester) async {
    link = _Link(_status(paired: true, enabled: true));
    await show(tester);
    link.emit(
      _status(paired: true, enabled: true, pending: true, downloaded: 4 * 1024 * 1024, total: 16 * 1024 * 1024),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Downloading 4.0 MB / 16.0 MB'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Replace')).onPressed, isNull);
    await tapAndSettle(tester, find.text('Cancel'));
    expect(link.calls, ['cancelPreparation']);
  }, variant: ios);

  testWidgets('an old plain-text record is offered for moving, never used silently', (tester) async {
    link = _Link(_status(legacy: true));
    await show(tester);
    expect(find.text('Found a pairing file left behind by an older version'), findsOneWidget);
    await tapAndSettle(tester, find.text('Migrate'));
    expect(link.calls, ['migrateLegacyPairing']);
  }, variant: ios);

  testWidgets('clearing the record asks first', (tester) async {
    link = _Link(_status(paired: true, enabled: true, storage: PhoneLinkStorage.device));
    await show(tester);
    await tester.ensureVisible(find.text('Clear pairing credentials'));
    await tester.tap(find.text('Clear pairing credentials'));
    await tester.pumpAndSettle();
    expect(find.text('Clear pairing credentials?'), findsOneWidget);
    expect(link.calls, isEmpty);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(link.calls, isEmpty);

    await tester.tap(find.text('Clear pairing credentials'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(link.calls, ['clearPairing']);
  }, variant: ios);

  testWidgets('a borrowed clipboard waits on top; restoring over a later copy is a separate choice', (tester) async {
    link = _Link(_status(paired: true, enabled: true, clipboard: true));
    await show(tester);
    expect(find.text('Go back to the app to restore the original clipboard'), findsOneWidget);
    expect(find.text('Restore anyway, overwriting the current clipboard'), findsNothing);

    link.nextCode = 'ERR_PHONE_CLIPBOARD_CHANGED';
    await tapAndSettle(tester, find.text('Restore'));
    expect(link.calls, ['restoreClipboard:false']);
    expect(find.text('Something else was copied afterwards, so nothing was restored.'), findsOneWidget);

    await tapAndSettle(tester, find.text('Restore anyway, overwriting the current clipboard'));
    expect(link.calls.last, 'restoreClipboard:true');

    await tapAndSettle(tester, find.text('Discard the saved old clipboard'));
    expect(link.calls.last, 'discardSavedClipboard');
  }, variant: ios);

  testWidgets('XCTest is its own switch, off unless chosen', (tester) async {
    link = _Link(_status(paired: true, enabled: true));
    await show(tester);
    expect(find.text('XCTest enhancement'), findsOneWidget);
    expect(find.text('iOS automation service'), findsNothing);
    link.next = const PhoneLinkStatus(buildAvailable: true, pairingPresent: true, enabled: true, xctestEnabled: true);
    await tester.ensureVisible(find.text('XCTest enhancement'));
    await tapAndSettle(tester, find.byType(Switch).last);
    expect(link.calls, ['setXCTestEnabled:true']);
    expect(find.text('iOS automation service'), findsOneWidget);
  }, variant: ios);

  test('the status map reads what the native side sends', () {
    final status = PhoneLinkStatus.fromMap({
      'schema': 1,
      'enabled': true,
      'buildAvailable': true,
      'xctestEnabled': false,
      'pairing': {'present': true, 'storage': 'session', 'code': 'OK'},
      'legacyPairingNeedsMigration': false,
      'connection': {
        'phase': 'ready',
        'stage': 'services',
        'code': 'OK',
        'checks': {'vpnReachable': true, 'pairingVerified': true, 'junk': 'x'},
      },
      'lastCheck': {
        'time': 1794000000,
        'connection': {
          'phase': 'failed',
          'code': 'ERR_PHONE_TUNNEL',
          'checks': {'vpnReachable': false},
          'capabilities': {'screenshot': true, 'touch': false, 'junk': 'x'},
        },
      },
      'ddiCache': {
        'catalogId': 'x',
        'downloading': false,
        'verifiedThisProcess': ['cryptex'],
        'cachedVariants': ['cryptex'],
        'readyToMount': true,
      },
      'operationPending': false,
      'progress': {'stage': 'downloading', 'completedBytes': 10, 'totalBytes': 20},
      'clipboard': {'pendingRestore': true, 'pasteMayHaveBeenDispatched': true},
    });
    expect(status.storage, PhoneLinkStorage.session);
    expect(status.phase, PhoneLinkPhase.ready);
    expect(status.checks, {'vpnReachable': true, 'pairingVerified': true});
    expect(status.lastCheckPhase, PhoneLinkPhase.failed);
    expect(status.lastCheckCode, 'ERR_PHONE_TUNNEL');
    expect(status.lastCheckChecks, {'vpnReachable': false});
    expect(status.lastCheckCapabilities, {'screenshot': true, 'touch': false});
    expect(status.lastCheck, DateTime.fromMillisecondsSinceEpoch(1794000000 * 1000));
    expect(status.ddiVerified, isTrue);
    expect(status.ddiCached, isTrue);
    expect(status.downloading, isTrue);
    expect(status.clipboardPending, isTrue);
    expect(status.pasteMayHaveHappened, isTrue);
    expect(PhoneLinkStatus.fromMap(const {}).storage, PhoneLinkStorage.unknown);
  });
}
