import 'package:dsh_app/companion/companion_host_tasks.dart';
import 'package:dsh_app/companion/companion_reminder.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/companion_receipts_peer.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dsh/companion_reminders');
  const clock = CompanionReminders();

  test('J exact spoken example keeps four inputs new filename deadline and permission to continue', () {
    expect(parseCompanionReceipts(receiptSpokenExample), {
      'kind': 'host.receipts_to_sheet',
      'operation': 'create',
      'allowQueue': true,
      'afterExit': 'continue',
      'deadlineTime': '20:00',
      'outputName': 'Travel expenses.xlsx',
    });
    expect(
      parseCompanionReceipts(
        receiptSpokenExample.replaceFirst('Wait until the computer is on', 'Please have the computer process it now').replaceFirst('Before eight tonight,', '').replaceFirst('I’ll go eat first', 'Stop when I leave'),
      ),
      {
        'kind': 'host.receipts_to_sheet',
        'operation': 'create',
        'allowQueue': false,
        'afterExit': 'pause',
        'deadlineTime': null,
        'outputName': 'Travel expenses.xlsx',
      },
    );
  });

  for (final text in [
    '“$receiptSpokenExample”',
    'In the story he said: $receiptSpokenExample',
    'Do not $receiptSpokenExample',
    'Suppose $receiptSpokenExample',
  ]) {
    test('J quotation and hypothetical words do not accept a receipt task: $text', () {
      expect(parseCompanionReceipts(text), isNull);
    });
  }

  for (final text in [
    receiptSpokenExample.replaceFirst('four tickets', 'five tickets'),
    receiptSpokenExample.replaceFirst('eight tonight', 'eight'),
    receiptSpokenExample.replaceFirst('create a new', 'overwrite'),
    receiptSpokenExample.replaceFirst('Travel expenses.xlsx', '../Travel expenses.xlsx'),
    receiptSpokenExample.replaceFirst('I’ll go eat first.', ''),
    receiptSpokenExample.replaceFirst('I’ll go eat first', 'I’ll go eat first; stop when I leave'),
  ]) {
    test('J unresolved count overwrite deadline or exit terms ask before any file binding: $text', () {
      expect(parseCompanionReceipts(text)!['operation'], 'clarify');
    });
  }

  test('J explicit cancellation has a finite whole-sentence boundary', () {
    expect(parseCompanionReceipts('Cancel organizing receipts.'), {'kind': 'host.receipts_to_sheet', 'operation': 'cancel'});
    expect(parseCompanionReceipts('‘Cancel organizing receipts’'), isNull);
    expect(parseCompanionReceipts('It’s not that I want to cancel organizing receipts'), isNull);
  });

  test('J source time fixes tonight before a later retry and never becomes a five-minute deadline', () async {
    final at = DateTime.parse('2026-11-21T15:30:00Z').millisecondsSinceEpoch;
    var now = at;
    final store = CompanionMemoryStore(sqlite3.openInMemory(), nowMilliseconds: () => now);
    final calls = <MethodCall>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return {
        'kind': 'unique',
        'moments': [
          {'epochMs': DateTime.parse('2026-11-21T12:00:00Z').millisecondsSinceEpoch, 'offsetSeconds': 28800},
        ],
      };
    });
    addTearDown(() {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      store.close();
    });
    final source = store.submitMessage(
      id: 'receipt-clock',
      sessionId: 'light:original-room',
      text: receiptSpokenExample,
      saidAtUtc: at,
      offsetMinutes: 480,
      zoneId: 'Asia/Shanghai',
      offsetSeconds: 28800,
    );
    now += const Duration(days: 1).inMilliseconds;
    final agreement = await companionCompareAgreement(source, parseCompanionReceipts(receiptSpokenExample)!, clock);
    expect(calls.single.method, 'resolve');
    expect(calls.single.arguments, {'localDate': '2026-11-21', 'localTime': '20:00', 'zoneId': 'Asia/Shanghai'});
    expect(agreement!['deadlineAtMs'], lessThan(at));
    expect(store.messages().single['said_at_utc'], at);
  });
}
